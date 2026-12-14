import Theory

/// What keeps the song from being set up for a run that tests it, as the
/// coach says it before the run: set up otherwise, the run counts toward
/// nothing, and a novice can't tell which control moved.
public struct OffForTheTest: Equatable, Sendable {
    /// A setting off for the run.
    public enum Setting: Equatable, Sendable {
        /// Played at `bpm` of `fullSpeedBPM`, not full speed; either nil
        /// while unknown.
        case speed(bpm: Int?, fullSpeedBPM: Int?)
        /// Key moved off the band's key by `shift`, the song recorded in
        /// `recorded` when known.
        case key(KeyShift, recorded: ModalScale?)
        /// Only `band` of the sound heard, as Focus names it ("Lows").
        case focus(band: String)
        /// The song's guitar part heard.
        case guitarOn
        /// Part of the band left out with the guitar, as with only the
        /// drums soloed.
        case bandLeftOut

        /// "Key is up 1 fret (B♭ minor)", "the song's guitar is on".
        var said: String {
            switch self {
            case .speed(let bpm?, let fullSpeed?): "the song plays at \(bpm) of \(fullSpeed) BPM"
            case .speed: "the song isn't at full speed"
            case .key(let shift, let recorded):
                "Key is \(KeysBeforeTheTest.moved(shift, recorded))"
            case .focus(let band): "only the \(band) are heard"
            case .guitarOn: "the song's guitar is on"
            case .bandLeftOut: "part of the band is left out"
            }
        }
    }

    /// What is off, in the order said.
    public let settings: [Setting]

    /// The song set up otherwise by `settings`.
    public init(_ settings: [Setting]) {
        self.settings = settings
    }

    /// What is off and what the run then won't count toward, of the
    /// `daysNeeded` days that pass the song: "Key is up 1 fret (B♭
    /// minor), so this run won't count toward the 2 days."; nil with
    /// nothing off.
    public func said(daysNeeded: Int) -> String? {
        let parts = settings.map(\.said)
        guard let last = parts.last else { return nil }
        let all =
            parts.count == 1 ? last : parts.dropLast().joined(separator: ", ") + " and " + last
        return all.prefix(1).uppercased() + all.dropFirst()
            + ", so this run won't count toward the \(daysNeeded) days."
    }
}
