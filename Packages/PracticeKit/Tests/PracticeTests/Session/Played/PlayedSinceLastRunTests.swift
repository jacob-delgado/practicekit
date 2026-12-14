import Practice
import Testing
import Theory

/// A run is credited with what was played since the last one was marked,
/// not with the loop on as Clean or Miss is pressed.
struct PlayedSinceLastRunTests {
    private static let chorus = PlayedStretch.section(id: "chorus", name: "Chorus", loop: 60...80)

    @Test func nothingPlayedLeavesTheRunToTheLoopOnNow() {
        // Arrange
        let played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)

        // Act
        let covered = played.covered(by: .clean)

        // Assert
        #expect(covered == nil)
    }

    @Test func aSectionLoopedThenClearedIsTheSectionsRun() {
        // Arrange: the chorus three times over, then the loop cleared for a
        // few seconds of the bridge
        var played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)
        for _ in 0..<3 {
            played.played(from: 60, to: 80, over: Self.chorus, sounding: Self.silent(80))
        }

        // Act
        played.played(from: 80, to: 85, over: .wholeSong, sounding: Self.silent(80))

        // Assert
        #expect(played.covered(by: .clean) == Self.chorus)
    }

    @Test func thirtySecondsOfTheIntroIsntTheWholeSong() {
        // Arrange
        var played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)

        // Act
        played.played(from: 0, to: 30, over: .wholeSong, sounding: Self.silent(80))

        // Assert: a passage of the song, as a plain loop's run is
        #expect(played.covered(by: .clean) == .loop(LoopedPassage(seconds: 0...30, leeway: 2)))
    }

    @Test func aMissStoppedPartWayWithNoLoopIsTheWholeSongs() {
        // Arrange: the song from the start, breaking down at 1:10
        var played = PlayedSinceLastRun(songSeconds: 210, leeway: 2)

        // Act
        played.played(from: 0, to: 70, over: .wholeSong, sounding: Self.silent(80))

        // Assert: a miss of the song, not a run over a passage of it; a
        // clean run that short would be the passage's
        #expect(played.covered(by: .miss) == .wholeSong)
        #expect(played.covered(by: .clean) == .loop(LoopedPassage(seconds: 0...70, leeway: 2)))
    }

    @Test func aLoopSavedAsASectionWhilePlayingIsTheSectionsRun() {
        // Arrange: a riff looped for 8 seconds while its name is typed
        var played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)
        played.played(
            from: 60, to: 64, over: .loop(LoopedPassage(seconds: 60...66, leeway: 2)),
            sounding: Self.silent(80))
        played.played(
            from: 62, to: 66, over: .loop(LoopedPassage(seconds: 60...66, leeway: 2)),
            sounding: Self.silent(80))

        // Act: saved as Riff, then played once
        let riff = PlayedStretch.section(id: "riff", name: "Riff", loop: 60...66)
        played.played(from: 60, to: 66, over: riff, sounding: Self.silent(80))

        // Assert
        #expect(played.covered(by: .clean) == riff)
    }

    @Test func theSongFromStartToEndIsTheWholeSong() {
        // Arrange
        var played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)

        // Act: in steps, as the player reads its position, missing the
        // last few seconds' fade
        for start in stride(from: 0.0, to: 185, by: 0.5) {
            played.played(from: start, to: start + 0.5, over: .wholeSong, sounding: Self.silent(80))
        }

        // Assert
        #expect(played.covered(by: .clean) == .wholeSong)
    }

    @Test func aCleanRunStoppedAsTheOutroFadesIsTheWholeSongs() {
        // Arrange: a 3:30 song played to its last chord, 25 seconds of fade
        // still to come
        var played = PlayedSinceLastRun(songSeconds: 210, leeway: 2)
        played.played(from: 0, to: 185, over: .wholeSong, sounding: Self.silent(80))

        // Act
        let covered = played.covered(by: .clean)

        // Assert
        #expect(covered == .wholeSong)
    }

    @Test func playingTheSameStretchTwiceCountsItOnce() {
        // Arrange: the first half twice over is still half the song
        var played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)
        played.played(from: 0, to: 100, over: .wholeSong, sounding: Self.silent(80))

        // Act
        played.played(from: 0, to: 100, over: .wholeSong, sounding: Self.silent(80))

        // Assert
        #expect(played.covered(by: .clean) == .loop(LoopedPassage(seconds: 0...100, leeway: 2)))
    }

    @Test func aRunMarkedStartsTheCountAgain() {
        // Arrange
        var played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)
        played.played(from: 60, to: 80, over: Self.chorus, sounding: Self.silent(80))

        // Act
        played.startAgain()

        // Assert
        #expect(played.covered(by: .clean) == nil)
    }

    @Test func aRunIsAtTheSlowestTempoOfItsPass() {
        // Arrange
        var played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)

        // Act: played at 70, then sped up to 80 before the mark
        played.played(from: 0, to: 10, over: .wholeSong, sounding: Self.silent(70))
        played.played(from: 10, to: 20, over: .wholeSong, sounding: Self.silent(80))

        // Assert
        #expect(played.sound?.slowestBPM == 70)
    }

    @Test func aSongWithNoTempoGivesTheRunNone() {
        // Arrange
        var played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)

        // Act
        played.played(from: 0, to: 10, over: .wholeSong, sounding: Self.silent(nil))

        // Assert
        #expect(played.sound?.slowestBPM == nil)
    }

    @Test func theGuitarHeardAMomentIsARunWithTheGuitar() {
        // Arrange
        var played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)
        played.played(from: 0, to: 10, over: .wholeSong, sounding: Self.silent(80))

        // Act: unmuted for a moment, then muted again before the mark
        played.played(from: 10, to: 11, over: .wholeSong, sounding: Self.heard(80))
        played.played(from: 11, to: 20, over: .wholeSong, sounding: Self.silent(80))

        // Assert
        #expect(played.sound?.heardTheGuitar == true)
    }

    @Test func theGuitarOffThroughoutIsARunWithoutIt() {
        // Arrange
        var played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)

        // Act
        played.played(from: 0, to: 10, over: .wholeSong, sounding: Self.silent(80))
        played.played(from: 10, to: 20, over: .wholeSong, sounding: Self.silent(80))

        // Assert
        #expect(played.sound?.heardTheGuitar == false)
    }

    @Test func aRunMarkedForgetsTheTempoAndTheGuitar() {
        // Arrange
        var played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)
        played.played(from: 0, to: 10, over: .wholeSong, sounding: Self.heard(70))

        // Act
        played.startAgain()
        played.played(from: 10, to: 20, over: .wholeSong, sounding: Self.silent(80))

        // Assert
        #expect(played.sound == Self.silent(80))
    }

    @Test func aPassageLoopedSlowlyLeavesTheSongsRunAtItsOwnTempo() {
        // Arrange: the chorus looped twice at 60, with the guitar heard
        var played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)
        for _ in 0..<2 {
            played.played(from: 60, to: 80, over: Self.chorus, sounding: Self.heard(60))
        }

        // Act: then the whole song through at 80, the guitar off
        played.played(from: 0, to: 200, over: .wholeSong, sounding: Self.silent(80))

        // Assert
        #expect(played.covered(by: .clean) == .wholeSong)
        #expect(played.sound == Self.silent(80))
    }

    @Test func theSongStartedAgainForgetsTheSoundChecked() {
        // Arrange: ten seconds with the guitar heard, to check the sound
        var played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)
        played.played(from: 0, to: 10, over: .wholeSong, sounding: Self.heard(80))

        // Act: back to the start, the guitar off, and the song through
        played.played(from: 0, to: 200, over: .wholeSong, sounding: Self.silent(80))

        // Assert
        #expect(played.sound?.heardTheGuitar == false)
    }

    @Test func aLoopsLastPassGivesTheRunItsTempo() {
        // Arrange: the chorus once at 60
        var played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)
        played.played(from: 60, to: 80, over: Self.chorus, sounding: Self.silent(60))

        // Act: around again at 80
        played.played(from: 60, to: 80, over: Self.chorus, sounding: Self.silent(80))

        // Assert
        #expect(played.sound?.slowestBPM == 80)
    }

    @Test func goingBackMidSongKeepsHowThePassSounded() {
        // Arrange: the first half with the guitar heard
        var played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)
        played.played(from: 0, to: 100, over: .wholeSong, sounding: Self.heard(80))

        // Act: back ten seconds to play a bar again, slower, the guitar off
        // from there
        played.played(from: 90, to: 200, over: .wholeSong, sounding: Self.silent(70))

        // Assert: one pass, at its slowest, the guitar heard in it
        #expect(played.sound?.slowestBPM == 70)
        #expect(played.sound?.heardTheGuitar == true)
    }

    @Test func aRunInAnotherKeyForAMomentIsARunInIt() {
        // Arrange
        var played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)
        played.played(from: 0, to: 10, over: .wholeSong, sounding: Self.silent(80))

        // Act: a whole step up for a while, then back before the mark
        played.played(
            from: 10, to: 20, over: .wholeSong,
            sounding: PlayedSound(tempoBPM: 80, guitarHeard: false, keyShift: .up(2)))
        played.played(from: 20, to: 30, over: .wholeSong, sounding: Self.silent(80))

        // Assert: not the song in the band's key
        #expect(played.sound?.keyShift == .up(2))
    }

    /// A song in E♭ standard, whose band's key is Key up a fret on a
    /// standard-tuned guitar: a pass up 3 frets for a while isn't in the
    /// band's key, wherever Key was as it began or ended.
    @Test(arguments: [[3, 1], [1, 3], [0, 3, 1]])
    func aPassPartlyOffTheBandsKeyIsOffItHoweverItEnds(keyFrets: [Int]) {
        // Arrange
        var played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)

        // Act: ten seconds at each of Key's places, in turn
        for (index, frets) in keyFrets.enumerated() {
            played.played(
                from: Double(index) * 10, to: Double(index + 1) * 10, over: .wholeSong,
                sounding: PlayedSound(
                    tempoBPM: 80, guitarHeard: false, keyShift: KeyShift(semitones: frets),
                    bandsKey: .up(1)))
        }

        // Assert: up 3, off the band's key
        #expect(played.sound?.keyShift == .up(3))
    }

    @Test(arguments: [[0, 1], [1, 0]])
    func aPassInTheBandsKeyAllThroughIsInIt(keyFrets: [Int]) {
        // Arrange
        var played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)

        // Act
        for (index, frets) in keyFrets.enumerated() {
            played.played(
                from: Double(index) * 10, to: Double(index + 1) * 10, over: .wholeSong,
                sounding: PlayedSound(
                    tempoBPM: 80, guitarHeard: false, keyShift: KeyShift(semitones: frets),
                    bandsKey: .up(1)))
        }

        // Assert
        #expect(played.sound?.keyShift.isTheBandsKey(matching: .up(1)) == true)
    }

    @Test func theSongStartedAgainInItsOwnKeyForgetsTheKeyTried() {
        // Arrange: the opening a whole step up, to try it
        var played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)
        played.played(
            from: 0, to: 10, over: .wholeSong,
            sounding: PlayedSound(tempoBPM: 80, guitarHeard: false, keyShift: .up(2)))

        // Act: back to the start, as recorded, and the song through
        played.played(from: 0, to: 200, over: .wholeSong, sounding: Self.silent(80))

        // Assert
        #expect(played.sound?.keyShift == KeyShift.none)
    }

    @Test func timeOverAStretchOnTwoPlayersAddsUp() {
        // Arrange: on one player, the chorus for 30 seconds and the whole
        // song for 50; on the next, the chorus for 30
        var first = PlayedSinceLastRun(songSeconds: 200, leeway: 2)
        first.played(from: 60, to: 80, over: Self.chorus, sounding: Self.silent(80))
        first.played(from: 60, to: 70, over: Self.chorus, sounding: Self.silent(80))
        first.played(from: 0, to: 50, over: .wholeSong, sounding: Self.silent(80))
        var next = PlayedSinceLastRun(songSeconds: 200, leeway: 2)
        next.played(from: 60, to: 80, over: Self.chorus, sounding: Self.silent(80))
        next.played(from: 60, to: 70, over: Self.chorus, sounding: Self.silent(80))

        // Act
        let both = first.followed(by: next)

        // Assert: a minute of the chorus outweighs 50 seconds of the song
        #expect(both.covered(by: .miss) == Self.chorus)
    }

    @Test func aPassBegunAgainOnTheNextPlayerIsHowTheRunSounded() {
        // Arrange: the chorus at 60 on one player, then from its start at
        // 80, the guitar heard, on the next
        var first = PlayedSinceLastRun(songSeconds: 200, leeway: 2)
        first.played(from: 60, to: 80, over: Self.chorus, sounding: Self.silent(60))
        var next = PlayedSinceLastRun(songSeconds: 200, leeway: 2)
        next.played(from: 60, to: 80, over: Self.chorus, sounding: Self.heard(80))

        // Act
        let both = first.followed(by: next)

        // Assert
        #expect(both.sound == Self.heard(80))
    }

    @Test func theWholeSongPlayedAcrossTwoPlayersIsItsRun() {
        // Arrange: its first half on one player, the second on the next
        var first = PlayedSinceLastRun(songSeconds: 200, leeway: 2)
        first.played(from: 0, to: 100, over: .wholeSong, sounding: Self.silent(80))
        var next = PlayedSinceLastRun(songSeconds: 200, leeway: 2)
        next.played(from: 100, to: 200, over: .wholeSong, sounding: Self.silent(80))

        // Act
        let both = first.followed(by: next)

        // Assert: each half alone is a passage of it
        #expect(first.covered(by: .clean) != .wholeSong)
        #expect(both.covered(by: .clean) == .wholeSong)
    }

    @Test func onePassOfTheChorusAfterTheSongListenedThroughIsAChorusRun() {
        // Arrange: the whole song twice on its own page, the guitar heard,
        // then one pass of the chorus on the session's screen
        var page = PlayedSinceLastRun(songSeconds: 200, leeway: 2)
        for _ in 0..<2 {
            page.played(from: 0, to: 200, over: .wholeSong, sounding: Self.heard(80))
        }
        var session = PlayedSinceLastRun(songSeconds: 200, leeway: 2)
        session.played(from: 60, to: 80, over: Self.chorus, sounding: Self.silent(70))

        // Act
        let both = page.followed(by: session)

        // Assert: the pass just played, not the stretch played longest
        #expect(both.covered(by: .clean) == Self.chorus)
        #expect(both.sound == Self.silent(70))
    }

    @Test func theSongThroughAfterTheChorusLoopedLongerIsTheSongsRun() {
        // Arrange: four minutes of the chorus looped on the song's page,
        // then the whole song through on the session's screen
        var page = PlayedSinceLastRun(songSeconds: 200, leeway: 2)
        for _ in 0..<12 {
            page.played(from: 60, to: 80, over: Self.chorus, sounding: Self.silent(70))
        }
        var session = PlayedSinceLastRun(songSeconds: 200, leeway: 2)
        session.played(from: 0, to: 200, over: .wholeSong, sounding: Self.silent(80))

        // Act
        let both = page.followed(by: session)

        // Assert
        #expect(both.covered(by: .clean) == .wholeSong)
        #expect(both.sound == Self.silent(80))
    }

    private static func silent(_ bpm: Int?) -> PlayedSound {
        PlayedSound(tempoBPM: bpm, guitarHeard: false)
    }

    private static func heard(_ bpm: Int?) -> PlayedSound {
        PlayedSound(tempoBPM: bpm, guitarHeard: true)
    }
}
