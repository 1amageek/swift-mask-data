import CircuiteFoundation
import DEF
import Foundation
import GDSII
import LEF
import LayoutIR
import OASIS
import Testing

/// Every codec reports its work in small amounts, and an error of the caller ends it.
@Suite struct CodecProgressTests {
    private struct Stop: Error, Equatable {}

    private static let count = 400

    private static func library() throws -> IRLibrary {
        let elements = (0..<count).map { index -> IRElement in
            let x = Int32(index * 10), width: Int32 = 5
            return .boundary(IRBoundary(layer: 1, datatype: 0, points: [
                IRPoint(x: x, y: 0), IRPoint(x: x + width, y: 0), IRPoint(x: x + width, y: 5), IRPoint(x: x, y: 5), IRPoint(x: x, y: 0),
            ]))
        }
        return IRLibrary(name: "L", databaseUnitScale: try DatabaseUnitScale(databaseUnitsPerMicrometer: 1000), cells: [IRCell(name: "C", elements: elements)])
    }

    private static func document() -> DEFDocument {
        var document = DEFDocument(designName: "D")
        document.components = (0..<count).map { DEFComponent(name: "u\($0)", macro: "INV") }
        return document
    }

    private static let lef = """
        VERSION 5.8 ;
        MACRO M
          CLASS CORE ;
          SIZE 10 BY 10 ;
          OBS
            LAYER m1 ;
        \((0..<count).map { "    RECT 0 0 \($0 + 1) 1 ;" }.joined(separator: "\n"))
          END
        END M
        END LIBRARY
        """

    private static let codecs: [(name: String, run: @Sendable (CodecProgress) throws -> Void)] = [
        ("read GDSII", { _ = try GDSLibraryReader.read(GDSLibraryWriter.write(library()), progress: $0) }),
        ("write GDSII", { _ = try GDSLibraryWriter.write(library(), progress: $0) }),
        ("read OASIS", { _ = try OASISLibraryReader.read(OASISLibraryWriter.write(library()), progress: $0) }),
        ("write OASIS", { _ = try OASISLibraryWriter.write(library(), progress: $0) }),
        ("read DEF", { _ = try DEFLibraryReader.read(DEFLibraryWriter.write(document()), progress: $0) }),
        ("write DEF", { _ = try DEFLibraryWriter.write(document(), progress: $0) }),
        ("read LEF", { _ = try LEFLibraryReader.read(Data(lef.utf8), progress: $0) }),
    ]

    @Test(arguments: codecs.indices) func workIsReportedAndTheErrorOfTheCallerPasses(_ index: Int) throws {
        let codec = Self.codecs[index]
        var calls = 0, work = 0, largest = 0
        try codec.run {
            calls += 1
            work += $0
            largest = max(largest, $0)
        }
        #expect(work >= Self.count, "\(codec.name)")
        #expect(largest <= 256, "\(codec.name) reported \(largest) units at once")
        for limit in [1, calls / 3, calls / 2, calls] {
            var used = 0
            #expect(throws: Stop.self, "\(codec.name)") {
                try codec.run { _ in
                    used += 1
                    if used == limit { throw Stop() }
                }
            }
            #expect(used == limit, "\(codec.name) continued after the error")
        }
    }

    /// The expansion of a repetition and of a compressed block is work, however few bytes state it.
    @Test func expansionIsCountedBeforeItsMemoryIsTaken() throws {
        var writer = OASISWriter()
        writer.writeByte(0)
        writer.writeUnsignedInteger(1 << 50)
        writer.writeUnsignedInteger(1)
        writer.writeByte(0)
        var reader = OASISReader(data: writer.data)
        #expect(throws: Stop.self) {
            try reader.handleCBlock { if $0 > 1_000_000 { throw Stop() } }
        }
    }
}
