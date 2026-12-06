import Foundation
import Theory

/// One scale on the path: a scale in one position.
public struct ScaleStep: Hashable, Sendable {
    /// The scale.
    public let scale: Scale
    /// Where on the neck it is played.
    public let position: ScalePosition

    /// `scale` in `position`.
    public init(_ scale: Scale, _ position: ScalePosition) {
        self.scale = scale
        self.position = position
    }

    /// The name the journal keeps its progress under: "9-minorPentatonic-1".
    public var id: String {
        let place =
            switch position {
            case .open: "open"
            case .number(let number): "\(number)"
            }
        return "\(scale.key.value)-\(scale.type.rawValue)-\(place)"
    }

    /// "A minor pentatonic, position 1".
    public var title: String { "\(scale.name), \(position.name)" }
}

/// The three parts of a scale's gate (docs/design.md, *Guided step views*):
/// all three passed, the scale moves to review.
public enum GatePart: String, CaseIterable, Sendable {
    /// Up and down, one note per click at 80 BPM.
    case oneNotePerClick
    /// Up and down, two notes per click at 60 BPM.
    case twoNotesPerClick
    /// The last run with eyes closed, relaxed and even.
    case eyesClosed

    /// What to play.
    public var title: String {
        switch self {
        case .oneNotePerClick: "Up and down, one note per click at 80 BPM"
        case .twoNotesPerClick: "Up and down, two notes per click at 60 BPM"
        case .eyesClosed: "Once more with your eyes closed, relaxed and even"
        }
    }

    /// The metronome tempo it is played at, if it has one of its own.
    public var tempoBPM: Int? {
        switch self {
        case .oneNotePerClick: 80
        case .twoNotesPerClick: 60
        case .eyesClosed: nil
        }
    }

    /// Every part's name, as the journal stores them.
    public static var names: Set<String> { Set(allCases.map(\.rawValue)) }
}

/// The app's own beginner order through the scales: one at a time until it
/// passes its gate. A passed scale comes back as a one-minute review on day
/// 7 of the week. The scale is not tied to the song's key.
public enum ScalePath {
    /// The order, easiest first: the minor pentatonic box most players learn
    /// first, then open shapes, the blues, the major scale, and the rest of
    /// the pentatonic boxes. Then the four modes, most played first, each
    /// in a shape already known: its home's major or minor with one note
    /// changed (G Mixolydian is the open G major shape with F for F♯).
    public static let beginner: [ScaleStep] = [
        ScaleStep(Scale(key: PitchClass(9), type: .minorPentatonic), .number(1)),
        ScaleStep(Scale(key: PitchClass(4), type: .minorPentatonic), .open),
        ScaleStep(Scale(key: PitchClass(9), type: .minorPentatonic), .number(2)),
        ScaleStep(Scale(key: PitchClass(9), type: .blues), .number(1)),
        ScaleStep(Scale(key: PitchClass(7), type: .major), .open),
        ScaleStep(Scale(key: PitchClass(7), type: .majorPentatonic), .number(1)),
        ScaleStep(Scale(key: PitchClass(9), type: .naturalMinor), .number(1)),
        ScaleStep(Scale(key: PitchClass(0), type: .major), .number(1)),
        ScaleStep(Scale(key: PitchClass(9), type: .minorPentatonic), .number(3)),
        ScaleStep(Scale(key: PitchClass(4), type: .blues), .open),
        ScaleStep(Scale(key: PitchClass(9), type: .minorPentatonic), .number(4)),
        ScaleStep(Scale(key: PitchClass(9), type: .minorPentatonic), .number(5)),
        ScaleStep(Scale(key: PitchClass(7), type: .mixolydian), .open),
        ScaleStep(Scale(key: PitchClass(9), type: .dorian), .number(1)),
        ScaleStep(Scale(key: PitchClass(0), type: .lydian), .number(1)),
        ScaleStep(Scale(key: PitchClass(9), type: .phrygian), .number(1)),
    ]

    /// The first scale on `path` not yet passed; nil once every one is.
    public static func current(passed: Set<String>, path: [ScaleStep] = beginner) -> ScaleStep? {
        path.first { !passed.contains($0.id) }
    }

    /// What the path asks of the scale drill on a day.
    public enum Day: Equatable, Sendable {
        /// A passed scale, due for a minute's review.
        case review(ScaleStep)
        /// The next scale to learn, with its gate.
        case learn(ScaleStep)

        /// The scale, whichever it is.
        public var step: ScaleStep {
            switch self {
            case .review(let step), .learn(let step): step
            }
        }
    }

    /// The scale the path asks for on `date`: a passed one due for review
    /// (day 7), else the next to learn; nil once every scale is passed and
    /// none is due. `lastSeen` maps each passed scale to when it was last
    /// reviewed, or passed. The scale step and Today both ask this, so the
    /// plan names the scale the session shows.
    public static func forDay(
        lastSeen: [String: Date], on date: Date, path: [ScaleStep] = beginner,
        calendar: Calendar = .current
    ) -> Day? {
        if let review = review(lastSeen: lastSeen, on: date, path: path, calendar: calendar) {
            return .review(review)
        }
        return current(passed: Set(lastSeen.keys), path: path).map(Day.learn)
    }

    /// The passed scale to review on `date`, on day 7 of the week only: the
    /// one reviewed longest ago (or never). `lastSeen` maps each passed
    /// scale to when it was last reviewed, or passed if never reviewed.
    public static func review(
        lastSeen: [String: Date], on date: Date, path: [ScaleStep] = beginner,
        calendar: Calendar = .current
    ) -> ScaleStep? {
        guard WarmUp.exercise(on: date, calendar: calendar) == .loosening else { return nil }
        return path.filter { lastSeen[$0.id] != nil }
            .min { (lastSeen[$0.id] ?? .distantPast) < (lastSeen[$1.id] ?? .distantPast) }
    }
}
