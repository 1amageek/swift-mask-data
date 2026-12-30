/// An enclosure that improves yield where it costs little; a layout that does not meet it stays legal.
public struct IRTechPreferredEnclosure: Hashable, Sendable, Codable {
    public var enclosure: IRTechLayerEnclosure
    /// The metal width in microns from which the preference applies, or `nil` for every width.
    public var minimumWidth: Double?

    public init(_ enclosure: IRTechLayerEnclosure, minimumWidth: Double? = nil) {
        self.enclosure = enclosure
        self.minimumWidth = minimumWidth
    }
}
