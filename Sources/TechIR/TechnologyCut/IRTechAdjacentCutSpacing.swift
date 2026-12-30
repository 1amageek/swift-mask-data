/// A cut-layer spacing that applies to a cut with several other cuts nearby.
///
/// A cut that has at least `adjacentCutCount` other cuts closer than `within` needs `spacing` to its neighbors.
/// The rule adds to the unconditional spacing of the layer and never replaces it.
public struct IRTechAdjacentCutSpacing: Hashable, Sendable, Codable {
    /// The required edge-to-edge distance in microns.
    public var spacing: Double
    /// The number of adjacent cuts that activates the rule: two, three or four.
    public var adjacentCutCount: Int
    /// The edge-to-edge distance in microns below which another cut is adjacent.
    public var within: Double
    /// Whether cuts on one power or ground net are exempt.
    public var exemptsSameSupplyNet: Bool

    public init(spacing: Double, adjacentCutCount: Int, within: Double, exemptsSameSupplyNet: Bool = false) {
        self.spacing = spacing
        self.adjacentCutCount = adjacentCutCount
        self.within = within
        self.exemptsSameSupplyNet = exemptsSameSupplyNet
    }
}
