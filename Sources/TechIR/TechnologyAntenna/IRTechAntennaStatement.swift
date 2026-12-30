/// An ordered antenna declaration; oxide scope follows preceding model statements.
public enum IRTechAntennaStatement: Hashable, Sendable, Codable {
    public enum Oxide: String, Hashable, Sendable, Codable {
        case oxide1, oxide2, oxide3, oxide4
    }

    /// The conductor area that a ratio divides by gate area.
    ///
    /// Kinds without `diffusion` limit conductors that reach no diffusion. Cumulative kinds add the layers below.
    public enum RatioKind: String, Hashable, Sendable, Codable, CaseIterable {
        /// The metal area of a routing layer or the cut area of a cut layer.
        case area, diffusionArea, cumulativeArea, cumulativeDiffusionArea
        /// The sidewall area of a routing layer.
        case sideArea, diffusionSideArea, cumulativeSideArea, cumulativeDiffusionSideArea

        public var isSideArea: Bool {
            switch self {
            case .area, .diffusionArea, .cumulativeArea, .cumulativeDiffusionArea: false
            case .sideArea, .diffusionSideArea, .cumulativeSideArea, .cumulativeDiffusionSideArea: true
            }
        }

        /// Whether the ratio limits conductors connected to diffusion, and may depend on the diffusion area.
        public var isForDiffusion: Bool {
            switch self {
            case .diffusionArea, .cumulativeDiffusionArea, .diffusionSideArea, .cumulativeDiffusionSideArea: true
            case .area, .cumulativeArea, .sideArea, .cumulativeSideArea: false
            }
        }
    }

    public struct Point: Hashable, Sendable, Codable {
        public var diffusionAreaSquareMicrons: Double
        public var ratio: Double

        public init(diffusionAreaSquareMicrons: Double, ratio: Double) {
            self.diffusionAreaSquareMicrons = diffusionAreaSquareMicrons
            self.ratio = ratio
        }
    }

    public enum RatioValue: Hashable, Sendable, Codable {
        case scalar(Double)
        /// Linear interpolation between ordered diffusion-area coordinates.
        case piecewiseLinear([Point])
    }

    case model(Oxide)
    case ratio(kind: RatioKind, value: RatioValue)
}
