import Practice
import SwiftUI
import Theory

/// How to play the scale step's shape, in words: a mode as its home's
/// major or minor with a note changed, then where the hand starts, where
/// it moves and where it stretches.
struct HowToPlay: View {
    let step: ScaleStep
    /// The part of the gate being played, which the click line follows.
    var part: GatePart?
    /// The scales passed, each id with its day, so a shape already known
    /// is named as the person's own.
    var passed: [String: Date] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("How to play it").font(.headline)
            HowToPlayLines(step: step, part: part, passed: passed)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("How to play it")
    }
}

/// How to play it, folded away under its title: in a review, where the
/// scale is passed already and the minute is the work, so the first time's
/// instructions don't read as the review's.
struct FoldedHowToPlay: View {
    let step: ScaleStep

    var body: some View {
        DisclosureGroup {
            HowToPlayLines(step: step).padding(.top, 6)
        } label: {
            Text("How to play it").font(.headline)
        }
    }
}

/// The how-to's lines, under its title.
private struct HowToPlayLines: View {
    let step: ScaleStep
    var part: GatePart?
    var passed: [String: Date] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(lines, id: \.self) { Text($0).fixedSize(horizontal: false, vertical: true) }
        }
    }

    private var lines: [String] {
        [shapeLine, linkLine].compactMap(\.self) + [Self.frettingLine, handLine] + reachLines
            + [movesLine, stretchLine].compactMap(\.self)
            + [Self.pickingLine, step.clickAdvice(during: part), Self.evennessLine]
            + [colorLine].compactMap(\.self)
            + [
                Self.routine
            ]
    }

    /// A mode is its home's major or minor in the same shape, a note
    /// changed: the person's own, with the day it passed, once passed.
    private var shapeLine: String? {
        guard let mode = step.scale.type.mode, let yardstick = step.yardstick else { return nil }
        let changes = ModalScale(home: step.scale.key, mode: mode).changes
            .map { "\($0.note) in place of each \($0.instead)" }
            .joined(separator: " and ")
        guard let day = passed[yardstick.id] else {
            return "Play \(yardstick.scale.name)'s \(yardstick.placeName) with \(changes)."
        }
        return
            "Same shape as your \(yardstick.titleInASentence), passed \(ScalePathCard.day(day)), "
            + "with \(changes)."
    }

    /// "Same shape as your A minor pentatonic (box 2), passed Nov 20, 5
    /// frets lower.": a shape already passed, wherever it sits.
    private var linkLine: String? {
        guard let link = step.sameShape(amongPassed: passed) else { return nil }
        let your =
            "Same shape as your \(link.passed.titleInASentence), passed \(ScalePathCard.day(link.passedOn))"
        let frets = abs(link.frets) == 1 ? "1 fret" : "\(abs(link.frets)) frets"
        return switch link.frets {
        case 0:
            "\(your): the same notes on the same frets, with \(step.scale.notes.first ?? "") as home."
        case _ where step.position == .open: "\(your), with the nut doing your first finger's job."
        case ..<0: "\(your), \(frets) lower."
        default: "\(your), \(frets) higher."
        }
    }

    private var hand: HandGuide { Fretboard.hand(for: step.scale, in: step.position) }

    private var handLine: String {
        if step.position == .open {
            let boxOne =
                linkLine == nil && Fretboard.isPositionOneAtTheNut(step.scale)
                ? " It is the \(ScaleStep(step.scale, .number(1)).placeName) shape, with the nut doing "
                    + "your first finger's job." : ""
            return "\(Self.fretsLine(hand.fingers)). Play the open strings too (the circles at "
                + "the left), stopping each note as the next begins.\(boxOne)"
        }
        return
            "Start with your first finger at fret \(hand.start) on the \(Self.name(hand.startString)) string."
    }

    /// "Your first finger reaches back to fret 4 for B on the G string.":
    /// one note a fret behind, the hand staying where it is.
    private var reachLines: [String] {
        hand.reaches.map { reach in
            let pitch = Fretboard.pitch(string: reach.string, fret: reach.fret)
            let note = zip(step.scale.pitchClasses, step.scale.notes).first { $0.0 == pitch }?.1
            return "Your first finger reaches back to fret \(reach.fret) for \(note ?? "the note") "
                + "on the \(Self.name(reach.string)) string."
        }
    }

    private var movesLine: String? {
        guard !hand.moves.isEmpty else { return nil }
        let moves = hand.moves.map { move in
            let frets = abs(move.frets) == 1 ? "1 fret" : "\(abs(move.frets)) frets"
            return
                "\(move.frets > 0 ? "up" : "back") \(frets) for the \(Self.name(move.string)) string"
        }
        return "Move your hand " + moves.joined(separator: ", then ") + "."
    }

    private var stretchLine: String? {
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
        let names = ["first", "second", "third", "little"]
        let clauses = fingers.map { finger in
            let your = finger == fingers.first ? "Your" : "your"
            return "\(your) \(names[min(max(finger, 1), 4) - 1]) finger plays fret \(finger)"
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

    private static func name(_ string: Int) -> String {
        ["high E", "B", "G", "D", "A", "low E"][min(max(string, 1), 6) - 1]
    }
}

/// How to play `scale` in `position`, at the scale step's width.
@MainActor
private func howToPlayPreview(
    _ scale: Scale, _ position: ScalePosition, part: GatePart? = nil
) -> some View {
    let step = ScaleStep(scale, position)
    return HowToPlay(step: step, part: part ?? step.gate.first)
        .frame(width: 600, alignment: .leading)
        .padding()
}

#Preview("G Mixolydian, open position") {
    howToPlayPreview(Scale(key: PitchClass(7), type: .mixolydian), .open)
}

#Preview("G Mixolydian, position 1") {
    howToPlayPreview(Scale(key: PitchClass(7), type: .mixolydian), .number(1))
}

#Preview("G major pentatonic, position 1: box 2 passed") {
    HowToPlay(
        step: ScaleStep(Scale(key: PitchClass(7), type: .majorPentatonic), .number(1)),
        passed: ["9-minorPentatonic-1": .now, "9-minorPentatonic-2": .now]
    )
    .frame(width: 600, alignment: .leading)
    .padding()
}

#Preview("A Dorian, position 1: A natural minor passed") {
    HowToPlay(
        step: ScaleStep(Scale(key: PitchClass(9), type: .dorian), .number(1)),
        passed: ["9-naturalMinor-1": .now.addingTimeInterval(-86_400 * 20)]
    )
    .frame(width: 600, alignment: .leading)
    .padding()
}

#Preview("A natural minor, position 1: a reach back") {
    howToPlayPreview(Scale(key: PitchClass(9), type: .naturalMinor), .number(1))
}

#Preview("A minor pentatonic, box 1: not a mode") {
    howToPlayPreview(Scale(key: PitchClass(9), type: .minorPentatonic), .number(1))
}

#Preview("A minor pentatonic, two notes a click") {
    howToPlayPreview(
        Scale(key: PitchClass(9), type: .minorPentatonic), .number(1), part: .twoNotesPerClick)
}

#Preview("E♭ Lydian, position 1, chosen in Theory and Cards") {
    howToPlayPreview(Scale(key: PitchClass(3), type: .lydian), .number(1))
}

#Preview("Folded away, in a review") {
    FoldedHowToPlay(step: ScaleStep(Scale(key: PitchClass(9), type: .minorPentatonic), .number(1)))
        .frame(width: 600, alignment: .leading)
        .padding()
}
