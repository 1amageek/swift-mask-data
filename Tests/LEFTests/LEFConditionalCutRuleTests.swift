import Foundation
import Testing
@testable import LEF
import TechIR

@Suite("Conditional cut and enclosure rules", .timeLimit(.minutes(1)))
struct LEFConditionalCutRuleTests {
    private func read(_ body: String, type: String = "CUT") throws -> LEFDocument {
        try LEFLibraryReader.read(Data("VERSION 5.7 ;\nLAYER L\nTYPE \(type) ;\n\(body)\nEND L\nEND LIBRARY\n".utf8))
    }

    private func expectRoundTrip(_ document: LEFDocument, sourceLocation: SourceLocation = #_sourceLocation) throws {
        #expect(try LEFLibraryReader.read(LEFLibraryWriter.write(document)).layers == document.layers, sourceLocation: sourceLocation)
        #expect(try JSONDecoder().decode(LEFDocument.self, from: JSONEncoder().encode(document)) == document, sourceLocation: sourceLocation)
        let library = try LEFTechIRConverter.toIRTechLibrary(document)
        #expect(try JSONDecoder().decode(IRTechLibrary.self, from: JSONEncoder().encode(library)) == library, sourceLocation: sourceLocation)
        let layer = LEFTechIRConverter.toLEFDocument(library).layers[0], source = document.layers[0]
        #expect(layer.adjacentCutSpacings == source.adjacentCutSpacings, sourceLocation: sourceLocation)
        #expect(layer.minimumCuts == source.minimumCuts, sourceLocation: sourceLocation)
        #expect(layer.preferredEnclosures == source.preferredEnclosures, sourceLocation: sourceLocation)
        #expect(layer.height == source.height && layer.spacing == source.spacing, sourceLocation: sourceLocation)
    }

    @Test(arguments: [true, false])
    func conditionalSpacingNeverReplacesTheUnconditionalOne(_ isConditionalFirst: Bool) throws {
        let plain = "SPACING 0.22 ;", conditional = "SPACING 0.29 ADJACENTCUTS 3 WITHIN 0.311 ;"
        let document = try read(isConditionalFirst ? conditional + plain : plain + conditional)
        #expect(document.layers[0].spacing == 0.22)
        #expect(document.layers[0].adjacentCutSpacings == [.init(spacing: 0.29, adjacentCutCount: 3, within: 0.311)])
        try expectRoundTrip(document)
    }

    @Test func supplyNetExemptionIsRetained() throws {
        let document = try read("SPACING 1.2 ADJACENTCUTS 2 WITHIN 1.5 EXCEPTSAMEPGNET ;")
        #expect(document.layers[0].spacing == nil)
        #expect(document.layers[0].adjacentCutSpacings == [.init(spacing: 1.2, adjacentCutCount: 2, within: 1.5, exemptsSameSupplyNet: true)])
        try expectRoundTrip(document)
    }

    @Test(arguments: ["CENTERTOCENTER", "SAMENET", "LAYER M1", "PARALLELOVERLAP", "AREA 0.1"])
    func otherSpacingConditionsAreRefused(_ condition: String) {
        let word = String(condition.split(separator: " ")[0])
        #expect(throws: LEFError.unsupportedCommand("SPACING \(word) in LAYER")) { _ = try read("SPACING 0.2 \(condition) ;") }
    }

    @Test(arguments: [
        "SPACING ;", "SPACING x ;", "SPACING nan ;", "SPACING 0.2 ADJACENTCUTS ;", "SPACING 0.2 ADJACENTCUTS 3 ;",
        "SPACING 0.2 ADJACENTCUTS 1 WITHIN 0.3 ;", "SPACING 0.2 ADJACENTCUTS 5 WITHIN 0.3 ;",
        "SPACING 0.2 ADJACENTCUTS 2.5 WITHIN 0.3 ;", "SPACING 0.2 ADJACENTCUTS 3 WITHIN 0 ;",
        "SPACING 0.2 ADJACENTCUTS 3 WITHIN 0.3 OTHER ;", "SPACING 0.2 ADJACENTCUTS 3 WITHIN 0.3",
        "SPACING 0.2 ; SPACING 0.3 ;",
        "SPACING 0.2 ADJACENTCUTS 3 WITHIN 0.3 ; SPACING 0.2 ADJACENTCUTS 4 WITHIN 0.3 ;"
    ])
    func malformedSpacingFails(_ body: String) {
        #expect(throws: LEFError.self) { _ = try read(body) }
    }

    @Test func minimumCutsKeepOrderAndQualifiers() throws {
        let document = try read("""
        MINIMUMCUT 2 WIDTH 1.4 ;
        MINIMUMCUT 4 WIDTH 0.7 FROMBELOW ;
        MINIMUMCUT 3 WIDTH 1 WITHIN 0.3 FROMABOVE ;
        """, type: "ROUTING")
        #expect(document.layers[0].minimumCuts == [
            .init(minimumCount: 2, width: 1.4), .init(minimumCount: 4, width: 0.7, connection: .below),
            .init(minimumCount: 3, width: 1, within: 0.3, connection: .above)
        ])
        try expectRoundTrip(document)
    }

    @Test(arguments: [
        "MINIMUMCUT ;", "MINIMUMCUT 2 ;", "MINIMUMCUT 0 WIDTH 1 ;", "MINIMUMCUT 1.5 WIDTH 1 ;", "MINIMUMCUT 2 WIDTH -1 ;",
        "MINIMUMCUT 2 WIDTH inf ;", "MINIMUMCUT 2 WIDTH 1 WITHIN ;", "MINIMUMCUT 2 WIDTH 1 FROMABOVE FROMBELOW ;", "MINIMUMCUT 2 WIDTH 1"
    ])
    func malformedMinimumCutFails(_ body: String) {
        #expect(throws: LEFError.self) { _ = try read(body, type: "ROUTING") }
    }

    @Test func thinWireMinimumCutIsRefused() {
        #expect(throws: LEFError.unsupportedCommand("MINIMUMCUT LENGTH")) {
            _ = try read("MINIMUMCUT 2 WIDTH 1.1 LENGTH 20 WITHIN 5 ;", type: "ROUTING")
        }
    }

    @Test func preferredEnclosureStaysApartFromTheRequiredOne() throws {
        let document = try read("""
        ENCLOSURE 0.005 0.05 ;
        PREFERENCLOSURE 0.05 0.05 ;
        PREFERENCLOSURE ABOVE 0.06 0.07 WIDTH 0.3 ;
        """)
        #expect(document.layers[0].enclosures == [.init(overhang1: 0.005, overhang2: 0.05)])
        #expect(document.layers[0].preferredEnclosures == [
            .init(.init(overhang1: 0.05, overhang2: 0.05)),
            .init(.init(overhang1: 0.06, overhang2: 0.07, side: .above), minimumWidth: 0.3)
        ])
        try expectRoundTrip(document)
    }

    @Test(arguments: ["PREFERENCLOSURE 0.1 ;", "PREFERENCLOSURE 0.1 x ;", "PREFERENCLOSURE 0.1 0.1 LENGTH 1 ;",
                      "PREFERENCLOSURE 0.1 0.1 WIDTH -1 ;", "PREFERENCLOSURE SIDE 0.1 0.1 ;", "PREFERENCLOSURE inf 0.1 ;"])
    func malformedPreferredEnclosureFails(_ body: String) {
        #expect(throws: LEFError.self) { _ = try read(body) }
    }

    @Test func rulesRequireTheirLayerType() {
        for body in ["SPACING 0.2 ADJACENTCUTS 3 WITHIN 0.3 ;", "PREFERENCLOSURE 0.1 0.1 ;"] {
            #expect(throws: LEFError.self) { _ = try read(body, type: "ROUTING") }
        }
        #expect(throws: LEFError.self) { _ = try read("MINIMUMCUT 2 WIDTH 1 ;") }
    }

    @Test func ownedValuesAreValidatedByWriterAndProjection() throws {
        var document = try read("SPACING 0.2 ;")
        document.layers[0].adjacentCutSpacings = [.init(spacing: 0.3, adjacentCutCount: 9, within: 0.3)]
        #expect(throws: LEFError.self) { _ = try LEFLibraryWriter.write(document) }
        #expect(throws: LEFError.self) { _ = try LEFTechIRConverter.toIRTechLibrary(document) }
        document.layers[0].adjacentCutSpacings = []
        document.layers[0].minimumCuts = [.init(minimumCount: 2, width: 1)]
        #expect(throws: LEFError.self) { _ = try LEFLibraryWriter.write(document) }
        document.layers[0].minimumCuts = []
        document.layers[0].preferredEnclosures = [.init(.init(overhang1: .nan, overhang2: 0))]
        #expect(throws: LEFError.self) { _ = try LEFTechIRConverter.toIRTechLibrary(document) }
    }

    @Test func heightIsRetained() throws {
        let document = try read("HEIGHT 0.93 ; THICKNESS 0.4 ;", type: "ROUTING")
        #expect(document.layers[0].height == 0.93)
        try expectRoundTrip(document)
        #expect(throws: LEFError.self) { _ = try read("HEIGHT -1 ;", type: "ROUTING") }
    }

    @Test func scalarSpacingBesideATableMustNotExceedIt() throws {
        let table = "SPACINGTABLE PARALLELRUNLENGTH 0 50 WIDTH 0 2 2 WIDTH 5 2 5 ;"
        let document = try read("SPACING 2 ; \(table)", type: "ROUTING")
        #expect(document.layers[0].spacing == 2 && document.layers[0].spacingTable?.widthEntries.count == 2)
        try expectRoundTrip(document)
        #expect(throws: LEFError.self) { _ = try read("SPACING 2.1 ; \(table)", type: "ROUTING") }
    }
}
