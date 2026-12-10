/// The click session steps keep: each step's tempo at one click a beat,
/// as a step's tempo is one note per click. When the steps with a tempo
/// end, the clicks a beat the person chose before them come back.
public struct StepTime: Sendable {
    /// The clicks a beat before the steps, while following them.
    private var chosenClicksPerBeat: Int?

    /// Not following a step yet.
    public init() {}

    /// Keeps `settings` at a step's `bpm`, once a beat; with nil, as the
    /// steps with a tempo end, gives back the clicks a beat chosen before
    /// them, unless the person chose others meanwhile. The tempo stays.
    public mutating func follow(_ bpm: Int?, in settings: inout MetronomeSettings) {
        if let bpm {
            if chosenClicksPerBeat == nil { chosenClicksPerBeat = settings.clicksPerBeat }
            settings.tempoBPM = Double(bpm)
            settings.clicksPerBeat = 1
        } else if let chosen = chosenClicksPerBeat {
            if settings.clicksPerBeat == 1 { settings.clicksPerBeat = chosen }
            chosenClicksPerBeat = nil
        }
    }
}
