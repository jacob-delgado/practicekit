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

    /// "A minor pentatonic, box 1", "G major, position 1".
    public var title: String { "\(scale.name), \(placeName)" }

    /// "A minor pentatonic (box 1)": the title within a sentence, where
    /// its comma would run into the words after it.
    public var titleInASentence: String { "\(scale.name) (\(placeName))" }

    /// What players call where it sits: "box 1" for a minor pentatonic's
    /// or the blues' numbered shape; "position 1" for any other, a major
    /// pentatonic's numbered from its own home as method books number
    /// them, though players also call it by the minor box whose shape it
    /// is, which ``placeOnTheNeck`` says; "open position".
    public var placeName: String {
        guard case .number(let number) = position,
            scale.type == .minorPentatonic || scale.type == .blues
        else { return position.name }
        return "box \(number)"
    }

    /// The frets it spans, open strings included: "frets 5 to 8".
    public var fretsSaid: String {
        let frets = Fretboard.frets(of: scale, in: position)
        return "frets \(frets.lowerBound) to \(frets.upperBound)"
    }

    /// Its shape and frets, in a sentence: "box 1, frets 5 to 8", "open
    /// position, frets 0 to 3".
    public var placeSaid: String { "\(placeName), \(fretsSaid)" }

    /// Where on the neck it sits, for the step's header: "Box 1, frets 5
    /// to 8"; "Open position" with its open strings. Positions are
    /// numbered from the scale's root, not up the neck, so the frets say
    /// where.
    public var placeOnTheNeck: String {
        guard position != .open else { return "Open position" }
        let place = placeSaid.prefix(1).uppercased() + placeSaid.dropFirst()
        guard scale.type == .majorPentatonic, let box = position.minorPentatonicBoxShape else {
            return place
        }
        return place + " (the minor pentatonic's box \(box) shape)"
    }

    /// The step `id` names, as ``id`` writes it; nil for an id that names
    /// none.
    public init?(id: String) {
        let parts = id.split(separator: "-", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3, let key = Int(parts[0]), let type = ScaleType(rawValue: parts[1])
        else { return nil }
        let position: ScalePosition
        if parts[2] == "open" {
            position = .open
        } else if let number = Int(parts[2]), ScalePosition.numbered.contains(.number(number)) {
            position = .number(number)
        } else {
            return nil
        }
        self.init(Scale(key: PitchClass(key), type: type), position)
    }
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
    /// A mode's shape: the three runs above as one part, since the shape is
    /// one already passed with a note changed.
    case shape
    /// A mode's sound: a minute over its backing chords and a drone,
    /// leaning on the note that makes it and ending on home.
    case sound
    /// Telling a mode from its home's major or minor by ear, graded by the
    /// app: 9 of 10 right.
    case ear

    /// What to play.
    public var title: String {
        switch self {
        case .oneNotePerClick: "Up and down, one note per click at 80 BPM"
        case .twoNotesPerClick: "Up and down, two notes per click at 60 BPM"
        case .eyesClosed: "With your eyes closed, relaxed and even, at any tempo"
        case .shape:
            "Shape: home to home and back at 60 BPM or faster, one note per click or two. Last run eyes closed, relaxed and even."
        case .sound: "Sound: one minute over the backing chords and the drone"
        case .ear:
            "Ear: tell it from its home's major or minor, \(EarCheck.needed) of \(EarCheck.roundCount) right"
        }
    }

    /// The metronome tempo it is played at, if it has one of its own.
    public var tempoBPM: Int? {
        switch self {
        case .oneNotePerClick, .shape: 80
        case .twoNotesPerClick: 60
        case .eyesClosed, .sound, .ear: nil
        }
    }
}

extension ScaleStep {
    /// The parts to pass, in order. A mode is a shape already known with a
    /// note changed, so its gate is that shape in one part, then what is
    /// new: its sound and telling it apart by ear.
    public var gate: [GatePart] {
        scale.type.mode == nil
            ? [.oneNotePerClick, .twoNotesPerClick, .eyesClosed] : [.shape, .sound, .ear]
    }

    /// How to practice the shape to the click during `part`: where to
    /// start and when to go faster. The rule that passes each part is the
    /// gate's, said once there. A mode's shape is the one part played to
    /// the click, so its advice is the same throughout; nil is no part
    /// being played, as in a review.
    public func clickAdvice(during part: GatePart?) -> String {
        let one = GatePart.oneNotePerClick.tempoBPM ?? 80
        let two = GatePart.twoNotesPerClick.tempoBPM ?? 60
        // Two per click at a lower tempo is more notes a minute, which reads
        // as slower unless it is said.
        let faster = "\(two * 2) notes a minute"
        let countYourself = "count 5 clean in a row yourself, then go 5 BPM faster"
        if scale.type.mode != nil {
            let counted = GatePart.shape.passTempoBPM ?? two
            return
                "Aim for one note per click at \(one) BPM, then two per click at \(two) (\(faster), so faster). Start at \(counted) if you need to: right comes before fast."
        }
        switch part {
        case .oneNotePerClick:
            return
                "Start slower if you need to: under \(one) BPM, \(countYourself). Right comes before fast."
        case .twoNotesPerClick:
            return
                "Two notes per click at \(two) BPM is \(faster), faster than one per click at \(one): keep each pair even. Under \(two), \(countYourself)."
        case .eyesClosed:
            return
                "Close your eyes and let your fingers find the shape, at whatever tempo keeps every note even."
        case .shape, .sound, .ear, nil:
            return
                "One note per click at \(one) BPM, then two per click at \(two) (\(faster), so faster), then a run with your eyes closed."
        }
    }

    /// What to do for `part`, naming a mode's notes: the one to land on, and
    /// the two scales to tell apart.
    public func describe(_ part: GatePart) -> String {
        guard let mode = scale.type.mode, mode.yardstick.scaleType != nil else {
            return part.title
        }
        let modal = ModalScale(home: scale.key, mode: mode)
        let home = modal.notes.first ?? ""
        switch part {
        case .sound:
            let notes = modal.changes.map { Spelling.played($0.note) }.joined(separator: " and ")
            let homeChord =
                ModeGuide.backing(of: ModalScale(home: scale.key, mode: mode)).first?.symbol ?? home
            return
                "Sound: one minute over the backing chords and the drone: lean on \(notes) over the \(homeChord) chord; end each phrase on \(home)."
        case .ear:
            // Home as the mode spells it, not as the chooser writes the
            // major or minor (E♭ for D♯), so the two plainly share it.
            return
                "Ear: tell \(earYardstick ?? "") from \(scale.name) over a drone, \(EarCheck.needed) of \(EarCheck.roundCount) right. The app checks it."
        default:
            return part.title
        }
    }
}

/// The app's own beginner order through the scales: one at a time until it
/// passes its gate. A passed scale is played from memory on its check
/// days, then joins the weekly turn: on the review day, the scale step
/// brings back the one played longest ago for a minute's review instead.
/// The scale is not tied to the song's key.
public enum ScalePath {
    /// What a step on the path's next scale is called before the scale is
    /// known.
    public static let title = "Your scale path"

    /// The button that chooses the path's next scale, `next`, naming it:
    /// "Next on Your Path (G major, open position)".
    public static func nextTitle(_ next: ScaleStep?) -> String {
        next.map { "Next on Your Path (\($0.title))" } ?? "Next on Your Path"
    }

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
    /// (the review day), else one that slipped, to learn again, else the
    /// next to learn; nil once every scale is passed and none is due. The
    /// scale step and Today both ask this, so the plan names the scale the
    /// session shows. A check due (``check(_:on:rules:path:calendar:)``)
    /// comes first, in the same step.
    public static func forDay(
        _ histories: [ScaleHistory], on date: Date, rules: PracticeRules = PracticeRules(),
        path: [ScaleStep] = beginner, calendar: Calendar = .current
    ) -> Day? {
        if let review = review(histories, on: date, rules: rules, path: path, calendar: calendar) {
            return .review(review)
        }
        return nextToLearn(histories, path: path).map(Day.learn)
    }

    /// The scale to learn next: one that slipped, to learn again, else the
    /// first on `path` not passed; nil once every one is passed.
    public static func nextToLearn(
        _ histories: [ScaleHistory], path: [ScaleStep] = beginner
    ) -> ScaleStep? {
        if let slipped = relearn(histories, path: path) { return slipped }
        return current(
            passed: Set(histories.filter { $0.passedAt != nil }.map(\.scaleID)), path: path)
    }

    /// The passed scale to review on `date`, on the review day only (see
    /// ``nextReviewDay(from:calendar:)``): the one in the weekly turn
    /// seen longest ago.
    public static func review(
        _ histories: [ScaleHistory], on date: Date, rules: PracticeRules = PracticeRules(),
        path: [ScaleStep] = beginner, calendar: Calendar = .current
    ) -> ScaleStep? {
        guard WarmUp.exercise(on: date, calendar: calendar) == .loosening else { return nil }
        return seenLongestAgo(histories, on: date, rules: rules, path: path, calendar: calendar)
    }

    /// The first review day on or after `date`'s day: the warm-up's
    /// loosening day, which comes every seventh day and so falls on the
    /// same day of the week each week.
    public static func nextReviewDay(from date: Date, calendar: Calendar = .current) -> Date {
        let today = calendar.startOfDay(for: date)
        let week = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
        return week.first { WarmUp.exercise(on: $0, calendar: calendar) == .loosening } ?? today
    }

    /// The scale in the weekly turn on `date` seen longest ago, on the
    /// path or chosen off it: the one the next review brings back, the
    /// path's first on a tie.
    public static func seenLongestAgo(
        _ histories: [ScaleHistory], on date: Date, rules: PracticeRules = PracticeRules(),
        path: [ScaleStep] = beginner, calendar: Calendar = .current
    ) -> ScaleStep? {
        let turn = histories.ofScalesOffered.compactMap { history in
            history.isInWeeklyTurn(on: date, rules: rules, calendar: calendar)
                ? history.lastSeen.map { (history.scaleID, $0) } : nil
        }
        return
            turn.min { ($0.1, rank($0.0, on: path), $0.0) < ($1.1, rank($1.0, on: path), $1.0) }
            .flatMap { ScaleStep(id: $0.0) }
    }
}

/// One part of a scale's gate passed, as the journal keeps it.
public struct GatePass: Equatable, Sendable {
    /// The scale, as ``ScaleStep/id``.
    public let scaleID: String
    /// The part, as ``GatePart``'s raw value.
    public let part: String
    /// When it passed: first, or again after a slip; or, as a slip, when
    /// it was put back to pass again.
    public let at: Date

    /// `part` of `scaleID`, passed `at`.
    public init(scaleID: String, part: String, at: Date) {
        self.scaleID = scaleID
        self.part = part
        self.at = at
    }
}

/// How far a scale's gate had got: the block's scale figure, "2 of 3".
public struct GateProgress: Equatable, Sendable {
    /// The scale.
    public let step: ScaleStep
    /// Its gate's parts passed.
    public let partsPassed: Int
    /// Its gate's parts in all.
    public var parts: Int { step.gate.count }

    /// `step` with `partsPassed` of its gate passed.
    public init(step: ScaleStep, partsPassed: Int) {
        self.step = step
        self.partsPassed = partsPassed
    }
}

extension ScalePath {
    /// The scale worked on in `week`, with its gate's parts passed by the
    /// week's end: the scale of the week's last pass, or with none that
    /// week, the first on `path` not passed by then. Nil once every scale
    /// is passed. A part put back to pass again by a slip, in `slips`,
    /// isn't passed from then until it passes again.
    public static func gateProgress(
        in week: DateInterval, passes: [GatePass], slips: [GatePass] = [],
        path: [ScaleStep] = beginner
    ) -> GateProgress? {
        let byEnd = passes.filter { $0.at < week.end }
        let slipsByEnd = slips.filter { $0.at < week.end }
        func passedParts(of step: ScaleStep) -> Set<String> {
            func last(_ events: [GatePass], of part: String) -> Date? {
                events.filter { $0.scaleID == step.id && $0.part == part }.map(\.at).max()
            }
            return Set(
                Set(byEnd.filter { $0.scaleID == step.id }.map(\.part)).filter { part in
                    guard let slipped = last(slipsByEnd, of: part) else { return true }
                    return (last(byEnd, of: part) ?? .distantPast) > slipped
                })
        }
        let worked: ScaleStep? =
            if let last = byEnd.filter({ $0.at >= week.start }).max(by: { $0.at < $1.at }) {
                ScaleStep(id: last.scaleID)
            } else {
                current(
                    passed: Set(
                        path.filter {
                            Set($0.gate.map(\.rawValue)).isSubset(of: passedParts(of: $0))
                        }.map(\.id)),
                    path: path)
            }
        guard let worked else { return nil }
        let passed = passedParts(of: worked)
        return GateProgress(
            step: worked, partsPassed: worked.gate.filter { passed.contains($0.rawValue) }.count)
    }
}

extension ScalePath {
    /// The step that practices `scale`: the path's own, in the path's
    /// shape, so a run of it counts toward the path's gate; else its
    /// lowest shape the person knows, of the scales they `passed` (by
    /// id): one whose home major or minor (a mode's), or the scale itself,
    /// plays a passed shape string for string, on any home, as the how-to
    /// names it. Else its lowest shape, the easiest to start on: the open
    /// position, one finger a fret, as a song's scale is often played
    /// there, or where a numbered shape plays the same notes, that shape.
    public static func step(
        practicing scale: Scale, passed: Set<String>, path: [ScaleStep] = beginner
    ) -> ScaleStep {
        if let own = path.first(where: { $0.scale == scale }) { return own }
        let shapes = Fretboard.shapes(of: scale).map { ScaleStep(scale, $0) }
        let known = passed.compactMap(ScaleStep.init(id:))
        return shapes.first { step in
            let anchor = step.yardstick ?? step
            return known.contains {
                Fretboard.shift(
                    from: $0.scale, in: $0.position, to: anchor.scale, in: anchor.position) != nil
            }
        } ?? shapes.first ?? ScaleStep(scale, .number(1))
    }

    /// How Today writes `modal` where the chooser writes its home the
    /// other way: "Today writes it A♭ Mixolydian: the same notes as G♯
    /// Mixolydian."; nil where both write it alike, or for Locrian, which
    /// isn't drilled.
    public static func writtenInToday(_ modal: ModalScale) -> String? {
        guard let type = modal.mode.scaleType else { return nil }
        let today = Scale(key: modal.home, type: type).name
        guard today != modal.name else { return nil }
        return "Today writes it \(today): the same notes as \(modal.name)."
    }

    /// Where a drilled mode comes on `path`: "Your scale path reaches it
    /// after G major." for the path's own, else the home the path teaches
    /// it on; nil for a mode the path doesn't drill.
    public static func place(of modal: ModalScale, path: [ScaleStep] = beginner) -> String? {
        guard modal.mode.isDrilled, let type = modal.mode.scaleType,
            let drilled = path.first(where: { $0.scale.type == type })
        else { return nil }
        let home = drilled.scale.notes[0]
        let shape = "\(home) \(modal.mode.isMajor ? "major" : "natural minor")"
        return drilled.scale.key == modal.home
            ? "Your scale path reaches it after \(shape)."
            : "Your scale path teaches \(modal.mode.name) on \(home), after \(shape)."
    }
}
