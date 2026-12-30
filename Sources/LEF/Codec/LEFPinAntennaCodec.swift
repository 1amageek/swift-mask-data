import TechIR

/// Reads and writes the antenna declarations of macro pins without evaluating them.
enum LEFPinAntennaCodec {
    static let commands = Set(LEFPinAntennaStatement.Quantity.allCases.map(\.rawValue) + ["ANTENNAMODEL"])

    static func read(_ tokens: [String], from start: Int) throws -> (statement: LEFPinAntennaStatement, next: Int) {
        let command = tokens[start].uppercased()
        guard let end = tokens[(start + 1)...].firstIndex(of: ";") else { throw LEFError.missingSemicolon(command: command) }
        let values = Array(tokens[(start + 1)..<end])
        let statement: LEFPinAntennaStatement
        if command == "ANTENNAMODEL" {
            guard values.count == 1, let oxide = IRTechAntennaStatement.Oxide(rawValue: values[0].lowercased()) else {
                throw LEFError.invalidStructure("ANTENNAMODEL requires OXIDE1 through OXIDE4")
            }
            statement = .model(oxide)
        } else {
            guard let quantity = LEFPinAntennaStatement.Quantity(rawValue: command) else {
                throw LEFError.unsupportedCommand(command)
            }
            guard values.count == 1 || (values.count == 3 && values[1].uppercased() == "LAYER") else {
                throw LEFError.invalidStructure("\(command) requires a value and an optional LAYER")
            }
            guard let value = Double(values[0]) else { throw LEFError.invalidNumber(command: command, value: values[0]) }
            statement = .value(quantity, value, layerName: values.count == 3 ? values[2] : nil)
        }
        try validate(statement)
        return (statement, end + 1)
    }

    static func validate(_ statement: LEFPinAntennaStatement) throws {
        guard case .value(let quantity, let value, let layer) = statement else { return }
        guard value.isFinite, value >= 0 else {
            throw LEFError.invalidNumber(command: quantity.rawValue, value: String(value))
        }
        guard layer != nil || !quantity.requiresLayer else {
            throw LEFError.invalidStructure("\(quantity.rawValue) requires LAYER")
        }
        if let layer {
            guard !layer.isEmpty, !layer.contains(where: { $0.isWhitespace || ";\"#".contains($0) }) else {
                throw LEFError.invalidStructure("\(quantity.rawValue) requires one unquoted layer name")
            }
        }
    }

    static func write(_ statement: LEFPinAntennaStatement) throws -> String {
        try validate(statement)
        switch statement {
        case .model(let oxide): return "    ANTENNAMODEL \(oxide.rawValue.uppercased()) ;"
        case .value(let quantity, let value, let layer):
            return "    \(quantity.rawValue) \(value)" + (layer.map { " LAYER \($0)" } ?? "") + " ;"
        }
    }
}
