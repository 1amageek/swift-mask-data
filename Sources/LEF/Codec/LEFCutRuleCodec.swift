import TechIR

/// Reads and writes the conditional cut rules of cut and routing layers.
enum LEFCutRuleCodec {
    enum Spacing {
        case unconditional(Double)
        case adjacentCuts(IRTechAdjacentCutSpacing)
    }

    // MARK: SPACING

    static func readSpacing(_ tokens: [String], from start: Int) throws -> (spacing: Spacing, next: Int) {
        let (values, next) = try statement(tokens, from: start)
        guard let first = values.first else { throw LEFError.missingValue(command: "SPACING") }
        let spacing = try number(first, "SPACING")
        guard values.count > 1 else { return (.unconditional(spacing), next) }
        guard Double(values[1]) == nil else { throw LEFError.invalidStructure("SPACING requires one value and an optional condition") }
        guard values[1].uppercased() == "ADJACENTCUTS" else {
            // FIXME(INCOMPLETE_IMPLEMENTATION): Other conditions of SPACING have no retained form.
            // The preflight refuses them. They need typed source, writer and projection support first.
            throw LEFError.unsupportedCommand("SPACING \(values[1].uppercased()) in LAYER")
        }
        guard values.count == 5 || (values.count == 6 && values[5].uppercased() == "EXCEPTSAMEPGNET"),
              values[3].uppercased() == "WITHIN", let count = Int(values[2]) else {
            throw LEFError.invalidStructure("SPACING ADJACENTCUTS requires a count, WITHIN and a distance")
        }
        let rule = IRTechAdjacentCutSpacing(spacing: spacing, adjacentCutCount: count, within: try number(values[4], "SPACING WITHIN"),
                                            exemptsSameSupplyNet: values.count == 6)
        try validate(rule)
        return (.adjacentCuts(rule), next)
    }

    static func write(_ rule: IRTechAdjacentCutSpacing) -> String {
        "  SPACING \(rule.spacing) ADJACENTCUTS \(rule.adjacentCutCount) WITHIN \(rule.within)"
            + (rule.exemptsSameSupplyNet ? " EXCEPTSAMEPGNET" : "") + " ;"
    }

    // MARK: MINIMUMCUT

    static func readMinimumCut(_ tokens: [String], from start: Int) throws -> (rule: IRTechWideMetalCutRule, next: Int) {
        let (values, next) = try statement(tokens, from: start)
        guard !values.contains(where: { $0.uppercased() == "LENGTH" }) else {
            // FIXME(INCOMPLETE_IMPLEMENTATION): The rule for thin wires near wide metal has no retained form.
            // The preflight refuses it. It needs typed source, writer and projection support first.
            throw LEFError.unsupportedCommand("MINIMUMCUT LENGTH")
        }
        guard values.count >= 3, let count = Int(values[0]), values[1].uppercased() == "WIDTH" else {
            throw LEFError.invalidStructure("MINIMUMCUT requires a count, WIDTH and a width")
        }
        var rule = IRTechWideMetalCutRule(minimumCount: count, width: try number(values[2], "MINIMUMCUT WIDTH"))
        var index = 3
        if index + 1 < values.count, values[index].uppercased() == "WITHIN" {
            rule.within = try number(values[index + 1], "MINIMUMCUT WITHIN")
            index += 2
        }
        if index < values.count {
            switch values[index].uppercased() {
            case "FROMABOVE": rule.connection = .above
            case "FROMBELOW": rule.connection = .below
            default: throw LEFError.invalidStructure("MINIMUMCUT has an unknown qualifier \(values[index])")
            }
            index += 1
        }
        guard index == values.count else { throw LEFError.invalidStructure("MINIMUMCUT has extra values") }
        try validate(rule)
        return (rule, next)
    }

    static func write(_ rule: IRTechWideMetalCutRule) -> String {
        "  MINIMUMCUT \(rule.minimumCount) WIDTH \(rule.width)" + (rule.within.map { " WITHIN \($0)" } ?? "")
            + (rule.connection.map { " FROM\($0.rawValue.uppercased())" } ?? "") + " ;"
    }

    // MARK: Validation

    static func validate(_ layer: LEFLayerDef) throws {
        guard layer.adjacentCutSpacings.isEmpty || layer.type == .cut else {
            throw LEFError.invalidStructure("SPACING ADJACENTCUTS requires CUT")
        }
        guard layer.adjacentCutSpacings.count <= 1 else {
            throw LEFError.invalidStructure("A cut layer has at most one ADJACENTCUTS spacing")
        }
        try layer.adjacentCutSpacings.forEach(validate)
        guard layer.minimumCuts.isEmpty || layer.type == .routing else {
            throw LEFError.invalidStructure("MINIMUMCUT requires ROUTING")
        }
        try layer.minimumCuts.forEach(validate)
    }

    private static func validate(_ rule: IRTechAdjacentCutSpacing) throws {
        guard (2...4).contains(rule.adjacentCutCount), rule.spacing.isFinite, rule.spacing >= 0,
              rule.within.isFinite, rule.within > 0 else {
            throw LEFError.invalidStructure("ADJACENTCUTS requires two to four cuts and finite distances")
        }
    }

    private static func validate(_ rule: IRTechWideMetalCutRule) throws {
        guard rule.minimumCount > 0, rule.width.isFinite, rule.width >= 0,
              rule.within.map({ $0.isFinite && $0 > 0 }) ?? true else {
            throw LEFError.invalidStructure("MINIMUMCUT requires a positive count and finite distances")
        }
    }

    // MARK: Tokens

    private static func statement(_ tokens: [String], from start: Int) throws -> (values: [String], next: Int) {
        guard let end = tokens[(start + 1)...].firstIndex(of: ";") else {
            throw LEFError.missingSemicolon(command: tokens[start].uppercased())
        }
        return (Array(tokens[(start + 1)..<end]), end + 1)
    }

    private static func number(_ token: String, _ command: String) throws -> Double {
        guard let value = Double(token), value.isFinite else { throw LEFError.invalidNumber(command: command, value: token) }
        return value
    }
}
