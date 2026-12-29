import Testing
import Theory

/// A note written on a letter with no fret of its own (C♭, F♭, E♯, B♯, or
/// a double sharp or flat) says where it is played, wherever the Theory
/// page, a lesson or a card shows it, as lesson 1 taught that nothing sits
/// between E and F.
struct PlayedSpellingTests {
    @Test(arguments: [
        ("E♯", "E♯ (played as F)"), ("C♭", "C♭ (played as B)"), ("F𝄪", "F𝄪 (played as G)"),
        ("E𝄪", "E𝄪 (played as F♯)"), ("B𝄫", "B𝄫 (played as A)"),
        ("C♭m", "C♭m (played as Bm)"), ("E♯7", "E♯7 (played as F7)"), ("B♭", "B♭"),
        ("F♯m", "F♯m"), ("G", "G"),
    ])
    func aNoteOrChordOnALetterWithNoFretSaysWhereItIsPlayed(written: String, said: String) {
        // Act
        let played = Spelling.played(written)

        // Assert
        #expect(played == said)
    }

    @Test func aChordSaysWhereItIsPlayedAfterTheWordChord() {
        // Act
        let odd = Spelling.played(chord: "C♭m")
        let plain = Spelling.played(chord: "Am")

        // Assert
        #expect(odd == "C♭m chord (played as Bm)")
        #expect(plain == "Am chord")
    }

    @Test func aListOfNotesSaysWhereItsOddOnesArePlayed() {
        // Act
        let odd = Spelling.playedNotes(in: ["C♭", "D♭", "E♭", "F♭", "G♭"])
        let plain = Spelling.playedNotes(in: ["G", "A", "B♭"])

        // Assert
        #expect(odd == "C♭ played as B, F♭ played as E")
        #expect(plain == nil)
    }

    @Test(arguments: Key.all)
    func everyKeysPageSaysWhereItsOddNotesArePlayed(key: Key) {
        // Arrange
        let rings: [Key.Ring] = [.major, .relativeMinor]

        // Act
        let texts = rings.flatMap { ring in
            [key.summary(on: ring)] + Self.texts(of: NeckChart(key, on: ring))
        }

        // Assert
        let unglossed = texts.flatMap(Self.unglossed)
        #expect(unglossed.isEmpty, "\(key.name): \(unglossed)")
    }

    @Test(arguments: 0..<12)
    func everyModeOnEveryHomeSaysWhereItsOddNotesArePlayed(home: Int) {
        // Arrange
        let pitch = PitchClass(home)
        let keySpelled = Key.all.flatMap(\.modes).filter { $0.home == pitch }
        let scales = Mode.allCases.map { ModalScale(home: pitch, mode: $0) } + keySpelled

        // Act
        let texts =
            scales.flatMap(Self.texts(of:))
            + TheoryLesson.modes(home: pitch).map(\.text)

        // Assert
        let unglossed = texts.flatMap(Self.unglossed)
        #expect(unglossed.isEmpty, "\(unglossed)")
    }

    @Test func everyKeysLessonSaysWhereItsOddNotesArePlayed() {
        // Act
        let unglossed = TheoryLesson.keys.map(\.text).flatMap(Self.unglossed)

        // Assert
        #expect(unglossed.isEmpty, "\(unglossed)")
    }

    @Test func everyCardsAnswerSaysWhereItsOddNotesArePlayed() {
        // Act
        let unglossed = Cards.all.flatMap { card in
            ([card.answer] + [card.counting].compactMap(\.self)).flatMap(Self.unglossed)
                .map { "\(card.id): \($0)" }
        }

        // Assert
        #expect(unglossed.isEmpty, "\(unglossed)")
    }

    /// What a mode's page, the neck and its lessons say of `scale`.
    private static func texts(of scale: ModalScale) -> [String] {
        let sentences: [String?] = [
            ModeGuide.bridge(of: scale), ModeGuide.brief(of: scale),
            ModeGuide.giveaway(of: scale), ModeGuide.giveaway(of: scale, sevenths: true),
            scale.whatMakesIt,
        ]
        return sentences.compactMap(\.self) + ModeGuide.ladderSteps(from: scale)
            + ModeGuide.backing(of: scale).map(\.explained) + texts(of: NeckChart(scale))
    }

    /// The key under the neck and each view's legend.
    private static func texts(of chart: NeckChart) -> [String] {
        ([chart.markedAre] + chart.views.map { chart.legend($0) }).compactMap(\.self)
    }

    /// The notes in `text` written on a letter with no fret of its own and
    /// said nowhere in it to be played on another, a key's or mode's name
    /// ("C♭ major", "E♯ Locrian", but not "a C♭ major chord") aside.
    private static func unglossed(_ text: String) -> [String] {
        let names =
            ["major", "minor", "natural", "Ionian", "Dorian", "Phrygian", "Lydian"]
            + ["Mixolydian", "Aeolian", "Locrian"]
        return text.matches(of: /[A-G][♯♭𝄪𝄫]/).compactMap { match -> String? in
            let note = String(text[match.range])
            guard ["E♯", "B♯", "C♭", "F♭"].contains(note) || note.contains(/[𝄪𝄫]/) else {
                return nil
            }
            let after = text[match.range.upperBound...]
            let named = names.first { after.hasPrefix(" \($0)") }
            if let named, !after.dropFirst(named.count + 1).hasPrefix(" chord") { return nil }
            return isGlossed(note, in: text) ? nil : "\(note) in “\(text)”"
        }
    }

    /// Whether `text` says where `note` is played: "E♯ (played as F)",
    /// "C♭m chord (played as Bm)", "a C♭ major chord, played as B", "C♭ (♭7, played as B)", "C♭ played as
    /// B", "E♯m (the same as Fm)", "E♯, played at F’s fret".
    private static func isGlossed(_ note: String, in text: String) -> Bool {
        text.ranges(of: note).contains { range in
            var gloss = text[range.upperBound...].drop { !" ,.;:()".contains($0) }
            for word in [" major", " minor", " chord"] where gloss.hasPrefix(word) {
                gloss = gloss.dropFirst(word.count)
            }
            if [", played a", " played a", " (the same as"].contains(where: gloss.hasPrefix) {
                return true
            }
            return gloss.hasPrefix(" (") && gloss.prefix { $0 != ")" }.contains("played as")
        }
    }
}
