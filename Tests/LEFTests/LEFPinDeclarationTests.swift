import Foundation
import Testing
@testable import LEF
import TechIR

@Suite("Pin antenna and net expression declarations", .timeLimit(.minutes(1)))
struct LEFPinDeclarationTests {
    private func read(_ body: String) throws -> LEFDocument {
        try LEFLibraryReader.read(Data("VERSION 5.7 ;\nMACRO C\nPIN A\n\(body)\nEND A\nEND C\nEND LIBRARY\n".utf8))
    }

    @Test func antennaDeclarationsKeepLayerOrderAndOxideScope() throws {
        let document = try read("""
        ANTENNAPARTIALMETALAREA 1.794 LAYER Metal2 ;
        ANTENNAPARTIALCUTAREA 0.1444 LAYER Via2 ;
        ANTENNADIFFAREA 0.6159 LAYER Metal1 ;
        ANTENNADIFFAREA 0.7 LAYER Metal2 ;
        ANTENNAMODEL OXIDE1 ;
          ANTENNAGATEAREA 0.20085 LAYER Metal2 ;
          ANTENNAMAXAREACAR 9.838188 LAYER Metal2 ;
          ANTENNAMAXCUTCAR 0.5 LAYER Via2 ;
        ANTENNAMODEL OXIDE2 ;
          ANTENNAGATEAREA 3 ;
        """)
        let pin = document.macros[0].pins[0]
        #expect(pin.antennaStatements == [
            .value(.partialMetalArea, 1.794, layerName: "Metal2"), .value(.partialCutArea, 0.1444, layerName: "Via2"),
            .value(.diffusionArea, 0.6159, layerName: "Metal1"), .value(.diffusionArea, 0.7, layerName: "Metal2"),
            .model(.oxide1), .value(.gateArea, 0.20085, layerName: "Metal2"),
            .value(.maximumAreaRatio, 9.838188, layerName: "Metal2"), .value(.maximumCutRatio, 0.5, layerName: "Via2"),
            .model(.oxide2), .value(.gateArea, 3, layerName: nil)
        ])
        #expect(try LEFLibraryReader.read(LEFLibraryWriter.write(document)).macros == document.macros)
        #expect(try JSONDecoder().decode(LEFDocument.self, from: JSONEncoder().encode(document)) == document)
    }

    @Test(arguments: [
        "ANTENNAGATEAREA ;", "ANTENNAGATEAREA x ;", "ANTENNAGATEAREA -1 ;", "ANTENNAGATEAREA 1 LAYER ;", "ANTENNAGATEAREA 1 M1 ;",
        "ANTENNAGATEAREA inf LAYER M1 ;", "ANTENNAGATEAREA 1 LAYER M1 M2 ;", "ANTENNAMAXAREACAR 1 ;", "ANTENNAMAXSIDEAREACAR 1 ;",
        "ANTENNAMAXCUTCAR 1 ;", "ANTENNAMODEL OXIDE5 ;", "ANTENNAMODEL ;", "ANTENNAAREARATIO 1 ;", "ANTENNAGATEAREA 1"
    ])
    func malformedAntennaDeclarationFails(_ body: String) {
        #expect(throws: LEFError.self) { _ = try read(body) }
    }

    @Test func netExpressionIsRetained() throws {
        let document = try read("NETEXPR \"VDD VDD!\" ;")
        #expect(document.macros[0].pins[0].netExpression == "VDD VDD!")
        #expect(try LEFLibraryReader.read(LEFLibraryWriter.write(document)).macros == document.macros)
        for body in ["NETEXPR VDD ;", "NETEXPR ;", "NETEXPR \"a b\" ; NETEXPR \"a b\" ;"] {
            #expect(throws: LEFError.self) { _ = try read(body) }
        }
    }

    @Test func shapeLayersKeepTheirSpacingCondition() throws {
        let document = try LEFLibraryReader.read(Data("""
        MACRO C
          PIN A PORT LAYER M1 DESIGNRULEWIDTH 0.5 ; RECT 0 0 1 1 ; LAYER M2 ; RECT 0 0 1 1 ; END END A
          OBS
            LAYER M2 SPACING 0.21 ; RECT 0 0 4 4 ;
            LAYER M3 EXCEPTPGNET ; RECT 0 0 4 4 ;
            LAYER M4 EXCEPTPGNET SPACING 0 ; RECT 0 0 4 4 ;
          END
        END C
        END LIBRARY
        """.utf8))
        let macro = document.macros[0]
        #expect(macro.pins[0].ports.map(\.spacingCondition) == [.effectiveWidth(0.5), nil])
        #expect(macro.obs.map(\.spacingCondition) == [.minimumSpacing(0.21), nil, .minimumSpacing(0)])
        #expect(macro.obs.map(\.admitsSupplyRouting) == [false, true, true])
        #expect(try LEFLibraryReader.read(LEFLibraryWriter.write(document)).macros == document.macros)
        #expect(try JSONDecoder().decode(LEFDocument.self, from: JSONEncoder().encode(document)) == document)
    }

    @Test(arguments: ["SPACING", "SPACING x", "SPACING -1", "WIDTH 1", "SPACING 1 DESIGNRULEWIDTH 1", "SPACING 1 EXCEPTPGNET"])
    func malformedShapeLayerFails(_ condition: String) {
        #expect(throws: LEFError.self) {
            _ = try LEFLibraryReader.read(Data("MACRO C OBS LAYER M1 \(condition) ; RECT 0 0 1 1 ; END END C END LIBRARY".utf8))
        }
    }

    @Test func caseSensitiveNamesAreDeclaredOrAbsent() throws {
        let declared = try LEFLibraryReader.read(Data("VERSION 5.4 ; NAMESCASESENSITIVE ON ; END LIBRARY".utf8))
        #expect(declared.declaresCaseSensitiveNames)
        #expect(try LEFLibraryReader.read(LEFLibraryWriter.write(declared)).declaresCaseSensitiveNames)
        #expect(try !read("").declaresCaseSensitiveNames)
    }
}
