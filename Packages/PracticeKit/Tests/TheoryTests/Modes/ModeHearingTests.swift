import Testing
import Theory

struct ModeHearingTests {
    /// SplitMix64: the same draws on every run.
    private struct Seeded: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var mixed = state
            mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
            mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
            return mixed ^ (mixed >> 31)
        }
    }

    private static func earCard(_ mode: Mode) throws -> Card {
        try #require(
            Cards.all.first { $0.deck == .modesByEar && $0.answer.hasPrefix("A \(mode.name):") })
    }

    @Test func aModeHeardThroughItsChordsNamesTheHomeAndPlaysThemOverADrone() throws {
        // Arrange
        let dorian = try Self.earCard(.dorian)

        // Act
        let heard = Cards.heard(dorian, as: ModeHearing(home: PitchClass(2), sound: .chords))

        // Assert: D Dorian's i–IV over a drone on D
        #expect(heard.id == dorian.id)
        #expect(heard.prompt == "Listen: a drone on D, then chords over it. Which mode?")
        #expect(heard.answer == "D Dorian: minor with B, the raised 6th")
        #expect(
            heard.sound
                == .chordsOverDrone(
                    homeMIDI: 38,
                    ModeGuide.backing(of: ModalScale(home: PitchClass(2), mode: .dorian))))
    }

    @Test func aModeHeardOnABlackKeyIsAnsweredAsItsParentKeySpellsIt() throws {
        // Arrange
        let mixolydian = try Self.earCard(.mixolydian)

        // Act
        let heard = Cards.heard(mixolydian, as: ModeHearing(home: PitchClass(1), sound: .scale))

        // Assert: the drone by both names; the answer as G♭ major spells it,
        // the scale rising from D♭3
        #expect(heard.prompt == "Listen: a drone on D♭/C♯, then a scale over it. Which mode?")
        #expect(heard.answer == "D♭ Mixolydian: major with C♭ (played as B), the ♭7")
        #expect(heard.sound == .overDrone([49, 51, 53, 54, 56, 58, 59, 61]))
    }

    /// Each mode spells its home as its parent key does (G♭ only in
    /// Lydian, D♯ only in Phrygian), so a prompt that spelled it so would
    /// give the answer away.
    @Test(arguments: 0..<12, ModeHearing.Sound.allCases)
    func thePromptNamesTheDroneAlikeForEveryMode(home: Int, sound: ModeHearing.Sound) throws {
        // Arrange
        let hearing = ModeHearing(home: PitchClass(home), sound: sound)
        let cards = Cards.all.filter { $0.deck == .modesByEar }

        // Act
        let prompts = Set(cards.map { Cards.heard($0, as: hearing).prompt })

        // Assert
        #expect(prompts.count == 1)
    }

    @Test func aWhichModeCardKeepsTheIDItsSavedReviewsHave() throws {
        // Act
        let dorian = try Self.earCard(.dorian)

        // Assert: reviews saved when it was heard on A alone still count
        #expect(dorian.id == "modesByEar-9-dorian")
    }

    @Test func aCardNotHeardByEarStaysAsItIs() throws {
        // Arrange
        let card = try #require(Cards.all.first { $0.deck == .modeColors })

        // Act
        let heard = Cards.heard(card, as: ModeHearing(home: PitchClass(2), sound: .chords))

        // Assert
        #expect(heard == card)
    }

    @Test func aDrawNeverRepeatsTheLastHomeAndReachesEveryOtherHomeAndSound() {
        // Arrange
        var generator = Seeded(state: 42)
        var last = PitchClass(9)
        var homes: Set<PitchClass> = []
        var sounds: Set<ModeHearing.Sound> = []
        var repeated = false

        // Act
        for _ in 0..<500 {
            let hearing = ModeHearing.draw(after: last, using: &generator)
            repeated = repeated || hearing.home == last
            homes.insert(hearing.home)
            sounds.insert(hearing.sound)
            last = hearing.home
        }

        // Assert
        #expect(!repeated)
        #expect(homes.count == 12)
        #expect(sounds == [.scale, .chords])
    }
}
