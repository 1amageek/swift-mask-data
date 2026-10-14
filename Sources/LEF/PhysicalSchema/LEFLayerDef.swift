import TechIR

public struct LEFLayerDef: Hashable, Sendable, Codable {
    public var antennaStatements: [IRTechAntennaStatement]
    public var properties: [IRTechPropertyAssignment]
    public var subtype: IRTechLayerSubtype?
    public var name: String
    public var type: LayerType
    public var direction: Direction?
    public var pitch: IRTechAxisValue?
    public var width: Double?
    public var spacing: Double?
    public var offset: IRTechAxisValue?
    public var resistance: Double?
    public var capacitance: Double?
    public var edgeCapacitance: Double?
    public var thickness: Double?
    public var minwidth: Double?
    public var maxwidth: Double?
    public var area: Double?
    public var enclosure: LEFEnclosure?
    public var spacingTable: LEFSpacingTable?
    public var minimumDensity: Double?
    public var maximumDensity: Double?
    public var densityCheckWindow: DensityCheckWindow?
    public var densityCheckStep: Double?

    public struct DensityCheckWindow: Hashable, Sendable, Codable {
        public var length: Double
        public var width: Double

        public init(length: Double, width: Double) {
            self.length = length
            self.width = width
        }
    }

    public enum LayerType: String, Hashable, Sendable, Codable {
        case routing = "ROUTING"
        case cut = "CUT"
        case masterslice = "MASTERSLICE"
        case overlap = "OVERLAP"
        case implant = "IMPLANT"
    }

    public enum Direction: String, Hashable, Sendable, Codable {
        case horizontal = "HORIZONTAL"
        case vertical = "VERTICAL"
    }

    public init(name: String, type: LayerType, direction: Direction? = nil,
                pitch: IRTechAxisValue? = nil, width: Double? = nil, spacing: Double? = nil,
                offset: IRTechAxisValue? = nil, resistance: Double? = nil,
                capacitance: Double? = nil, edgeCapacitance: Double? = nil,
                thickness: Double? = nil, minwidth: Double? = nil,
                maxwidth: Double? = nil, area: Double? = nil,
                enclosure: LEFEnclosure? = nil, spacingTable: LEFSpacingTable? = nil,
                minimumDensity: Double? = nil, maximumDensity: Double? = nil,
                densityCheckWindow: DensityCheckWindow? = nil,
                densityCheckStep: Double? = nil,
                properties: [IRTechPropertyAssignment] = [], subtype: IRTechLayerSubtype? = nil,
                antennaStatements: [IRTechAntennaStatement] = []) {
        self.antennaStatements = antennaStatements
        self.properties = properties
        self.subtype = subtype
        self.name = name
        self.type = type
        self.direction = direction
        self.pitch = pitch
        self.width = width
        self.spacing = spacing
        self.offset = offset
        self.resistance = resistance
        self.capacitance = capacitance
        self.edgeCapacitance = edgeCapacitance
        self.thickness = thickness
        self.minwidth = minwidth
        self.maxwidth = maxwidth
        self.area = area
        self.enclosure = enclosure
        self.spacingTable = spacingTable
        self.minimumDensity = minimumDensity
        self.maximumDensity = maximumDensity
        self.densityCheckWindow = densityCheckWindow
        self.densityCheckStep = densityCheckStep
    }
    private enum CodingKeys: String, CodingKey {
        case antennaStatements, properties, subtype, name, type, direction, pitch, width, spacing, offset, resistance, capacitance, edgeCapacitance, thickness, minwidth, maxwidth, area, enclosure, spacingTable, minimumDensity, maximumDensity, densityCheckWindow, densityCheckStep
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        antennaStatements = try values.decodeIfPresent([IRTechAntennaStatement].self, forKey: .antennaStatements) ?? []
        properties = try values.decodeIfPresent([IRTechPropertyAssignment].self, forKey: .properties) ?? []
        subtype = try values.decodeIfPresent(IRTechLayerSubtype.self, forKey: .subtype)
        name = try values.decode(String.self, forKey: .name)
        type = try values.decode(LayerType.self, forKey: .type)
        direction = try values.decodeIfPresent(Direction.self, forKey: .direction)
        pitch = try values.decodeIfPresent(IRTechAxisValue.self, forKey: .pitch)
        width = try values.decodeIfPresent(Double.self, forKey: .width)
        spacing = try values.decodeIfPresent(Double.self, forKey: .spacing)
        offset = try values.decodeIfPresent(IRTechAxisValue.self, forKey: .offset)
        resistance = try values.decodeIfPresent(Double.self, forKey: .resistance)
        capacitance = try values.decodeIfPresent(Double.self, forKey: .capacitance)
        edgeCapacitance = try values.decodeIfPresent(Double.self, forKey: .edgeCapacitance)
        thickness = try values.decodeIfPresent(Double.self, forKey: .thickness)
        minwidth = try values.decodeIfPresent(Double.self, forKey: .minwidth)
        maxwidth = try values.decodeIfPresent(Double.self, forKey: .maxwidth)
        area = try values.decodeIfPresent(Double.self, forKey: .area)
        enclosure = try values.decodeIfPresent(LEFEnclosure.self, forKey: .enclosure)
        spacingTable = try values.decodeIfPresent(LEFSpacingTable.self, forKey: .spacingTable)
        minimumDensity = try values.decodeIfPresent(Double.self, forKey: .minimumDensity)
        maximumDensity = try values.decodeIfPresent(Double.self, forKey: .maximumDensity)
        densityCheckWindow = try values.decodeIfPresent(DensityCheckWindow.self, forKey: .densityCheckWindow)
        densityCheckStep = try values.decodeIfPresent(Double.self, forKey: .densityCheckStep)
    }

}

public struct LEFEnclosure: Hashable, Sendable, Codable {
    public var overhang1: Double
    public var overhang2: Double

    public init(overhang1: Double, overhang2: Double) {
        self.overhang1 = overhang1
        self.overhang2 = overhang2
    }
}

public struct LEFSpacingTable: Hashable, Sendable, Codable {
    public var parallelRunLengths: [Double]
    public var widthEntries: [WidthEntry]

    public struct WidthEntry: Hashable, Sendable, Codable {
        public var width: Double
        public var spacings: [Double]

        public init(width: Double, spacings: [Double]) {
            self.width = width
            self.spacings = spacings
        }
    }

    public init(parallelRunLengths: [Double], widthEntries: [WidthEntry]) {
        self.parallelRunLengths = parallelRunLengths
        self.widthEntries = widthEntries
    }
}
