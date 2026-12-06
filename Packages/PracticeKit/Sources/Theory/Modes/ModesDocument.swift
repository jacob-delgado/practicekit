import Foundation

/// Every mode on every home, as the app computes it: `docs/modes.md` for a
/// musician to review, and `docs/modes.json` for design mockups to read, so
/// a mockup shows what the app will. Tests keep both equal to this.
public enum ModesDocument {
    private static let homes = (0..<12).map { PitchClass($0 * 7) }

    /// The review list, mode by mode and home by home.
    public static var markdown: String {
        var lines = [
            "# Modes, as the app teaches them",
            "",
            "Generated from `Packages/PracticeKit/Sources/Theory/Modes/`; a test fails when this file and",
            "the generator differ. Rewrite it with `PRACTICEKIT_WRITE_MODES=1 just test`.",
            "Homes run round the circle of fifths. A home that can be written two ways takes the",
            "spelling with fewer sharps and flats; a tie keeps the circle's name.",
        ]
        for mode in Mode.allCases {
            lines += ["", "## \(mode.name)\(mode.plainName.map { " (\($0))" } ?? "")", ""]
            lines += ["\(ModeGuide.summary(of: mode)) In a word: \(ModeGuide.feel(of: mode))."]
            if let heard = ModeGuide.heardIn(mode) { lines += ["", "Heard in \(heard)."] }
            lines += [
                "", mode.isDrilled ? "Drilled in the scale step." : "Not drilled as a mode.", "",
                "| Home | Notes | Degrees | Same notes as | Signature | What makes it | One step darker | Chords | Sevenths | Backing | From the pentatonic |",
                "|---|---|---|---|---|---|---|---|---|---|---|",
            ]
            lines += homes.map { row(ModalScale(home: $0, mode: mode)) }
            let words = homes.map { ModalScale(home: $0, mode: mode) }.compactMap { scale in
                switch (ModeGuide.bridge(of: scale), ModeGuide.respelling(of: scale)) {
                case (let bridge?, let respelling?): "\(bridge) \(respelling)"
                case (let bridge?, nil): bridge
                case (nil, let respelling?): "\(scale.name): \(respelling)"
                case (nil, nil): nil
                }
            }
            if !words.isEmpty { lines += ["", "In words:", ""] + words.map { "- \($0)" } }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private static func row(_ scale: ModalScale) -> String {
        let changes = scale.changes.map { "\($0.note) for \($0.instead) (\($0.degree))" }.joined(
            separator: ", ")
        let step = scale.darkerStep.map {
            "from \($0.brighter): \($0.from) to \($0.to)"
                + ($0.rewritesHome ? ", home rewritten" : "")
        }
        let base = scale.fromPentatonic.map { "\($0.name) + \($0.added.joined(separator: " "))" }
        let cells = [
            scale.name, scale.notes.joined(separator: " "), scale.degrees.joined(separator: " "),
            scale.parent.name, scale.parent.signature.joined(separator: " "),
            changes.isEmpty ? "the yardstick" : changes,
            step ?? "brightest",
            scale.chords().map { "\($0.numeral) \($0.name)" }.joined(separator: ", "),
            scale.chords(sevenths: true).map { "\($0.numeral) \($0.name)" }.joined(separator: ", "),
            ModeGuide.backing(home: scale.home, mode: scale.mode).map(\.symbol).joined(
                separator: " – "),
            base ?? "none",
        ]
        return "| " + cells.map { $0.isEmpty ? "none" : $0 }.joined(separator: " | ") + " |"
    }

    /// The design data: every mode, every home, and every position of the
    /// four drilled modes with fingers.
    public static func json() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(Document())
    }

    private struct Document: Encodable {
        let modes = Mode.allCases.map(ModeInfo.init)
        let states = ModesDocument.homes.flatMap { home in
            Mode.allCases.map { State(ModalScale(home: home, mode: $0)) }
        }
        let positions = ModesDocument.homes.flatMap { home in
            Mode.allCases.compactMap(\.scaleType).filter { $0.mode != nil }.flatMap { type in
                ([ScalePosition.open] + (1...7).map(ScalePosition.number)).map {
                    Position(scale: Scale(key: home, type: type), position: $0)
                }
            }
        }
    }

    private struct ModeInfo: Encodable {
        let id: String, name: String, plain: String?, brightness: Int, isMajor: Bool,
            isDrilled: Bool
        let summary: String, feel: String, heardIn: String?

        init(_ mode: Mode) {
            id = mode.rawValue
            name = mode.name
            plain = mode.plainName
            brightness = mode.brightness
            isMajor = mode.isMajor
            isDrilled = mode.isDrilled
            summary = ModeGuide.summary(of: mode)
            feel = ModeGuide.feel(of: mode)
            heardIn = ModeGuide.heardIn(mode)
        }
    }

    private struct State: Encodable {
        struct Chord: Encodable { let numeral: String, name: String, tones: [String] }
        struct Backing: Encodable { let symbol: String, bars: Int, root: Int, tones: [Int] }
        let home: Int, mode: String, name: String, notes: [String], degrees: [String]
        let parent: String, signature: [String], changes: [[String]], step: [String: String]?
        let chords: [Chord], sevenths: [Chord], backing: [Backing], pentatonic: [String: [String]]?
        let bridge: String?, respelling: String?

        init(_ scale: ModalScale) {
            home = scale.home.value
            mode = scale.mode.rawValue
            name = scale.name
            notes = scale.notes
            degrees = scale.degrees
            parent = scale.parent.tonicName
            signature = scale.parent.signature
            changes = scale.changes.map { [$0.degree, $0.note, $0.instead] }
            step = scale.darkerStep.map {
                [
                    "brighter": $0.brighter, "from": $0.from, "to": $0.to, "degree": $0.degree,
                    "rewritesHome": $0.rewritesHome ? "yes" : "no",
                ]
            }
            chords = scale.chords().map {
                Chord(numeral: $0.numeral, name: $0.name, tones: $0.tones)
            }
            sevenths = scale.chords(sevenths: true).map {
                Chord(numeral: $0.numeral, name: $0.name, tones: $0.tones)
            }
            backing = ModeGuide.backing(home: scale.home, mode: scale.mode).map {
                Backing(symbol: $0.symbol, bars: $0.bars, root: $0.rootMIDI, tones: $0.tonesMIDI)
            }
            pentatonic = scale.fromPentatonic.map { ["name": [$0.name], "added": $0.added] }
            bridge = ModeGuide.bridge(of: scale)
            respelling = ModeGuide.respelling(of: scale)
        }
    }

    private struct Position: Encodable {
        let home: Int, type: String, position: String, notes: [[Int]]

        init(scale: Scale, position: ScalePosition) {
            home = scale.key.value
            type = scale.type.rawValue
            self.position = position.name
            // string, fret, finger (0 for an open string), 1 when the note is home
            notes = Fretboard.notes(of: scale, in: position).inPosition
                .sorted { $0.string != $1.string ? $0.string > $1.string : $0.fret < $1.fret }
                .map { [$0.string, $0.fret, $0.finger ?? 0, $0.isRoot ? 1 : 0] }
        }
    }
}
