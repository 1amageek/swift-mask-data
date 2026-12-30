import TechIR

/// Retains exact opposing overhang pairs and adjacent-layer direction.
enum LEFLayerEnclosureCodec {
    static func read(_ tokens: [String], from start: Int) throws -> (enclosure: IRTechLayerEnclosure, next: Int) {
        guard let end = tokens[(start + 1)...].firstIndex(of: ";") else {
            throw LEFError.missingSemicolon(command: "ENCLOSURE")
        }
        var index = start + 1
        var side: IRTechLayerEnclosure.Side?
        if index < end, let value = IRTechLayerEnclosure.Side(rawValue: tokens[index].lowercased()) {
            side = value
            index += 1
        }
        for token in tokens[index..<end] where ["WIDTH", "LENGTH", "EXCEPTEXTRACUT"].contains(token.uppercased()) {
            // FIXME(INCOMPLETE_IMPLEMENTATION): Conditional layer enclosures lack retained
            // selectors. Production LEF preflight refuses them until source/writer/
            // projection contracts and exact geometric selection are implemented.
            throw LEFError.unsupportedCommand("ENCLOSURE \(token.uppercased()) in LAYER")
        }
        guard end - index == 2, let first = Double(tokens[index]), let second = Double(tokens[index + 1]) else {
            throw LEFError.invalidStructure("ENCLOSURE requires optional ABOVE/BELOW and two overhangs")
        }
        let enclosure = IRTechLayerEnclosure(overhang1: first, overhang2: second, side: side)
        try validate([enclosure], layerType: .cut)
        return (enclosure, end + 1)
    }

    /// Reads a preferred enclosure, which may start at a metal width.
    static func readPreferred(_ tokens: [String], from start: Int) throws -> (enclosure: IRTechPreferredEnclosure, next: Int) {
        guard let end = tokens[(start + 1)...].firstIndex(of: ";") else {
            throw LEFError.missingSemicolon(command: "PREFERENCLOSURE")
        }
        var values = Array(tokens[(start + 1)..<end])
        let side = values.first.flatMap { IRTechLayerEnclosure.Side(rawValue: $0.lowercased()) }
        if side != nil { values.removeFirst() }
        guard values.count == 2 || (values.count == 4 && values[2].uppercased() == "WIDTH") else {
            throw LEFError.invalidStructure("PREFERENCLOSURE requires optional ABOVE/BELOW, two overhangs and an optional WIDTH")
        }
        let numbers = try (values.prefix(2) + values.dropFirst(3)).map { token in
            guard let value = Double(token) else { throw LEFError.invalidNumber(command: "PREFERENCLOSURE", value: token) }
            return value
        }
        let enclosure = IRTechPreferredEnclosure(.init(overhang1: numbers[0], overhang2: numbers[1], side: side),
                                                 minimumWidth: numbers.count == 3 ? numbers[2] : nil)
        try validate(preferred: [enclosure], layerType: .cut)
        return (enclosure, end + 1)
    }

    static func validate(preferred: [IRTechPreferredEnclosure], layerType: LEFLayerDef.LayerType) throws {
        guard preferred.isEmpty || layerType == .cut else {
            throw LEFError.invalidStructure("PREFERENCLOSURE requires CUT")
        }
        try validate(preferred.map(\.enclosure), layerType: layerType)
        for case let width? in preferred.map(\.minimumWidth) where !width.isFinite || width < 0 {
            throw LEFError.invalidNumber(command: "PREFERENCLOSURE WIDTH", value: String(width))
        }
    }

    static func writePreferred(_ preferred: IRTechPreferredEnclosure) -> String {
        let enclosure = preferred.enclosure
        let qualifier = enclosure.side.map { $0.rawValue.uppercased() + " " } ?? ""
        return "  PREFERENCLOSURE \(qualifier)\(enclosure.overhang1) \(enclosure.overhang2)"
            + (preferred.minimumWidth.map { " WIDTH \($0)" } ?? "") + " ;"
    }

    static func validate(_ enclosures: [IRTechLayerEnclosure], layerType: LEFLayerDef.LayerType) throws {
        guard enclosures.isEmpty || layerType == .cut else {
            throw LEFError.invalidStructure("Layer ENCLOSURE requires CUT")
        }
        for enclosure in enclosures {
            guard enclosure.overhang1.isFinite, enclosure.overhang2.isFinite else {
                throw LEFError.invalidNumber(command: "ENCLOSURE", value: "non-finite")
            }
        }
    }

    static func write(_ enclosure: IRTechLayerEnclosure) -> String {
        let qualifier = enclosure.side.map { $0.rawValue.uppercased() + " " } ?? ""
        return "  ENCLOSURE \(qualifier)\(enclosure.overhang1) \(enclosure.overhang2) ;"
    }
}
