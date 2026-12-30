public struct LEFPinDef: Hashable, Sendable, Codable {
    public var name: String
    public var direction: PinDirection?
    public var use: PinUse?
    public var shape: PinShape?
    public var ports: [LEFPort]
    /// The antenna declarations in source order; a model statement governs the ones after it.
    public var antennaStatements: [LEFPinAntennaStatement]
    /// The property name and the default net of a net expression, in one source string.
    public var netExpression: String?
    public var taperrule: String?
    public var properties: [LEFProperty]

    public enum PinDirection: String, Hashable, Sendable, Codable {
        case input = "INPUT"
        case output = "OUTPUT"
        case inout_ = "INOUT"
        case feedthru = "FEEDTHRU"
    }

    public enum PinUse: String, Hashable, Sendable, Codable {
        case signal = "SIGNAL"
        case power = "POWER"
        case ground = "GROUND"
        case clock = "CLOCK"
        case analog = "ANALOG"
    }

    public enum PinShape: String, Hashable, Sendable, Codable {
        case abutment = "ABUTMENT"
        case ring = "RING"
        case feedthru = "FEEDTHRU"
    }

    public init(name: String, direction: PinDirection? = nil, use: PinUse? = nil,
                shape: PinShape? = nil, ports: [LEFPort] = [],
                antennaStatements: [LEFPinAntennaStatement] = [], netExpression: String? = nil,
                taperrule: String? = nil,
                properties: [LEFProperty] = []) {
        self.name = name
        self.direction = direction
        self.use = use
        self.shape = shape
        self.ports = ports
        self.antennaStatements = antennaStatements
        self.netExpression = netExpression
        self.taperrule = taperrule
        self.properties = properties
    }
}
