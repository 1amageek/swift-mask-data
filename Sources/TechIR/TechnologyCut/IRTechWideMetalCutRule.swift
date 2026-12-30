/// The number of cuts that a via needs where it touches wide metal of a routing layer.
public struct IRTechWideMetalCutRule: Hashable, Sendable, Codable {
    /// The side of the routing layer from which a via connects.
    public enum Connection: String, Hashable, Sendable, Codable {
        case above, below
    }

    /// The least number of cuts.
    public var minimumCount: Int
    /// The metal width in microns above which the rule applies.
    public var width: Double
    /// The distance in microns below which cuts count together, or `nil` when the source sets no distance.
    public var within: Double?
    /// The side of the connection, or `nil` when the rule applies to both sides.
    public var connection: Connection?

    public init(minimumCount: Int, width: Double, within: Double? = nil, connection: Connection? = nil) {
        self.minimumCount = minimumCount
        self.width = width
        self.within = within
        self.connection = connection
    }
}
