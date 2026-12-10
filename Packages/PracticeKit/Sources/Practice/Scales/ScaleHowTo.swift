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
        return [shapeLine, link].compactMap(\.self)
            + [Self.frettingLine, handLine(hand, link: link)] + reachLines(hand)
            + [movesLine(hand), stretchLine(hand)].compactMap(\.self)
            + [Self.pickingLine, step.clickAdvice(during: part), Self.evennessLine]
            + [colorLine].compactMap(\.self)
            + [Self.routine]
    }

    private func day(_ date: Date) -> String {
        date.dayName(today: today, calendar: calendar)
    }

    /// A mode is its home's major or minor in the same shape, a note
    /// changed: the person's own, with the day it passed, once passed.
    private var shapeLine: String? {
        guard let mode = step.scale.type.mode, let yardstick = step.yardstick else { return nil }
        let changes = ModalScale(home: step.scale.key, mode: mode).changes
            .map { "\($0.note) in place of each \($0.instead)" }
            .joined(separator: " and ")
        guard let passedOn = passed[yardstick.id] else {
            return "Play \(yardstick.scale.name)'s \(yardstick.placeName) with \(changes)."
        }
        return "Same shape as your \(yardstick.titleInASentence), passed \(day(passedOn)), "
            + "with \(changes)."
    }

    /// "Same shape as your A minor pentatonic (box 2), passed Nov 20, 5
    /// frets lower.": a shape already passed, wherever it sits.
    private var linkLine: String? {
        guard let link = step.sameShape(amongPassed: passed) else { return nil }
        let your =
            "Same shape as your \(link.passed.titleInASentence), passed \(day(link.passedOn))"
        let frets = abs(link.frets) == 1 ? "1 fret" : "\(abs(link.frets)) frets"
        return switch link.frets {
        case 0:
            "\(your): the same notes on the same frets, with \(step.scale.notes.first ?? "") as home."
        case _ where step.position == .open: "\(your), with the nut doing your first finger's job."
        case ..<0: "\(your), \(frets) lower."
        default: "\(your), \(frets) higher."
        }
    }

    private func handLine(_ hand: HandGuide, link: String?) -> String {
        if step.position == .open {
            let boxOne =
                link == nil && Fretboard.isPositionOneAtTheNut(step.scale)
                ? " It is the \(ScaleStep(step.scale, .number(1)).placeName) shape, with the nut doing "
                    + "your first finger's job." : ""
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

    /// "Your first finger reaches back to fret 4 for B on the G string.":
    /// one note a fret behind, the hand staying where it is.
    private func reachLines(_ hand: HandGuide) -> [String] {
        hand.reaches.map { reach in
            "Your first finger reaches back to fret \(reach.fret) for "
                + "\(noteName(string: reach.string, fret: reach.fret)) on the "
                + "\(Self.name(reach.string)) string."
        }
    }

    private func movesLine(_ hand: HandGuide) -> String? {
        guard !hand.moves.isEmpty else { return nil }
        let moves = hand.moves.map { move in
            let frets = abs(move.frets) == 1 ? "1 fret" : "\(abs(move.frets)) frets"
            return
                "\(move.frets > 0 ? "up" : "back") \(frets) for the \(Self.name(move.string)) string"
        }
        return "Move your hand " + moves.joined(separator: ", then ") + "."
    }

    private func stretchLine(_ hand: HandGuide) -> String? {
        guard !hand.stretches.isEmpty else { return nil }
        let names = hand.stretches.map(Self.name)
        let list =
            names.count == 1
            ? names[0] : names.dropLast().joined(separator: ", ") + " and " + (names.last ?? "")
        let strings = names.count == 1 ? "string" : "strings"
        return "Stretch two whole steps on the \(list) \(strings): fingers 1, 2 and 4."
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
        let notes = modal.changes.map(\.note)
        guard !notes.isEmpty else { return nil }
        let them = notes.count == 1 ? "it is the note that makes" : "they are the notes that make"
        return
            "Over the drone, listen for \(notes.joined(separator: " and ")): \(them) \(step.scale.name) sound like itself."
    }

    private static let routine =
        "Play it once or twice, rest 10 to 20 seconds, repeat. Last time through, eyes closed."

    private static func fingerName(_ finger: Int) -> String {
        ["first", "second", "third", "little"][min(max(finger, 1), 4) - 1]
    }

    private static func name(_ string: Int) -> String {
        ["high E", "B", "G", "D", "A", "low E"][min(max(string, 1), 6) - 1]
    }
}
