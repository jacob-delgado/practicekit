import AudioEngine
import Testing

struct StepSoundTests {
    @Test(arguments: [
        (StepSound.silent, StepSound.chords(drone: false)),
        (.drone, .chords(drone: true)),
        (.chords(drone: false), .silent),
        (.chords(drone: true), .drone),
        (.comparison, .chords(drone: false)),
    ])
    func theChordsButtonKeepsTheDrone(from: StepSound, to: StepSound) {
        // Act & Assert
        #expect(from.togglingChords() == to)
    }

    @Test(arguments: [
        (StepSound.silent, StepSound.drone),
        (.drone, .silent),
        (.chords(drone: false), .chords(drone: true)),
        (.chords(drone: true), .chords(drone: false)),
    ])
    func theDroneButtonKeepsTheChords(from: StepSound, to: StepSound) {
        // Act & Assert
        #expect(from.togglingDrone() == to)
    }

    @Test(arguments: [
        (StepSound.silent, true, StepSound.chords(drone: false)),
        (.silent, false, .drone),
        (.chords(drone: false), true, .silent),
        (.chords(drone: true), true, .silent),
        (.drone, true, .silent),
        (.drone, false, .silent),
        (.comparison, true, .silent),
        (.alone(yardstick: false), true, .silent),
    ])
    func spaceStartsTheBackingOrStopsWhateverSounds(
        from: StepSound, backingChords: Bool, to: StepSound
    ) {
        // Act & Assert: the chords, or a drone under a scale with none
        #expect(from.togglingPlay(backingChords: backingChords) == to)
    }

    @Test(arguments: [
        (StepSound.silent, StepSound.comparison),
        (.comparison, .silent),
        (.drone, .comparison),
        (.chords(drone: true), .comparison),
    ])
    func theComparisonReplacesWhateverPlays(from: StepSound, to: StepSound) {
        // Act & Assert
        #expect(from.togglingComparison() == to)
    }

    @Test(arguments: [
        (StepSound.silent, StepSound.comparison, StepSound.Handover?.some(.takeClick)),
        (.drone, .chords(drone: true), .takeClick),
        (.chords(drone: false), .silent, .giveClickBack),
        (.comparison, .drone, .giveClickBack),
        (.chords(drone: false), .comparison, nil),
        (.drone, .alone(yardstick: true), .takeClick),
        (.alone(yardstick: false), .silent, .giveClickBack),
        (.silent, .drone, nil),
    ])
    func onlyOneClickPlays(from: StepSound, to: StepSound, handover: StepSound.Handover?) {
        // Act & Assert: a sound with its own click takes the bar's, and
        // gives it back when it stops
        #expect(from.handover(to: to) == handover)
    }

    @Test(arguments: [
        (StepSound.chords(drone: true), StepSound.drone),
        (.chords(drone: false), .silent),
        (.comparison, .silent),
        (.drone, .drone),
    ])
    func startingTheBarsClickKeepsOnlyTheDrone(from: StepSound, to: StepSound) {
        // Act & Assert
        #expect(from.underTheBarsClick == to)
    }

    @Test(arguments: [StepSound.comparison, .alone(yardstick: false)])
    func aSoundOverItsOwnDroneShowsTheDroneOnAndTurningItOffStopsIt(sound: StepSound) {
        // Act & Assert: the comparison plays over a drone, so its toggle is on
        #expect(sound.soundsDrone)
        #expect(sound.togglingDrone() == .silent)
    }

    @Test func silenceHasNoDroneAndTurningItOnStartsOne() {
        // Act & Assert
        #expect(!StepSound.silent.soundsDrone)
        #expect(StepSound.silent.togglingDrone() == .drone)
    }
}
