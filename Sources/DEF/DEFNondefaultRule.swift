/// A rule that gives the wires of the nets that name it another width and spacing.
public struct DEFNondefaultRule: Hashable, Sendable, Codable {
    /// The values of one layer in database units.
    public struct Layer: Hashable, Sendable, Codable {
        public var name: String
        public var width: Int32
        public var diagonalWidth: Int32?
        public var spacing: Int32?
        public var wireExtension: Int32?

        public init(name: String, width: Int32, diagonalWidth: Int32? = nil, spacing: Int32? = nil, wireExtension: Int32? = nil) {
            self.name = name
            self.width = width
            self.diagonalWidth = diagonalWidth
            self.spacing = spacing
            self.wireExtension = wireExtension
        }
    }

    /// The least number of cuts of a via on a cut layer.
    public struct MinimumCuts: Hashable, Sendable, Codable {
        public var layerName: String
        public var count: Int32

        public init(layerName: String, count: Int32) {
            self.layerName = layerName
            self.count = count
        }
    }

    public var name: String
    /// Whether spacing beyond the one of the process is a requirement instead of a wish.
    public var hasHardSpacing: Bool
    public var layers: [Layer]
    public var viaNames: [String]
    public var viaRuleNames: [String]
    public var minimumCuts: [MinimumCuts]
    public var properties: [DEFProperty]

    public init(name: String, hasHardSpacing: Bool = false, layers: [Layer] = [], viaNames: [String] = [], viaRuleNames: [String] = [],
                minimumCuts: [MinimumCuts] = [], properties: [DEFProperty] = []) {
        self.name = name
        self.hasHardSpacing = hasHardSpacing
        self.layers = layers
        self.viaNames = viaNames
        self.viaRuleNames = viaRuleNames
        self.minimumCuts = minimumCuts
        self.properties = properties
    }
}
