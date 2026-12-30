import Foundation
import Testing
@testable import LEF

/// Reads unchanged views of open processes; the variable names a directory that holds only `.lef` and `.tlef` files.
@Suite("Unchanged open process views", .timeLimit(.minutes(2)),
       .enabled(if: ProcessInfo.processInfo.environment["LEF_OPEN_PROCESS_DIRECTORY"] != nil))
struct LEFOpenProcessSourceTests {
    @Test func everyViewIsReadAndWrittenWithoutLoss() throws {
        let directory = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["LEF_OPEN_PROCESS_DIRECTORY"]))
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        #expect(!files.isEmpty)
        for file in files.sorted(by: { $0.path < $1.path }) {
            let source = try Data(contentsOf: file), document = try LEFLibraryReader.read(source)
            #expect(!document.layers.isEmpty || !document.macros.isEmpty)
            let written = try LEFLibraryWriter.write(document)
            #expect(try LEFLibraryReader.read(written) == document, "\(file.lastPathComponent)")
            // The count of each statement shows that the first read dropped nothing.
            #expect(try statementCounts(source) == statementCounts(written), "\(file.lastPathComponent)")
        }
    }

    private func statementCounts(_ data: Data) throws -> [String: Int] {
        let tokens = try LEFTokenizer.tokenize(try #require(String(data: data, encoding: .utf8)))
        let names: Set<String> = [
            "SPACING", "ADJACENTCUTS", "MINIMUMCUT", "PREFERENCLOSURE", "HEIGHT", "THICKNESS", "WIDTH", "AREA", "SPACINGTABLE",
            "RESISTANCE", "CAPACITANCE", "EDGECAPACITANCE", "DCCURRENTDENSITY", "NETEXPR", "RECT", "POLYGON", "MACRO", "DIRECTION", "USE",
            "SHAPE", "CLASS", "SITE", "FOREIGN", "VIARULE", "MINENCLOSEDAREA", "MAXWIDTH", "MINWIDTH", "NAMESCASESENSITIVE"
        ]
        return tokens.map { $0.uppercased() }.filter { names.contains($0) || $0.hasPrefix("ANTENNA") }
            .reduce(into: [:]) { $0[$1, default: 0] += 1 }
    }
}
