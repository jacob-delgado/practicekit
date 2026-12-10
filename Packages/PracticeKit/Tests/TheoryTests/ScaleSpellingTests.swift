import Testing
import Theory

struct ScaleSpellingTests {
    private static func notes(_ home: String, _ type: ScaleType) throws -> [String] {
        Scale(key: try #require(PitchClass(name: home)), type: type).notes
    }

    @Test func theBlueNoteIsTheFlatFifthUnlessThatNeedsAnOddName() throws {
        // Act
        let inA = try Self.notes("A", .blues)
        let inF = try Self.notes("F", .blues)
        let inEFlat = try Self.notes("E♭", .blues)

        // Assert: E♭ in A; B, not C♭, in F; A, not B𝄫, in E♭
        #expect(inA == ["A", "C", "D", "E♭", "E", "G"])
        #expect(inF == ["F", "A♭", "B♭", "B", "C", "E♭"])
        #expect(inEFlat == ["E♭", "G♭", "A♭", "A", "B♭", "D♭"])
    }

    @Test func pentatonicsAndModesAreSpelledLikeTheirName() throws {
        // Act
        let majorPentatonic = try Self.notes("D♭", .majorPentatonic)
        let minorPentatonic = try Self.notes("F♯", .minorPentatonic)
        let mixolydian = try Self.notes("D♭", .mixolydian)

        // Assert
        #expect(majorPentatonic == ["D♭", "E♭", "F", "A♭", "B♭"])
        #expect(minorPentatonic == ["F♯", "A", "B", "C♯", "E"])
        #expect(mixolydian == ["D♭", "E♭", "F", "G♭", "A♭", "B♭", "C♭"])
    }

    @Test(arguments: [
        ("D♭", ScaleType.naturalMinor, "Written C♯, not D♭: D♭ minor would need a double flat."),
        ("A♭", .minorPentatonic, "Written G♯, not A♭: G♯ minor has 5 sharps, A♭ minor 7 flats."),
        ("D♭", .major, "Written D♭, not C♯: D♭ major has 5 flats, C♯ major 7 sharps."),
        (
            "G♭", .majorPentatonic,
            "Also written G♭ major pentatonic, with 6 flats instead of 6 sharps."
        ),
    ])
    func aBlackKeyScaleSaysWhyItIsWrittenAsItIs(
        home: String, type: ScaleType, why: String
    )
        throws
    {
        // Arrange
        let scale = Scale(key: try #require(PitchClass(name: home)), type: type)

        // Act
        let said = scale.respelling

        // Assert
        #expect(said == why)
    }

    @Test(arguments: [
        ("B♭ major", "B flat major"),
        ("♭VII: F", "flat VII: F"),
        ("minor with D♯, the ♮6.", "minor with D sharp, the natural 6."),
        ("Show the modes of G♭ major", "Show the modes of G flat major"),
        ("C major (no sharps)", "C major (no sharps)"),
    ])
    func accidentalsAreSpokenAsWords(written: String, spoken: String) {
        // Act
        let said = Spelling.spoken(written)

        // Assert
        #expect(said == spoken)
    }

    @Test(arguments: ScaleType.allCases)
    func aRespellingNamesTheHomeTheScaleIsWrittenFrom(type: ScaleType) {
        // Arrange
        let scales = (0..<12).map { Scale(key: PitchClass($0), type: type) }

        // Act: "Written E♭, not D♯: …" or "Also written D♯ minor, …", the
        // other name always the same pitch as home, written the other way
        let wrong = scales.filter { scale in
            guard let said = scale.respelling, let home = scale.notes.first else { return false }
            let other: Substring
            if said.hasPrefix("Written \(home), not ") {
                other = said.dropFirst("Written \(home), not ".count)
            } else if said.hasPrefix("Also written ") {
                other = said.dropFirst("Also written ".count)
            } else {
                return true
            }
            let otherHome = String(other.prefix { $0 != " " && $0 != ":" })
            return otherHome == home || PitchClass(name: otherHome) != scale.key
        }

        // Assert
        #expect(scales.contains { $0.respelling != nil })
        #expect(wrong.map(\.name) == [])
    }

    @Test func aWhiteKeyScaleNeedsNoRespelling() throws {
        // Arrange
        let scale = Scale(key: try #require(PitchClass(name: "A")), type: .naturalMinor)

        // Act
        let said = scale.respelling

        // Assert
        #expect(said == nil)
    }

    @Test(arguments: ScaleType.allCases)
    func everyScaleStartsWithItsNameAndSpellsItsPitches(type: ScaleType) {
        // Act
        let scales = (0..<12).map { Scale(key: PitchClass($0), type: type) }

        // Assert: one note a pitch, home first as its name says, one letter
        // each (the blues' blue note shares a letter with the 4th or 5th)
        let letters = type == .blues ? 5 : type.intervals.count
        for scale in scales {
            let pitches = scale.notes.compactMap { PitchClass(name: $0) }
            #expect(pitches == scale.pitchClasses, "\(scale.name): \(scale.notes)")
            #expect(
                scale.name.hasPrefix((scale.notes.first ?? "?") + " "),
                "\(scale.name): \(scale.notes)")
            #expect(Set(scale.notes.map(\.first)).count == letters, "\(scale.name): \(scale.notes)")
        }
    }

    @Test func eachNoteHasItsDegreeAgainstMajor() throws {
        // Act
        let blues = Scale(key: try #require(PitchClass(name: "A")), type: .blues).degrees
        let bluesInF = Scale(key: try #require(PitchClass(name: "F")), type: .blues).degrees
        let dorian = Scale(key: try #require(PitchClass(name: "D")), type: .dorian).degrees
        let pentatonic = Scale(key: try #require(PitchClass(name: "C")), type: .majorPentatonic)
            .degrees

        // Assert: the blue note is ♭5 where it is written as a fifth, ♯4 as a fourth
        #expect(blues == ["1", "♭3", "4", "♭5", "5", "♭7"])
        #expect(bluesInF == ["1", "♭3", "4", "♯4", "5", "♭7"])
        #expect(dorian == ["1", "2", "♭3", "4", "5", "6", "♭7"])
        #expect(pentatonic == ["1", "2", "3", "5", "6"])
    }
}
