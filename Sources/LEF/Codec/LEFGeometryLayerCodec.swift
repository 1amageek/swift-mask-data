/// Reads and writes the layer selection of pin and obstruction shapes.
enum LEFGeometryLayerCodec {
    struct Selection {
        var layerName: String
        var spacingCondition: LEFPort.SpacingCondition?
        var admitsSupplyRouting: Bool
        var next: Int
    }

    static func read(_ tokens: [String], from start: Int) throws -> Selection {
        guard let end = tokens[(start + 1)...].firstIndex(of: ";") else { throw LEFError.missingSemicolon(command: "LAYER") }
        var values = Array(tokens[(start + 1)..<end])
        guard !values.isEmpty else { throw LEFError.missingValue(command: "LAYER") }
        var selection = Selection(layerName: values.removeFirst(), admitsSupplyRouting: false, next: end + 1)
        if values.first?.uppercased() == "EXCEPTPGNET" {
            selection.admitsSupplyRouting = true
            values.removeFirst()
        }
        if !values.isEmpty {
            guard values.count == 2 else { throw LEFError.invalidStructure("LAYER accepts one spacing condition for its shapes") }
            guard let value = Double(values[1]) else { throw LEFError.invalidNumber(command: "LAYER", value: values[1]) }
            switch values[0].uppercased() {
            case "SPACING": selection.spacingCondition = .minimumSpacing(value)
            case "DESIGNRULEWIDTH": selection.spacingCondition = .effectiveWidth(value)
            default: throw LEFError.unsupportedCommand("\(values[0].uppercased()) in LAYER of shapes")
            }
        }
        try validate(selection.spacingCondition)
        return selection
    }

    static func write(_ port: LEFPort) throws -> String {
        try validate(port.spacingCondition)
        let condition = switch port.spacingCondition {
        case .minimumSpacing(let value): " SPACING \(value)"
        case .effectiveWidth(let value): " DESIGNRULEWIDTH \(value)"
        case nil: ""
        }
        return "LAYER \(port.layerName)" + (port.admitsSupplyRouting ? " EXCEPTPGNET" : "") + condition + " ;"
    }

    private static func validate(_ condition: LEFPort.SpacingCondition?) throws {
        switch condition {
        case .minimumSpacing(let value), .effectiveWidth(let value):
            guard value.isFinite, value >= 0 else { throw LEFError.invalidNumber(command: "LAYER", value: String(value)) }
        case nil: break
        }
    }
}
