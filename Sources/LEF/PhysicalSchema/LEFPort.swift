public struct LEFPort: Hashable, Sendable, Codable {
    public var layerName: String
    public var rects: [LEFRect]
    public var polygons: [[LEFPoint]]
    public var paths: [LEFPath]
    public var vias: [LEFPortVia]
    public var portClass: PortClass?
    /// The spacing condition of the shapes, or `nil` when the rules of the layer apply.
    public var spacingCondition: SpacingCondition?
    /// Whether the shapes block signal routing but not power and ground routing.
    public var admitsSupplyRouting: Bool

    /// A spacing condition that replaces the spacing rules of the layer around these shapes.
    public enum SpacingCondition: Hashable, Sendable, Codable {
        /// The least distance in microns to any other shape.
        case minimumSpacing(Double)
        /// The width in microns that spacing rules assume for the shapes.
        case effectiveWidth(Double)
    }

    public enum PortClass: String, Hashable, Sendable, Codable {
        case none = "NONE"
        case core = "CORE"
        case bump = "BUMP"
    }

    public init(layerName: String, rects: [LEFRect], polygons: [[LEFPoint]] = [],
                vias: [LEFPortVia] = [], portClass: PortClass? = nil) {
        self.init(layerName: layerName, rects: rects, polygons: polygons, paths: [], vias: vias, portClass: portClass)
    }

    public init(layerName: String, rects: [LEFRect], polygons: [[LEFPoint]] = [], paths: [LEFPath],
                vias: [LEFPortVia] = [], portClass: PortClass? = nil, spacingCondition: SpacingCondition? = nil,
                admitsSupplyRouting: Bool = false) {
        self.spacingCondition = spacingCondition
        self.admitsSupplyRouting = admitsSupplyRouting
        self.layerName = layerName
        self.rects = rects
        self.polygons = polygons
        self.paths = paths
        self.vias = vias
        self.portClass = portClass
    }

    private enum CodingKeys: String, CodingKey {
        case layerName, rects, polygons, paths, vias, portClass, spacingCondition, admitsSupplyRouting
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        spacingCondition = try container.decodeIfPresent(SpacingCondition.self, forKey: .spacingCondition)
        admitsSupplyRouting = try container.decodeIfPresent(Bool.self, forKey: .admitsSupplyRouting) ?? false
        layerName = try container.decode(String.self, forKey: .layerName)
        rects = try container.decode([LEFRect].self, forKey: .rects)
        polygons = try container.decode([[LEFPoint]].self, forKey: .polygons)
        paths = try container.decodeIfPresent([LEFPath].self, forKey: .paths) ?? []
        vias = try container.decode([LEFPortVia].self, forKey: .vias)
        portClass = try container.decodeIfPresent(PortClass.self, forKey: .portClass)
    }
}
