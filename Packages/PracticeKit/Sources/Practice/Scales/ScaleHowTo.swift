import Foundation
import Theory

/// How to play a scale step's shape, in words, for the step's how-to: a
/// mode as its home's major or minor with a note changed, a shape already
/// passed, where the hand starts, where it moves and where it stretches,
/// then how to pick and practice it.
public struct ScaleHowTo: Sendable {
    /// The step to play.
    public let step: ScaleStep
    /// The part of the gate being played, which the click line follows.
    public let part: GatePart?
    /// The scales passed, each id with its day, so a shape already known
    /// is named as the person's own.
    public let passed: [String: Date]
    /// The day it is, for saying when a scale passed.
    public let today: Date
    /// The calendar the days are said in.
    public let calendar: Calendar

    /// How to play `step` during `part`, with the scales `passed`.
    public init(
        step: ScaleStep, part: GatePart? = nil, passed: [String: Date] = [:],
        today: Date = .now, calendar: Calendar = .current
    ) {
        self.step = step
        self.part = part
        self.passed = passed
        self.today = today
        self.calendar = calendar
    }

    /// The lines, in the order they are read.
    public var lines: [String] {
        let hand = Fretboard.hand(for: step.scale, in: step.position)
        let link = linkLine
        return [shapeLine, boxLine, link].compactMap(\.self)
            + [Self.frettingLine, handLine(hand, link: link)] + handLines(hand)
            + [Self.pickingLine, step.clickAdvice(during: part), Self.evennessLine]
            + [colorLine].compactMap(\.self)
            + [Self.routine]
    }

    private func day(_ date: Date) -> String {
        date.dayName(today: today, calendar: calendar)
    }

    /// A mode as its home's major or minor in the same position, each
    /// changed note a fret over, and any that sits on another string named
    /// there: the person's own once passed, the same shape only when no
    /// note moves string.
    private var shapeLine: String? {
        guard let mode = step.scale.type.mode, let yardstick = step.yardstick else { return nil }
        let shape = Fretboard.modeShape(of: step.scale, against: yardstick.scale, in: step.position)
        let farther =
            shape.frets == 0
            ? "" : ", \(abs(shape.frets)) frets \(shape.frets > 0 ? "higher" : "lower")"
        let moves = shape.moved.map(movedClause).joined()
        guard let passedOn = passed[yardstick.id] else {
            let modal = ModalScale(home: step.scale.key, mode: mode)
            let changes = modal.changes.map { (note: $0.note, instead: $0.instead) }
            let named = yardstickName(modal, yardstick: yardstick)
            // The major or minor as a shape passed on another home, which
            // the step moved there: one move from it, the octave the mode
            // is played from its major in words, not a second count.
            if let link = yardstick.sameShape(amongPassed: passed) {
                let octave =
                    shape.frets == 0 ? "" : ", an octave \(shape.frets > 0 ? "higher" : "lower")"
                return "Play your \(link.passed.titleInASentence), passed \(day(link.passedOn)), "
                    + "\(Self.moved(link.frets + shape.frets)) (\(named)\(octave)), "
                    + "with \(said(changes))\(moves)."
            }
            return
                "Play \(named)\(farther)\(farther.isEmpty ? "" : ",") with \(said(changes))\(moves)."
        }
        let lead = shape.moved.isEmpty ? "Same shape as" : "Built on"
        return "\(lead) your \(yardstick.titleInASentence), passed \(day(passedOn))\(farther), "
            + "with \(said(changes(against: yardstick.scale)))\(moves)."
    }

    /// A major or minor position as the pentatonic box it is built on, the
    /// person's own once passed, and the two notes it adds, which the neck
    /// squares.
    private var boxLine: String? {
        guard let box = step.pentatonicBox else { return nil }
        let higher = box.frets == 0 ? "" : ", \(box.frets) frets higher"
        let added = "with \(box.added.joined(separator: " and ")) added: the squares."
        guard let passedOn = passed[box.step.id] else {
            let shape =
                box.step.scale.type == .majorPentatonic
                ? box.step.position.minorPentatonicBoxShape.map {
                    ", the minor pentatonic's box \($0) shape"
                } ?? "" : ""
            return
                "Built on \(box.step.scale.name)'s \(box.step.placeName)\(shape)\(higher), \(added)"
        }
        return
            "Built on your \(box.step.titleInASentence), passed \(day(passedOn))\(higher), \(added)"
    }

    /// "C major's position 1", or where the chooser writes the major or
    /// minor with its home's other name, "D♯ natural minor (the same as E♭
    /// natural minor) in position 1", so the changes read in one spelling.
    private func yardstickName(_ modal: ModalScale, yardstick: ScaleStep) -> String {
        let spelled =
            "\(modal.notes[0]) \(yardstick.scale.type == .major ? "major" : "natural minor")"
        guard yardstick.scale.notes.first != modal.notes[0] else {
            return "\(spelled)'s \(yardstick.placeName)"
        }
        return "\(spelled) (the same as \(yardstick.scale.name)) in \(yardstick.placeName)"
    }

    /// The notes `known`, as written, has where the mode has others.
    private func changes(against known: Scale) -> [(note: String, instead: String)] {
        zip(zip(step.scale.pitchClasses, step.scale.notes), zip(known.pitchClasses, known.notes))
            .filter { $0.0.0 != $0.1.0 }
            .map { (note: $0.0.1, instead: $0.1.1) }
    }

    /// "F♯ in place of each F", "E in place of each E♯ (played as F)".
    private func said(_ changes: [(note: String, instead: String)]) -> String {
        changes.map {
            "\(ModeGuide.played($0.note)) in place of each \(ModeGuide.played($0.instead))"
        }
        .joined(separator: " and ")
    }

    /// "; the higher F♯ is on the B string, fret 7, not the G string's fret
    /// 11".
    private func movedClause(_ moved: ModeShape.Moved) -> String {
        let which =
            switch (moved.occurrence, moved.count) {
            case (_, 1): "the"
            case (1, 2): "the lower"
            case (2, 2): "the higher"
            case (1, _): "the lowest"
            case (moved.count, _): "the highest"
            default: "the middle"
            }
        return "; \(which) \(noteName(string: moved.string, fret: moved.fret)) is on the "
            + "\(Self.name(moved.string)) string, fret \(moved.fret), not the "
            + "\(Self.name(moved.insteadString)) string's fret \(moved.insteadFret)"
    }

    /// "Same shape as your A minor pentatonic (box 2), passed Nov 20, 5
    /// frets lower, at frets 2 to 5; home is now G (orange), not A.": a
    /// shape already passed, wherever it sits, and where home moved in it.
    private var linkLine: String? {
        guard let link = step.sameShape(amongPassed: passed) else { return nil }
        let your =
            "Same shape as your \(link.passed.titleInASentence), passed \(day(link.passedOn))"
        let home = step.scale.notes.first ?? ""
        let knownHome = link.passed.scale.notes.first ?? ""
        let homeMoved = home == knownHome ? "" : "; home is now \(home) (orange), not \(knownHome)"
        let frets = abs(link.frets) == 1 ? "1 fret" : "\(abs(link.frets)) frets"
        let range = Fretboard.frets(of: step.scale, in: step.position)
        let at = "at frets \(range.lowerBound) to \(range.upperBound)"
        return switch link.frets {
        case 0: "\(your): the same notes on the same frets, with \(home) (orange) as home."
        case _ where step.position == .open: "\(your), moved down to \(Self.nut)\(homeMoved)."
        case ..<0: "\(your), \(frets) lower, \(at)\(homeMoved)."
        default: "\(your), \(frets) higher, \(at)\(homeMoved)."
        }
    }

    /// "2 frets higher", "1 fret lower", or "on the same frets".
    private static func moved(_ frets: Int) -> String {
        let count = abs(frets) == 1 ? "1 fret" : "\(abs(frets)) frets"
        return switch frets {
        case 0: "on the same frets"
        case ..<0: "\(count) lower"
        default: "\(count) higher"
        }
    }

    /// The nut, said for someone who may not know the word.
    private static let nut =
        "the nut (the strip at the end of the neck), which does your first finger's job"

    private func handLine(_ hand: HandGuide, link: String?) -> String {
        if step.position == .open {
            let boxOne =
                link == nil && Fretboard.isPositionOneAtTheNut(step.scale)
                ? " It is the \(ScaleStep(step.scale, .number(1)).placeName) shape, moved down to "
                    + "\(Self.nut)." : ""
            return "\(Self.fretsLine(hand.fingers)). Play the open strings too (the circles at "
                + "the left), stopping each note as the next begins.\(boxOne)"
        }
        return startLine(hand)
    }

    /// "Start on G, fret 3 on the low E string, with your second finger;
    /// your first finger rests over fret 2.": the first note itself, as
    /// the fret under the first finger may be one the scale doesn't play.
    private func startLine(_ hand: HandGuide) -> String {
        let first = Fretboard.notes(of: step.scale, in: step.position).inPosition
            .filter { $0.string == hand.startString }
            .min { $0.fret < $1.fret }
        guard let first, let finger = first.finger else {
            return "Start with your first finger at fret \(hand.start) on the "
                + "\(Self.name(hand.startString)) string."
        }
        let start =
            "Start on \(noteName(string: first.string, fret: first.fret)), fret \(first.fret) "
            + "on the \(Self.name(first.string)) string, with your \(Self.fingerName(finger)) finger"
        return finger == 1
            ? start + "." : start + "; your first finger rests over fret \(hand.start)."
    }

    private func noteName(string: Int, fret: Int) -> String {
        let pitch = Fretboard.pitch(string: string, fret: fret)
        return zip(step.scale.pitchClasses, step.scale.notes).first { $0.0 == pitch }?.1
            ?? "the note"
    }

    /// String by string, low to high, where the hand moves, steps back a
    /// fret for one string, or stretches, with the frets and fingers
    /// there: "Stretch across five frets on the A string: frets 5, 7 and 9
    /// with fingers 1, 2 and 4."
    private func handLines(_ hand: HandGuide) -> [String] {
        let notes = Fretboard.notes(of: step.scale, in: step.position).inPosition
            .filter { $0.fret > 0 }
        let strings = (1...6).reversed().filter { string in notes.contains { $0.string == string } }
        return strings.enumerated().compactMap { index, string in
            let reaches = hand.reaches.contains { $0.string == string }
            let move = hand.moves.first { $0.string == string }
            let stretches = hand.stretches.contains(string)
            guard reaches || move != nil || stretches else { return nil }
            let name = "the \(Self.name(string)) string"
            var actions: [String] = []
            if reaches {
                actions.append("move your hand back a fret for \(name)")
            } else if let move {
                let frets = abs(move.frets) == 1 ? "a fret" : "\(abs(move.frets)) frets"
                actions.append(
                    "move your hand \(move.frets > 0 ? "up" : "back") \(frets) for \(name)")
            }
            if stretches {
                actions.append("stretch across five frets" + (actions.isEmpty ? " on \(name)" : ""))
            }
            let here = notes.filter { $0.string == string }.sorted { $0.fret < $1.fret }
            let backUp =
                reaches && index + 1 < strings.count
                ? "; then back up for the \(Self.name(strings[index + 1])) string" : ""
            let said = actions.joined(separator: " and ")
            return said.prefix(1).uppercased() + said.dropFirst()
                + ": frets \(Self.list(here.map { "\($0.fret)" })) with fingers "
                + "\(Self.list(here.compactMap(\.finger).map(String.init)))\(backUp)."
        }
    }

    /// "5, 7 and 9".
    private static func list(_ items: [String]) -> String {
        guard let last = items.last, items.count > 1 else { return items.first ?? "" }
        return items.dropLast().joined(separator: ", ") + " and " + last
    }

    /// "Your second finger plays fret 2 and your third finger plays fret
    /// 3": one finger a fret, only those the position uses, each named in
    /// full so "third" can't be read as a fret.
    private static func fretsLine(_ fingers: [Int]) -> String {
        let clauses = fingers.map { finger in
            let your = finger == fingers.first ? "Your" : "your"
            return "\(your) \(fingerName(finger)) finger plays fret \(finger)"
        }
        guard let last = clauses.last, clauses.count > 1 else { return clauses.first ?? "" }
        return clauses.dropLast().joined(separator: ", ") + " and " + last
    }

    /// How the fretting hand sits and presses, first, as a tight grip is
    /// the habit to head off; one finger a fret only where no stretch
    /// needs a finger to skip one.
    private static let frettingLine =
        "Thumb behind the neck. One finger per fret where the shape allows, fingertips just behind the fret, pressing only hard enough to ring, fingers hovering close."

    /// How the picking hand plays each note.
    private static let pickingLine = "Alternate your pick: down, up, down, up."

    private static let evennessLine =
        "Keep every note even: the same length and loudness, in time with the click."

    /// For a mode, the note to listen for over the drone: what makes it.
    private var colorLine: String? {
        guard let mode = step.scale.type.mode else { return nil }
        let modal = ModalScale(home: step.scale.key, mode: mode)
        let notes = modal.changes.map { ModeGuide.played($0.note) }
        guard !notes.isEmpty else { return nil }
        let them = notes.count == 1 ? "it is the note that makes" : "they are the notes that make"
        return
            "Over the drone, listen for \(notes.joined(separator: " and ")): \(them) \(step.scale.name) sound like itself."
    }

    /// How to spread the runs; eyes closed is a part of its own, said
    /// there.
    private static let routine = "Play it once or twice, rest 10 to 20 seconds, repeat."

    private static func fingerName(_ finger: Int) -> String {
        ["first", "second", "third", "little"][min(max(finger, 1), 4) - 1]
    }

    private static func name(_ string: Int) -> String {
        ["high E", "B", "G", "D", "A", "low E"][min(max(string, 1), 6) - 1]
    }
}
