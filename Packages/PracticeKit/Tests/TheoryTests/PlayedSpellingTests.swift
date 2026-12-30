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
    func everyKeysPageSaysWhereEachOddNoteIsPlayedAtItsFirstMention(key: Key) {
        // Arrange
        let rings: [Key.Ring] = [.major, .relativeMinor]

        // Act
        let texts = rings.flatMap { ring in
            let shown = key.scale(on: ring)
            return [key.summary(on: ring), shown.otherSongsOnItsHomeHeading]
                + key.modes.map { $0.listed(under: shown) }
                + Self.texts(of: NeckChart(key, on: ring))
        }

        // Assert
        let unglossed = texts.flatMap(Self.unglossed)
        #expect(unglossed.isEmpty, "\(key.name): \(unglossed)")
    }

    @Test(arguments: 0..<12)
    func everyModeOnEveryHomeSaysWhereEachOddNoteIsPlayedAtItsFirstMention(home: Int) {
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

    @Test func everyKeysLessonSaysWhereEachOddNoteIsPlayedAtItsFirstMention() {
        // Act
        let unglossed = TheoryLesson.keys.map(\.text).flatMap(Self.unglossed)

        // Assert
        #expect(unglossed.isEmpty, "\(unglossed)")
    }

    @Test func everyCardsAnswerSaysWhereEachOddNoteIsPlayedAtItsFirstMention() {
        // Act
        let unglossed = Cards.all.flatMap { card in
            ([card.answer] + [card.explanation].compactMap(\.self)).flatMap(Self.unglossed)
                .map { "\(card.id): \($0)" }
        }

        // Assert
        #expect(unglossed.isEmpty, "\(unglossed)")
    }

    @Test func aModeWhoseMajorOrMinorNeedsADoubleSharpSaysItsChangesByDegree() throws {
        // Arrange
        let fSharp = try #require(Key(named: "F♯"))

        // Act
        let locrian = fSharp.mode(.locrian)

        // Assert
        #expect(locrian.name == "E♯ Locrian")
        #expect(
            ModeGuide.bridge(of: locrian)
                == "E♯ Locrian is F♯ major’s notes with E♯ (played as F) as home: minor with its 2nd and 5th lowered, to F♯ (♭2) and B (♭5)."
        )
        #expect(ModeGuide.brief(of: locrian) == "Minor with a flat 2nd, F♯, and a flat 5th, B.")
        #expect(
            locrian.whatMakesIt
                == "F♯ (♭2) and B (♭5): the notes that make E♯ Locrian, each a half step under minor’s"
        )
        #expect(ModeGuide.ladderLabel(locrian) == "F♯ B (♭2\u{A0}♭5)")
        #expect(
            locrian.chords().map(\.name) == ["E♯dim", "F♯", "G♯m", "A♯m", "B", "C♯", "D♯m"])
    }

    @Test(arguments: [
        ("F♯", Mode.locrian, "F natural minor"), ("C♯", .mixolydian, "A♭ major"),
        ("C♯", .phrygian, "F natural minor"), ("C♯", .locrian, "C natural minor"),
        ("C♭", .dorian, "C♯ natural minor"), ("C♭", .lydian, "E major"),
        ("C♯", .dorian, "D♯ natural minor"), ("G", .mixolydian, "D major"),
    ])
    func aModesMajorOrMinorIsWrittenAsTheChooserWritesItWhereItsOwnWouldNeedADouble(
        key: String, mode: Mode, yardstick: String
    ) throws {
        // Arrange
        let scale = try #require(Key(named: key)).mode(mode)

        // Act
        let named = ModeGuide.yardstickName(of: scale)

        // Assert
        #expect(named == yardstick)
    }

    @Test(arguments: 0..<12)
    func everyModesMajorOrMinorIsAKeyTheCircleShows(home: Int) {
        // Arrange
        let pitch = PitchClass(home)
        let keySpelled = Key.all.flatMap(\.modes).filter { $0.home == pitch }
        let scales = Mode.allCases.map { ModalScale(home: pitch, mode: $0) } + keySpelled

        // Act
        let named = scales.map { ($0.name, ModeGuide.yardstickName(of: $0)) }

        // Assert
        let unshown = named.filter { _, yardstick in
            guard let yardstick else { return false }
            return !Self.circleKeys.contains(yardstick.replacing("natural minor", with: "minor"))
        }
        #expect(unshown.isEmpty, "\(unshown)")
    }

    /// The keys the circle shows, by name: "C♭ major", "A♭ minor".
    private static let circleKeys = Set(
        Key.all.map { "\($0.mode(.ionian).notes[0]) major" }
            + Key.all.map { "\($0.mode(.aeolian).notes[0]) minor" })

    /// Whether `note` before `word` names a key the circle shows, or a
    /// mode, which needs no gloss: "C♭ major", "E♯ Locrian", but not "E♯
    /// minor", which the circle writes F minor.
    private static func isAName(_ note: String, before word: String) -> Bool {
        switch word {
        case "major": circleKeys.contains("\(note) major")
        case "minor", "natural": circleKeys.contains("\(note) minor")
        default: true
        }
    }

    /// What a mode's page, the neck and its lessons say of `scale`.
    private static func texts(of scale: ModalScale) -> [String] {
        let sentences: [String?] = [
            ModeGuide.bridge(of: scale), ModeGuide.brief(of: scale),
            ModeGuide.giveaway(of: scale), ModeGuide.giveaway(of: scale, sevenths: true),
            scale.whatMakesIt, ModeGuide.ladderHome(of: scale),
            ModeGuide.signaturesAlongTheRow(from: scale), ModeGuide.respelling(of: scale),
            ModeGuide.darkerStep(of: scale),
        ]
        return sentences.compactMap(\.self) + ModeGuide.ladderSteps(from: scale)
            + ModeGuide.ladder(from: scale).map(ModeGuide.ladderLabel)
            + ModeGuide.backing(of: scale).map(\.explained) + texts(of: NeckChart(scale))
    }

    /// The key under the neck and each view's legend.
    private static func texts(of chart: NeckChart) -> [String] {
        ([chart.markedAre] + chart.views.map { chart.legend($0) }).compactMap(\.self)
    }

    /// The notes in `text` written on a letter with no fret of its own
    /// whose first mention doesn't say where it is played. A note in a
    /// chord symbol ("C♯/B♯") or a run of notes ("B♭ C♭ D♭") is no
    /// mention, as the words after it gloss it ("a C♯ chord over B♯
    /// (played as C)", "(C♭ played as B)"), though one the words never
    /// mention goes unglossed; nor is the name of a key the circle shows
    /// or of a mode ("C♭ major", "E♯ Locrian", but not "E♯ minor" or "a
    /// C♭ major chord"). A later mention may go bare, as a sentence
    /// glosses a word once.
    private static func unglossed(_ text: String) -> [String] {
        let names =
            ["major", "minor", "natural", "Ionian", "Dorian", "Phrygian", "Lydian"]
            + ["Mixolydian", "Aeolian", "Locrian"]
        var firstMentionGlossed: [String: Bool] = [:]
        var inSymbolsOrRuns: Set<String> = []
        for match in text.matches(of: /[A-G][♯♭𝄪𝄫]?/) {
            let note = String(text[match.range])
            guard ["E♯", "B♯", "C♭", "F♭"].contains(note) || note.contains(/[𝄪𝄫]/) else {
                continue
            }
            let before = text[..<match.range.lowerBound]
            let after = text[match.range.upperBound...]
            if before.hasSuffix("/") || after.hasPrefix("/")
                || before.contains(/[A-G][♯♭𝄪𝄫]? $/) || after.contains(/^ [A-G][♯♭𝄪𝄫]?[ )]/)
            {
                inSymbolsOrRuns.insert(note)
                continue
            }
            let named = names.first { after.hasPrefix(" \($0)") }
            if let named, !after.dropFirst(named.count + 1).hasPrefix(" chord"),
                Self.isAName(note, before: named)
            {
                continue
            }
            if firstMentionGlossed[note] == nil { firstMentionGlossed[note] = isGlossed(after) }
        }
        let bare =
            firstMentionGlossed.filter { !$0.value }.map(\.key)
            + inSymbolsOrRuns.subtracting(firstMentionGlossed.keys)
        return bare.sorted().map { "\($0) in “\(text)”" }
    }

    /// Whether `after`, what follows a note, says where it is played: "E♯
    /// (played as F)", "C♭m chord (played as Bm)", "a C♭ major chord,
    /// played as B", "C♭ (♭7, played as B)", "C♭ (♭7), played as B", "C♭
    /// played as B", "E♯m (the same as Fm)", "E♯, played at F’s fret".
    private static func isGlossed(_ after: Substring) -> Bool {
        var gloss = after.drop { !" ,.;:()".contains($0) }
        for word in [" major", " minor", " chord"] where gloss.hasPrefix(word) {
            gloss = gloss.dropFirst(word.count)
        }
        if gloss.hasPrefix(" ("), let close = gloss.firstIndex(of: ")"),
            gloss[gloss.index(after: close)...].hasPrefix(", played as")
        {
            return true
        }
        if [", played a", " played a", " (the same as"].contains(where: gloss.hasPrefix) {
            return true
        }
        return gloss.hasPrefix(" (") && gloss.prefix { $0 != ")" }.contains("played as")
    }
}
