import TechIR

/// An ordered antenna declaration of a macro pin.
///
/// A model statement selects the oxide of the gate areas and cumulative ratios that follow it.
/// Partial and diffusion areas do not depend on the oxide.
public enum LEFPinAntennaStatement: Hashable, Sendable, Codable {
    /// The quantity that a statement gives for the pin.
    public enum Quantity: String, Hashable, Sendable, Codable, CaseIterable {
        case partialMetalArea = "ANTENNAPARTIALMETALAREA"
        case partialMetalSideArea = "ANTENNAPARTIALMETALSIDEAREA"
        case partialCutArea = "ANTENNAPARTIALCUTAREA"
        case diffusionArea = "ANTENNADIFFAREA"
        case gateArea = "ANTENNAGATEAREA"
        case maximumAreaRatio = "ANTENNAMAXAREACAR"
        case maximumSideAreaRatio = "ANTENNAMAXSIDEAREACAR"
        case maximumCutRatio = "ANTENNAMAXCUTCAR"

        /// Whether the standard requires the layer; an omitted layer of another quantity means every layer.
        var requiresLayer: Bool {
            switch self {
            case .maximumAreaRatio, .maximumSideAreaRatio, .maximumCutRatio: true
            case .partialMetalArea, .partialMetalSideArea, .partialCutArea, .diffusionArea, .gateArea: false
            }
        }
    }

    case model(IRTechAntennaStatement.Oxide)
    /// An area in square microns or a unitless ratio.
    case value(Quantity, Double, layerName: String?)
}
