import Testing
import Theory

struct KeyTests {
    private static func key(_ name: String) throws -> Key {
        Key(try #require(PitchClass(name: name)))
    }

    @Test func theCadenceGoesHomeAwayAndHomeAgain() throws {
        // Act
        let cadence = try Self.key("G").cadence

        // Assert: I, IV, V, I
        #expect(cadence.map(\.symbol) == ["G", "C", "D", "G"])
    }

    @Test func theCircleGoesUpInFifthsFromC() {
        // Act
        let names = Key.circle.map(\.name)

        // Assert
        #expect(names.prefix(4) == ["C major", "G major", "D major", "A major"])
        #expect(names.suffix(2) == ["B♭ major", "F major"])
    }

    @Test(arguments: [
        ("C", 0), ("G", 1), ("D", 2), ("E", 4), ("F♯", 6), ("F", -1), ("B♭", -2), ("D♭", -5),
    ])
    func keySignaturesCountTheirSharpsOrFlats(tonic: String, accidentals: Int) throws {
        // Act & Assert
        #expect(try Self.key(tonic).accidentals == accidentals)
    }

    @Test(arguments: [("G♭", -6), ("C♯", 7), ("C♭", -7)])
    func keysWrittenTheOtherWayHaveTheirOwnSignatures(tonic: String, accidentals: Int) throws {
        // Act
        let key = try #require(Key(named: tonic))

        // Assert
        #expect(key.accidentals == accidentals)
        #expect(key.name == "\(tonic) major")
    }

    @Test func thereAreFifteenMajorKeySignatures() {
        // Act & Assert
        #expect(Set(Key.all.map(\.accidentals)) == Set(-7...7))
    }

    @Test(arguments: [
        ("F♯", "B major", "C♯ major"), ("D♭", "G♭ major", "A♭ major"),
        ("C♯", "F♯ major", "A♭ major"), ("C♭", "E major", "G♭ major"),
    ])
    func neighborsAcrossTheEnharmonicSeamAreSpelledByLetterWhereThatIsAKey(
        tonic: String, below: String, above: String
    ) throws {
        // Arrange: C♯'s G♯ major and C♭'s F♭ major would need a double
        // sharp or flat, so the circle's A♭ and E
        let key = try #require(Key(named: tonic))

        // Act
        let neighbors = key.neighbors

        // Assert
        #expect(neighbors.subdominant.name == below)
        #expect(neighbors.dominant.name == above)
    }

    @Test(arguments: [
        ("G", ["C", "D"]), ("C♯", ["F♯", "G♯ (the same as A♭)"]),
        ("C♭", ["F♭ (the same as E)", "G♭"]),
    ])
    func theIVAndVChordsSayWhichNeighborTheyAre(tonic: String, chords: [String]) throws {
        // Arrange: C♯ major's V is G♯, though the key a fifth above is A♭
        let key = try #require(Key(named: tonic))

        // Act & Assert
        #expect(key.neighborChords == chords)
    }

    @Test(arguments: [
        (
            "G", Key.Ring.major,
            "1 sharp: F♯. Relative minor: E minor. Beside it on the circle: C major, a fifth below, and D major, a fifth above. Their chords, C and D, are its IV and V."
        ),
        (
            "G", .relativeMinor,
            "1 sharp: F♯. Relative major: G major. Beside it on the circle: A minor, a fifth below, and B minor, a fifth above. Their chords, Am and Bm, are its iv and v. Many songs in E minor play B or B7, the V, in place of Bm: its D♯ leads up to E."
        ),
        (
            "C♯", .relativeMinor,
            "7 sharps: F♯, C♯, G♯, D♯, A♯, E♯ (played as F), B♯ (played as C). Relative major: C♯ major. Beside it on the circle: D♯ minor, a fifth below, and F minor, a fifth above. Their chords, D♯m and E♯m (the same as Fm), are its iv and v. Many songs in A♯ minor play E♯ or E♯7 (played as F and F7), the V, in place of E♯m: its G𝄪 (played as A) leads up to A♯."
        ),
        (
            "F♯", .relativeMinor,
            "6 sharps: F♯, C♯, G♯, D♯, A♯, E♯ (played as F). Relative major: F♯ major. Beside it on the circle: G♯ minor, a fifth below, and A♯ minor (the same notes as B♭ minor), a fifth above. Their chords, G♯m and A♯m, are its iv and v. Many songs in D♯ minor play A♯ or A♯7, the V, in place of A♯m: its C𝄪 (played as D) leads up to D♯."
        ),
    ])
    func theKeyBesideTheCircleIsSaidFromItsOwnHome(
        tonic: String, ring: Key.Ring, said: String
    ) throws {
        // Arrange: E minor, chosen on the inner ring at G's place, is
        // told from E, as G major is from G
        let key = try #require(Key(named: tonic))

        // Act & Assert
        #expect(key.summary(on: ring) == said)
    }

    /// Lesson 1 said nothing sits between B and C, so a flat or sharp on
    /// a letter with no fret between says where it is played.
    @Test(arguments: [
        ("G♭", "6 flats: B♭, E♭, A♭, D♭, G♭, C♭ (played as B). "),
        ("C♭", "7 flats: B♭, E♭, A♭, D♭, G♭, C♭ (played as B), F♭ (played as E). "),
        ("D", "2 sharps: F♯, C♯. "),
    ])
    func aKeysLineSaysWhereASharpOrFlatWithNoFretOfItsOwnIsPlayed(
        tonic: String, line: String
    ) throws {
        // Arrange
        let key = try #require(Key(named: tonic))

        // Act
        let summary = key.summary(on: .major)

        // Assert
        #expect(summary.hasPrefix(line))
    }

    @Test func aMinorKeysChordsAreNumberedFromItsOwnHome() throws {
        // Arrange
        let eMinor = try Self.key("G").scale(on: .relativeMinor)

        // Act
        let chords = eMinor.chords()

        // Assert: E minor's i to ♭VII, as the Modes view numbers Aeolian's
        #expect(eMinor.everydayName == "E minor")
        #expect(chords.map(\.name) == ["Em", "F♯dim", "G", "Am", "Bm", "C", "D"])
        #expect(chords.map(\.numeral) == ["i", "ii°", "♭III", "iv", "v", "♭VI", "♭VII"])
    }

    /// Home, away and home again: a minor key's on its V7, B7 in E minor,
    /// whose leading tone pulls home, as most songs in it play.
    @Test(arguments: [
        ("G", Key.Ring.major, ["G", "C", "D", "G"], ["I", "IV", "V", "I"]),
        ("G", .relativeMinor, ["Em", "Am", "B7", "Em"], ["i", "iv", "V7", "i"]),
        ("F", .relativeMinor, ["Dm", "Gm", "A7", "Dm"], ["i", "iv", "V7", "i"]),
    ])
    func theCadenceGoesHomeOnTheV(
        tonic: String, ring: Key.Ring, names: [String], numerals: [String]
    ) throws {
        // Arrange
        let scale = try Self.key(tonic).scale(on: ring)

        // Act
        let cadence = scale.cadence

        // Assert
        #expect(cadence.map(\.name) == names)
        #expect(cadence.map(\.numeral) == numerals)
    }

    /// The loop of four chords so many songs ride: a major's I, V, vi,
    /// IV, and a minor's the same four from its own home, i, ♭VI, ♭III,
    /// ♭VII, as the chord row numbers them.
    @Test(arguments: [
        ("G", Key.Ring.major, ["G", "D", "Em", "C"], ["I", "V", "vi", "IV"]),
        ("C", .major, ["C", "G", "Am", "F"], ["I", "V", "vi", "IV"]),
        ("G", .relativeMinor, ["Em", "C", "G", "D"], ["i", "♭VI", "♭III", "♭VII"]),
    ])
    func theFourChordLoopIsOneTheSongsRide(
        tonic: String, ring: Key.Ring, names: [String], numerals: [String]
    ) throws {
        // Arrange
        let scale = try Self.key(tonic).scale(on: ring)

        // Act
        let loop = try #require(scale.fourChordLoop)

        // Assert
        #expect(loop.map(\.name) == names)
        #expect(loop.map(\.numeral) == numerals)
    }

    @Test func aModeHasNoFourChordLoop() {
        // Act
        let loop = ModalScale(home: PitchClass(7), mode: .mixolydian).fourChordLoop

        // Assert
        #expect(loop == nil)
    }

    @Test(arguments: [("F♯", "G♭"), ("D♭", "C♯"), ("B", "C♭"), ("G♭", "F♯")])
    func keysWrittenEitherWayKnowTheirOtherName(tonic: String, other: String) throws {
        // Act
        let key = try #require(Key(named: tonic))

        // Assert
        #expect(key.enharmonic?.tonicName == other)
    }

    @Test func gMajorHasItsSevenChordsAndRelativeMinor() throws {
        // Arrange
        let key = try Self.key("G")

        // Act & Assert
        #expect(key.chords.map(key.symbol) == ["G", "Am", "Bm", "C", "D", "Em", "F♯dim"])
        #expect(key.relativeMinor.name() == "E")
        #expect(key.neighbors.subdominant.name == "C major")
        #expect(key.neighbors.dominant.name == "D major")
    }

    @Test func flatKeysSpellTheirChordsWithFlats() throws {
        // Arrange
        let key = try Self.key("F")

        // Act & Assert
        #expect(key.chords.map(key.symbol) == ["F", "Gm", "Am", "B♭", "C", "Dm", "Edim"])
    }

    /// Out of the key, a chord's root is spelled as players write it: a
    /// borrowed chord on a flat degree (B♭ in C), a diminished chord on
    /// the raised degree it leads up from (C♯dim to Dm), and never C♭,
    /// F♭, E♯ or B♯, which only a key's own scale writes.
    @Test(arguments: [
        ("C", 10, ChordQuality.major, "B♭"),
        ("C", 1, ChordQuality.diminished, "C♯dim"),
        ("C", 8, ChordQuality.diminished, "G♯dim"),
        ("C", 3, ChordQuality.minor7Flat5, "D♯m7♭5"),
        ("C", 1, ChordQuality.major, "D♭"),
        ("E♭", 11, ChordQuality.major, "B"),
        ("G♭", 4, ChordQuality.major, "E"),
        // Leading up to F♯, the raised fourth keeps its sharp
        ("B", 5, ChordQuality.diminished, "E♯dim"),
    ])
    func aChordOutsideTheKeyIsSpelledAsPlayersWriteIt(
        key: String, root: Int, quality: ChordQuality, symbol: String
    ) throws {
        // Act & Assert
        #expect(try Self.key(key).symbol(Chord(root: PitchClass(root), quality: quality)) == symbol)
    }

    @Test func notesAreSpelledByLetter() throws {
        // Act & Assert
        #expect(try Self.key("F♯").spelledScale == ["F♯", "G♯", "A♯", "B", "C♯", "D♯", "E♯"])
        #expect(try Self.key("D♭").spelledScale == ["D♭", "E♭", "F", "G♭", "A♭", "B♭", "C"])
        #expect(Spelling.chord(root: "F♯", quality: .minor) == ["F♯", "A", "C♯"])
        #expect(Spelling.chord(root: "E♭", quality: .minor) == ["E♭", "G♭", "B♭"])
        #expect(
            try Self.key("F♯").symbol(Chord(root: PitchClass(5), quality: .diminished)) == "E♯dim")
        #expect(try Self.key("F♯").relativeMinorName == "D♯")
    }

    @Test(arguments: [
        ("E", ["F♯", "C♯", "G♯", "D♯"]), ("E♭", ["B♭", "E♭", "A♭"]),
        ("C♭", ["B♭", "E♭", "A♭", "D♭", "G♭", "C♭", "F♭"]), ("C", []),
    ])
    func theSignatureIsInTheOrderItIsWritten(key: String, signature: [String]) throws {
        // Act
        let written = try #require(Key(named: key)).signature

        // Assert
        #expect(written == signature)
    }

    @Test(arguments: [
        ("C", "No sharps or flats"), ("G", "1 sharp: F♯"),
        ("F♯", "6 sharps: F♯, C♯, G♯, D♯, A♯, E♯"), ("B♭", "2 flats: B♭, E♭"),
    ])
    func theSignatureIsSaidWithItsSharpsOrFlats(key: String, said: String) throws {
        // Act & Assert
        #expect(try #require(Key(named: key)).signatureName == said)
    }

    @Test(arguments: [
        ("C", nil), ("G", "1♯"), ("F♯", "6♯"), ("G♭", "6♭"), ("B♭", "2♭"), ("C♯", "7♯"),
    ])
    func theCircleMarksEachKeyWithItsCountOfSharpsOrFlats(key: String, mark: String?) throws {
        // Act & Assert
        #expect(try #require(Key(named: key)).signatureMark == mark)
    }

    @Test(arguments: [
        ("G", "D"), ("C", "Am"), ("E", "Am"), ("E7", "Am"), ("G7", "C"), ("E7", "A7"),
        ("A7", "D7"), ("D7", "A7"), ("E7", "D7"), ("E", "D7"), ("D7", "A"), ("F", "E7"),
    ])
    func chordsInOneKeyOrABluesPairWell(first: String, second: String) throws {
        // Arrange
        let one = try #require(Chord(symbol: first))
        let other = try #require(Chord(symbol: second))

        // Act & Assert
        #expect(one.pairsWell(with: other))
        #expect(other.pairsWell(with: one))
    }

    @Test(arguments: [("G", "G"), ("C#m", "G"), ("C", "F#"), ("Am", "F#m"), ("B7", "F")])
    func chordsThatShareNoKeyDoNotPairWell(first: String, second: String) throws {
        // Arrange
        let one = try #require(Chord(symbol: first))
        let other = try #require(Chord(symbol: second))

        // Act & Assert
        #expect(!one.pairsWell(with: other))
    }

    @Test(arguments: [(0, 7, 1), (0, 5, -1), (7, 8, -5), (0, 6, -6), (5, 7, 2), (7, 7, 0)])
    func theCircleTurnsTheShortWayFromOneKeyToAnother(from: Int, to: Int, places: Int) {
        // Act: C to G one place clockwise, C to F one back, G to A♭ five back
        let turn = Key.circlePlaces(from: PitchClass(from), to: PitchClass(to))

        // Assert
        #expect(turn == places)
    }
}
