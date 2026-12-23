/// Whether the looper there is can go on in a rig whose input runs at a
/// given rate. The looper records the input's samples one for one, so it
/// runs at the input's rate; the engine's mixer converts what it plays to
/// the output's. One made at another rate would put every new layer off
/// pitch and off length against the loop, so the looper is made anew at
/// the input's rate, and the layers it kept go with it.
public enum LooperFit: Equatable, Sendable {
    /// The looper runs at the input's rate: it goes on, with its layers.
    case keeps
    /// A new looper at the input's rate is made; `layersLost` says
    /// whether the old one had layers, which go.
    case makesAnew(layersLost: Bool)

    /// The fit of a looper at `looperRate`, with `layers` kept, nil when
    /// there is none yet, to an input at `inputRate`.
    public init(looperRate: Double?, layers: Int, inputRate: Double) {
        if let looperRate, looperRate == inputRate {
            self = .keeps
        } else {
            self = .makesAnew(layersLost: looperRate != nil && layers > 0)
        }
    }
}
