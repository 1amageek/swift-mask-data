import Foundation
import Testing
import LayoutIR
@testable import DEF

@Suite struct DEFNondefaultRuleTests {
    private static let source = """
    VERSION 5.8 ;
    DESIGN ruled ;
    UNITS DISTANCE MICRONS 1000 ;

    NONDEFAULTRULES 2 ;
      - wide + HARDSPACING + LAYER m1 WIDTH 200 SPACING 300 + LAYER m2 WIDTH 280 DIAGWIDTH 300 SPACING 400 WIREEXT 140 + VIA V12 + VIARULE VR + MINCUTS v1 2 ;
      - far + LAYER m1 WIDTH 100 ;
    END NONDEFAULTRULES

    NETS 1 ;
      - clk ( PIN clk ) ( u A ) + NONDEFAULTRULE wide + USE SIGNAL + ROUTED m1 TAPER ( 0 0 50 ) ( 200 0 0 ) NEW m1 ( 200 0 0 ) ( 900 0 100 ) V12 NEW m2 TAPER ( 900 0 ) RECT ( -50 -50 50 50 ) ;
    END NETS

    SPECIALNETS 1 ;
      - VSS + USE GROUND + ROUTED m2 400 + SHAPE STRIPE ( 0 0 ) ( 0 900 ) + SHIELD clk m1 100 ( 200 500 ) ( 900 500 ) NEW m1 0 ( 200 500 ) V12 + ROUTED m1 100 ( 0 800 ) ( 900 800 ) ;
    END SPECIALNETS

    END DESIGN
    """

    @Test func everyClauseSurvivesAndBytesRepeat() throws {
        let document = try DEFLibraryReader.read(Data(Self.source.utf8))
        #expect(document.nondefaultRules == [
            .init(name: "wide", hasHardSpacing: true, layers: [
                .init(name: "m1", width: 200, spacing: 300), .init(name: "m2", width: 280, diagonalWidth: 300, spacing: 400, wireExtension: 140),
            ], viaNames: ["V12"], viaRuleNames: ["VR"], minimumCuts: [.init(layerName: "v1", count: 2)]),
            .init(name: "far", layers: [.init(name: "m1", width: 100)]),
        ])
        let net = try #require(document.nets.first)
        #expect(net.nondefaultRule == "wide" && net.use == .signal && net.connections.count == 2)
        #expect(net.routing.map(\.taper) == [true, false, true])
        #expect(net.routing[1].viaName == "V12" && net.routing[2].patch != nil)
        #expect(document.specialNets[0].routing.map(\.shieldedNet) == [nil, "clk", "clk", nil])
        let written = try DEFLibraryWriter.write(document)
        #expect(try DEFLibraryReader.read(written) == document)
        #expect(String(decoding: written, as: UTF8.self).split(separator: "\n") == Self.source.split(separator: "\n").map { $0[...] })
    }

    @Test(arguments: [
        "- wide + LAYER m1 SPACING 3 ;", "- wide + LAYER m1 WIDTH ;", "- wide + LAYER m1 WIDTH 3 DEPTH 4 ;", "- wide + UNKNOWN 3 ;", "- wide + LAYER m1 WIDTH 3",
        "- + LAYER m1 WIDTH 3 ;", "- wide + MINCUTS v1 ;", "wide ;",
    ]) func incompleteRulesAreRefused(_ rule: String) {
        #expect(throws: DEFError.self) { try DEFLibraryReader.read(Data("NONDEFAULTRULES 1 ; \(rule) END NONDEFAULTRULES END DESIGN".utf8)) }
    }

    @Test(arguments: ["+ NONDEFAULTRULE ;", "+ NONDEFAULTRULE a + NONDEFAULTRULE b ;", "+ ROUTED m1 TAPERRULE a ( 0 0 ) ( 9 0 ) ;"])
    func ambiguousNetsAreRefused(_ clause: String) {
        #expect(throws: DEFError.self) { try DEFLibraryReader.read(Data("NETS 1 ; - n \(clause) END NETS END DESIGN".utf8)) }
    }

    @Test func aShieldNeedsItsNet() throws {
        #expect(throws: DEFError.self) { try DEFLibraryReader.read(Data("SPECIALNETS 1 ; - VSS + SHIELD ( 0 0 ) ( 9 0 ) ; END SPECIALNETS END DESIGN".utf8)) }
        let points = [DEFRoutePoint(x: 0, y: 0), DEFRoutePoint(x: 9, y: 0)]
        for segments in [[DEFRouteSegment(status: .shield, layerName: "m1", width: 2, points: points)],
                         [DEFRouteSegment(status: .routed, layerName: "m1", width: 2, points: points, shieldedNet: "a")],
                         [DEFRouteSegment(status: .shield, layerName: "m1", width: 2, points: points, shieldedNet: "a"),
                          DEFRouteSegment(status: .new_, layerName: "m1", width: 2, points: points, shieldedNet: "b")]] {
            #expect(throws: DEFError.self) { try DEFLibraryWriter.write(DEFDocument(specialNets: [DEFSpecialNet(name: "VSS", routing: segments)])) }
        }
    }

    @Test(arguments: ["NETS 1 ; - n + ROUTED m1 TAPER ( 0 0 ) ( 9 0 ) ; END NETS", "NETS 1 ; - n + NONDEFAULTRULE wide ; END NETS",
                      "SPECIALNETS 1 ; - n + SHIELD a m1 2 ( 0 0 ) ( 9 0 ) ; END SPECIALNETS"])
    func extractionRefusesThem(_ section: String) {
        #expect(throws: DEFError.self) {
            try DEFLibraryReader.readForRoutedPEX(Data("VERSION 5.8 ; DESIGN d ; UNITS DISTANCE MICRONS 1000 ; \(section) END DESIGN".utf8), maximumSourceBytes: 10_000, isCancelled: { false })
        }
    }
}
