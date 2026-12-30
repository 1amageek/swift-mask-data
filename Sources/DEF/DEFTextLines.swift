import Foundation

/// The UTF-8 bytes of lines that are separated by line feeds.
struct DEFTextLines {
    private(set) var data = Data()
    private var isEmpty = true

    mutating func append(_ line: String) {
        if !isEmpty { data.append(0x0A) }
        isEmpty = false
        data.append(contentsOf: line.utf8)
    }
}
