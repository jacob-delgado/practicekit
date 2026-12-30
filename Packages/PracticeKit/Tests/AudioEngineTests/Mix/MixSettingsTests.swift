import AudioEngine
import Library
import PracticeVocabulary
import Testing

/// Which stems a mix leaves out, and a mix with all but one heard again.
struct MixSettingsTests {
    /// A mix changed by `change`.
    private static func mix(_ change: (inout MixSettings) -> Void) -> MixSettings {
        var mix = MixSettings()
        change(&mix)
        return mix
    }

    @Test func aMutedGuitarIsLeftOutAlone() {
        // Arrange
        let mix = Self.mix { $0[.other].isMuted = true }

        // Act & Assert
        #expect(mix.leavesOut(only: .other))
    }

    @Test func everyStemButTheGuitarSoloedLeavesOutTheGuitarAlone() {
        // Arrange
        let mix = Self.mix { mix in
            for stem in [Stem.drums, .bass, .vocals] { mix[stem].isSoloed = true }
        }

        // Act & Assert
        #expect(mix.leavesOut(only: .other))
    }

    @Test func aMixWithEveryStemHeardLeavesNoneOut() {
        // Arrange
        let mix = MixSettings()

        // Act & Assert
        #expect(!mix.leavesOut(only: .other))
    }

    @Test(arguments: [
        ("the drums soloed", mix { $0[.drums].isSoloed = true }),
        (
            "the bass muted too",
            mix {
                $0[.other].isMuted = true; $0[.bass].isMuted = true
            }
        ),
        (
            "the vocals faded out too",
            mix {
                $0[.other].isMuted = true; $0[.vocals].volume = 0
            }
        ),
    ])
    func aMixMissingMoreThanTheGuitarDoesntLeaveOutTheGuitarAlone(
        _ how: String, _ mix: MixSettings
    ) {
        // Act & Assert
        #expect(!mix.leavesOut(only: .other), "\(how)")
    }

    @Test func hearingEveryStemButTheGuitarBringsTheBandBackAndKeepsTheGuitarsStrip() {
        // Arrange: the drums soloed, the bass muted, the vocals faded out,
        // the guitar muted and down a little
        let mix = Self.mix { mix in
            mix[.drums].isSoloed = true
            mix[.bass].isMuted = true
            mix[.vocals].volume = 0
            mix[.other].isMuted = true
            mix[.other].volume = 0.5
        }

        // Act
        let heard = mix.hearingEvery(but: .other)

        // Assert: drums, bass and vocals all heard; the guitar's strip kept
        for stem in [Stem.drums, .bass, .vocals] {
            #expect(heard.effectiveGain(of: stem) > 0, "\(stem) heard")
        }
        #expect(heard[.other].isMuted)
        #expect(heard[.other].volume == 0.5)
        #expect(heard.leavesOut(only: .other))
    }

    /// A part the mixer shows under 25% is too low to hear over a guitar
    /// played in the room, on a laptop's speakers: it counts as left out.
    @Test(arguments: [0.02, 0.24, 0.244])
    func aBandPartTurnedDownUnderAQuarterIsLeftOut(bass: Float) {
        // Arrange
        let mix = Self.mix { mix in
            mix[.other].isMuted = true
            mix[.bass].volume = bass
        }

        // Act & Assert
        #expect(!mix.leavesOut(only: .other))
    }

    /// The rule reads the fader as the mixer shows it, in whole percent:
    /// one that reads 25% counts as heard.
    @Test(arguments: [0.246, 0.25, 0.5])
    func aBandPartAtAQuarterOrMoreIsHeard(bass: Float) {
        // Arrange
        let mix = Self.mix { mix in
            mix[.other].isMuted = true
            mix[.bass].volume = bass
        }

        // Act & Assert
        #expect(mix.leavesOut(only: .other))
    }

    @Test func hearingTheBandBringsAPartUnderAQuarterUpAndLeavesTheRest() {
        // Arrange: the bass too low to hear, the vocals down a little
        let mix = Self.mix { mix in
            mix[.other].isMuted = true
            mix[.bass].volume = 0.1
            mix[.vocals].volume = 0.3
        }

        // Act
        let heard = mix.hearingEvery(but: .other)

        // Assert
        #expect(heard[.bass].volume == 1)
        #expect(heard[.vocals].volume == 0.3)
        #expect(heard.leavesOut(only: .other))
    }
}

/// The mix a run is played with, changed for that run only over the
/// song's saved mix, and what it changes, said.
struct RunMixTests {
    /// A saved mix with the vocals muted and the bass soloed.
    private static var practiceMix: MixSettings {
        var mix = MixSettings()
        mix[.vocals].isMuted = true
        mix[.bass].isSoloed = true
        return mix
    }

    @Test func theSavedMixPlaysAsSaved() {
        // Arrange
        let saved = Self.practiceMix

        // Act
        let heard = RunMix.saved.heard(saved)

        // Assert
        #expect(heard == saved)
    }

    @Test(arguments: [RunMix.guitarOff, .guitarOffForTheTest(bandHeard: false)])
    func theGuitarOffSilencesTheGuitarSavedSoloed(run: RunMix) {
        // Arrange: Guitar & Other soloed, which a solo would keep heard
        // though muted
        var saved = MixSettings()
        saved[.other].isSoloed = true

        // Act
        let heard = run.heard(saved)

        // Assert: the guitar silent, and the band heard, as nothing else
        // was soloed
        #expect(heard.effectiveGain(of: .other) == 0)
        #expect(heard.leavesOut(only: .other))
    }

    @Test func theGuitarOffMutesOnlyTheGuitarOverTheSavedMix() {
        // Arrange
        let saved = Self.practiceMix

        // Act
        let heard = RunMix.guitarOff.heard(saved)

        // Assert: the guitar muted, the bass still soloed
        #expect(heard[.other].isMuted)
        #expect(heard[.bass].isSoloed)
        #expect(!heard.leavesOut(only: .other))
    }

    @Test func theGuitarOffForTheTestLeavesOutTheGuitarAloneAndKeepsTheSavedMix() {
        // Arrange
        let saved = Self.practiceMix

        // Act
        let heard = RunMix.guitarOffForTheTest(bandHeard: true).heard(saved)

        // Assert: heard as a test is played; the saved mix as it was
        #expect(heard.leavesOut(only: .other))
        #expect(saved[.vocals].isMuted && saved[.bass].isSoloed)
    }

    @Test func theGuitarHeldOffWithoutTheBandMutesOnlyTheGuitarOverTheSavedMix() {
        // Arrange
        let saved = Self.practiceMix

        // Act
        let heard = RunMix.guitarOffForTheTest(bandHeard: false).heard(saved)

        // Assert: the guitar muted, the bass still soloed
        #expect(heard[.other].isMuted)
        #expect(heard[.bass].isSoloed)
    }

    @Test(arguments: [
        RunMix.guitarOff, .guitarOffForTheTest(bandHeard: true),
        .guitarOffForTheTest(bandHeard: false),
    ])
    func theGuitarIsOffInEveryOverride(_ run: RunMix) {
        // Act & Assert
        #expect(run.guitarIsOff)
    }

    @Test func theMixerShowsTheBandAsHeardForTheTest() {
        // Arrange
        let saved = Self.practiceMix

        // Act
        let shown = RunMix.guitarOffForTheTest(bandHeard: true).shown(saved)

        // Assert: the vocals on and nothing soloed, as heard; the guitar's
        // own strip as saved, its switch saying it's off
        #expect(!shown[.vocals].isMuted)
        #expect(!shown[.bass].isSoloed)
        #expect(!shown[.other].isMuted)
    }

    @Test(arguments: [RunMix.saved, .guitarOff, .guitarOffForTheTest(bandHeard: false)])
    func theMixerShowsTheSavedMixOtherwise(_ run: RunMix) {
        // Arrange
        let saved = Self.practiceMix

        // Act & Assert
        #expect(run.shown(saved) == saved)
    }

    @Test func aStripChangedOverTheBandForTheTestSavesOnlyItsChangedFader() {
        // Arrange: the vocals muted and the bass soloed, the band heard
        // over them for the test
        let saved = Self.practiceMix
        let run = RunMix.guitarOffForTheTest(bandHeard: true)
        var vocals = run.shown(saved)[.vocals]

        // Act: the vocals' fader, as the mixer shows them, moved
        vocals.volume = 0.5
        let changed = run.savedMix(saved, changing: .vocals, to: vocals)

        // Assert: the fader saved, the vocals still muted, the bass still
        // soloed
        #expect(changed[.vocals].volume == 0.5)
        #expect(changed[.vocals].isMuted)
        #expect(changed[.bass].isSoloed)
    }

    @Test func aStripChangedOverTheBandForTheTestKeepsItsFaderDown() {
        // Arrange: the drums faded out, shown up for the test
        var saved = MixSettings()
        saved[.drums].volume = 0
        let run = RunMix.guitarOffForTheTest(bandHeard: true)
        var drums = run.shown(saved)[.drums]

        // Act: the drums muted, as the mixer shows them
        drums.isMuted = true
        let changed = run.savedMix(saved, changing: .drums, to: drums)

        // Assert
        #expect(changed[.drums].isMuted)
        #expect(changed[.drums].volume == 0)
    }

    @Test(arguments: [RunMix.saved, .guitarOff])
    func aStripChangedOverTheSavedMixSavesTheChange(_ run: RunMix) {
        // Arrange
        let saved = Self.practiceMix
        var bass = run.shown(saved)[.bass]

        // Act
        bass.isSoloed = false
        bass.placement = .left
        let changed = run.savedMix(saved, changing: .bass, to: bass)

        // Assert
        #expect(changed[.bass] == bass)
        #expect(changed[.vocals] == saved[.vocals])
    }

    @Test(arguments: [
        RunMix.guitarOff, .guitarOffForTheTest(bandHeard: false),
        .guitarOffForTheTest(bandHeard: true),
    ])
    func theMixerShowsTheGuitarsSavedSoloWithTheGuitarOff(_ run: RunMix) {
        // Arrange: Guitar & Other soloed
        var saved = MixSettings()
        saved[.other].isSoloed = true

        // Act
        let shown = run.shown(saved)

        // Assert: the person's solo, to take off, though the band plays
        #expect(shown[.other].isSoloed)
    }

    @Test(arguments: [
        RunMix.guitarOff, .guitarOffForTheTest(bandHeard: false),
        .guitarOffForTheTest(bandHeard: true),
    ])
    func theGuitarsSavedSoloComesOffWithTheGuitarOff(_ run: RunMix) {
        // Arrange: Guitar & Other soloed, as the mixer shows it
        var saved = MixSettings()
        saved[.other].isSoloed = true
        var guitar = run.shown(saved)[.other]

        // Act: its Solo turned off
        guitar.isSoloed = false
        let changed = run.savedMix(saved, changing: .other, to: guitar)

        // Assert
        #expect(!changed[.other].isSoloed)
    }

    @Test func aStripChangedWithTheGuitarOffKeepsItsSavedSolo() {
        // Arrange: Guitar & Other soloed, with No guitar
        var saved = MixSettings()
        saved[.other].isSoloed = true
        var guitar = RunMix.guitarOff.shown(saved)[.other]

        // Act: its fader moved
        guitar.volume = 0.5
        let changed = RunMix.guitarOff.savedMix(saved, changing: .other, to: guitar)

        // Assert
        #expect(changed[.other].volume == 0.5)
        #expect(changed[.other].isSoloed)
    }

    @Test func aMixerChangeEndsNoGuitar() {
        // Act & Assert
        #expect(RunMix.guitarOff.afterAMixerChange == .saved)
    }

    @Test(arguments: [true, false])
    func aMixerChangeEndsTheBandForTheTestButNeverItsGuitarOff(_ bandHeard: Bool) {
        // Act
        let after = RunMix.guitarOffForTheTest(bandHeard: bandHeard).afterAMixerChange

        // Assert
        #expect(after == .guitarOffForTheTest(bandHeard: false))
    }

    @Test func theTestsGuitarOffIsNoGuitarOnceTheTestIsOver() {
        // Act & Assert
        #expect(RunMix.guitarOffForTheTest(bandHeard: true).afterTheTest == .guitarOff)
        #expect(RunMix.saved.afterTheTest == .saved)
    }

    @Test func theSavedMixHasTheGuitarOn() {
        // Act & Assert
        #expect(!RunMix.saved.guitarIsOff)
    }

    @Test func whatHearingTheBandChangesIsSaid() {
        // Arrange
        let saved = Self.practiceMix

        // Act
        let said = saved.changesHearingEvery(but: .other)

        // Assert
        #expect(said == "vocals on, nothing soloed")
    }

    /// A part brought up from under the floor goes to full, from 2% or
    /// from 0, and is said to, so its jump in level is no surprise.
    @Test func aFaderDownIsSaidToComeUpToFull() {
        // Arrange
        var saved = MixSettings()
        saved[.drums].volume = 0
        saved[.bass].isMuted = true

        // Act
        let said = saved.changesHearingEvery(but: .other)

        // Assert
        #expect(said == "drums up to full, bass on")
    }

    @Test func whatTheMixLeavesOutOfTheBandIsSaid() {
        // Arrange
        let saved = Self.practiceMix

        // Act
        let said = saved.bandLeftOutSaid(but: .other)

        // Assert
        #expect(said == "the vocals off and the bass soloed")
    }

    @Test func aFaderDownAndTwoPartsSoloedAreSaid() {
        // Arrange
        var saved = MixSettings()
        saved[.drums].isSoloed = true
        saved[.bass].isSoloed = true
        saved[.vocals].volume = 0

        // Act
        let said = saved.bandLeftOutSaid(but: .other)

        // Assert
        #expect(said == "the vocals all the way down and the drums and bass soloed")
    }

    /// A fader under the floor is said at its level, as the mixer shows
    /// it, never as too low to hear: at 20% a part is plainly heard.
    @Test func aPartUnderTheFloorIsSaidAtItsLevelAndToComeUp() {
        // Arrange
        var saved = MixSettings()
        saved[.bass].volume = 0.02

        // Act
        let leftOut = saved.bandLeftOutSaid(but: .other)
        let changes = saved.changesHearingEvery(but: .other)

        // Assert
        #expect(leftOut == "the bass at 2%")
        #expect(changes == "bass up to full")
    }

    @Test func eachPartUnderTheFloorIsSaidAtItsLevel() {
        // Arrange
        var saved = MixSettings()
        saved[.drums].volume = 0
        saved[.bass].volume = 0.02
        saved[.vocals].volume = 0.1

        // Act
        let said = saved.bandLeftOutSaid(but: .other)

        // Assert
        #expect(said == "the drums all the way down, the bass at 2% and the vocals at 10%")
    }

    /// What a run needs of the band to count names the method's floor
    /// where a fader is under it, and else asks for the band heard.
    @Test(arguments: [
        (Float(0.02), false, Self.floorNeeded),
        (0, false, Self.floorNeeded),
        (1, true, "Drums, bass and vocals all need to be heard for this run to count."),
    ])
    func whatTheBandNeedsIsSaid(drumsAt volume: Float, soloed: Bool, said expected: String) {
        // Arrange
        var saved = MixSettings()
        saved[.drums].volume = volume
        saved[.drums].isSoloed = soloed

        // Act
        let said = saved.bandNeededSaid(but: .other)

        // Assert
        #expect(said == expected)
    }

    private static let floorNeeded =
        "Drums, bass and vocals each need 25% or more for this run to count."

    @Test func aMixWithTheBandHeardLeavesNothingOutToSay() {
        // Arrange: only the guitar muted
        var saved = MixSettings()
        saved[.other].isMuted = true

        // Act & Assert
        #expect(saved.bandLeftOutSaid(but: .other) == nil)
    }

    @Test func aMixWithTheBandHeardChangesNothingToSay() {
        // Arrange: only the guitar muted
        var saved = MixSettings()
        saved[.other].isMuted = true

        // Act & Assert
        #expect(saved.changesHearingEvery(but: .other) == nil)
    }
}
