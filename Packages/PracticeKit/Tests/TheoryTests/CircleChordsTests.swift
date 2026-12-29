import Testing
import Theory

struct CircleChordsTests {
    /// The chord at each place, as "numeral name@ring.place", in the key's
    /// own order.
    private static func placed(_ key: Key, on ring: Key.Ring) -> [String] {
        key.circleChords(on: ring).map {
            "\($0.chord.numeral) \($0.chord.name)@\($0.ring).\($0.place)"
        }
    }

    @Test func aMajorKeysChordsAreOneWedgeRoundItsPlace() {
        // Arrange: G is the circle's second place
        let key = Key(PitchClass(7))

        // Act
        let chords = Self.placed(key, on: .major)

        // Assert: I, IV and V outside; ii, iii and vi inside them; vii°
        // innermost, beside iii
        #expect(
            chords == [
                "I G@outer.1", "ii Am@inner.0", "iii Bm@inner.2", "IV C@outer.0", "V D@outer.2",
                "vi Em@inner.1", "vii° F♯dim@innermost.3",
            ])
    }

    @Test func aMinorKeysChordsAreTheSameWedgeNumberedFromItsHome() {
        // Arrange: E minor, at G's place on the inner ring
        let key = Key(PitchClass(7))

        // Act
        let chords = Self.placed(key, on: .relativeMinor)

        // Assert: numbered as the Modes view numbers Aeolian's
        #expect(
            chords == [
                "i Em@inner.1", "ii° F♯dim@innermost.3", "♭III G@outer.1", "iv Am@inner.0",
                "v Bm@inner.2", "♭VI C@outer.0", "♭VII D@outer.2",
            ])
    }

    @Test func aWedgeAcrossTheTopOfTheCircleWrapsRound() {
        // Arrange: F, the circle's last place, its V C at the top
        let key = Key(PitchClass(5))

        // Act
        let places = key.circleChords(on: .major).map { "\($0.ring).\($0.place)" }

        // Assert
        #expect(
            Set(places) == [
                "outer.11", "outer.10", "outer.0", "inner.11", "inner.10", "inner.0",
                "innermost.1",
            ])
    }

    @Test func aKeyWrittenTheOtherWayNamesItsChordsItsOwnWay() throws {
        // Arrange: C♯ major, at D♭'s place
        let key = try #require(Key(named: "C♯"))

        // Act
        let chords = key.circleChords(on: .major)

        // Assert: spelled with sharps, as its chord row is, at D♭'s place
        #expect(chords.map(\.chord.name) == ["C♯", "D♯m", "E♯m", "F♯", "G♯", "A♯m", "B♯dim"])
        #expect(chords.first?.place == 7)
    }

    @Test func voiceOverHearsWhatEachChordIsToTheKey() throws {
        // Arrange
        let minor = Key(PitchClass(7))
        let sharps = Key(PitchClass(6))

        // Act
        let roles = minor.circleChords(on: .relativeMinor).map(\.role)
        let home = sharps.circleChords(on: .major).first?.role

        // Assert: after the chord's own name on its button
        #expect(
            roles.prefix(3) == [
                "the 1 chord of E minor", "the 2 chord of E minor", "the flat 3 chord of E minor",
            ])
        #expect(home == "the 1 chord of F sharp major")
    }
}
