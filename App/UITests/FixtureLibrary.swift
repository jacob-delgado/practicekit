import XCTest

/// Names the songs the app should synthesize for a UI test (the app builds
/// them itself; see `UITestLibrary` in the app target for why).
struct FixtureLibrary {
    let songs: [String]
    var songsWithoutStems: [String] = []
    /// Songs the app writes and queues for import at launch.
    var imports: [String] = []
    /// Whether the app opens on the tuner, as it does for people; most tests
    /// start past it.
    var opensOnTuner = false
    /// Whether each person is asked about online lookups on first use, as
    /// people are; most tests start past it.
    var asksAboutOnlineLookups = false
    /// What looking lyrics up answers, in place of LRCLIB: tests never go
    /// online.
    var lookedUpLyrics: String?
    /// The screen to lay windows out for. Windows open at 90% of it, and
    /// never below the main window's minimum (760 by 560), so a small
    /// screen gives the smallest window a 13-inch laptop could show.
    var screen = "1024x743"
    /// Whether the library's journal can't be opened: a file stands where
    /// its folder would go.
    var journalWontOpen = false
    /// Whether the app is refused the microphone, as System Settings'
    /// Privacy pane can refuse it.
    var microphoneRefused = false
    /// Whether a song's player can't start its sound output, as when the
    /// chosen output device is gone.
    var soundUnavailable = false
    /// Whether every quiz question shows a chord box, which a day's quiz
    /// shows only now and then.
    var quizShowsChordBoxes = false
    /// Whether every quiz question shows a chord's shape on the neck with a
    /// string left unplayed, which a day's quiz shows only now and then.
    var quizShowsMutedChordsOnTheNeck = false
    /// The scales the person has passed already, if any.
    var scalesPassed: ScalesPassed?
    /// A song held at its full speed yesterday, 5 clean in a row, if any:
    /// a day's practice before the test's.
    var heldAtFullSpeed: (song: String, bpm: Int)?
    /// Whether that song was held two days ago instead, and played alone
    /// yesterday: a clean cold run at full speed with its guitar off.
    var playedAloneYesterday = false
    /// Whether that song was held two days ago instead, and yesterday
    /// held only 10 BPM slower: a lower day after full speed.
    var heldSlowerYesterday = false
    /// A song held yesterday at `bpm`, 5 clean in a row, under its full
    /// speed, if any: where it was left off.
    var heldUnderFullSpeed: (song: String, bpm: Int)?
    /// A song played on each of the six days before the test, clean but
    /// never faster than `bpm`, if any: stuck at that tempo.
    var stuckAt: (song: String, bpm: Int)?

    /// Scales passed before the test, as the app's UI-test hook passes them.
    enum ScalesPassed: String {
        /// Every scale on the path, weeks ago, which takes weeks of
        /// practice to reach.
        case everyOne = "every-one-passed"
        /// The path's first, the day before, so it is played from memory
        /// first.
        case firstYesterday = "first-passed-yesterday"
        /// The path's first, three days before, and missed from memory
        /// once since, so one more miss puts it back on the path.
        case firstMissedOnce = "first-missed-once"
    }

    /// The song held before the test, as the app's UI-test hook reads it:
    /// "Song 120@120@alone".
    private var held: String? {
        if let heldAtFullSpeed {
            return "\(heldAtFullSpeed.song)@\(heldAtFullSpeed.bpm)"
                + (playedAloneYesterday ? "@alone" : heldSlowerYesterday ? "@slower" : "")
        }
        return heldUnderFullSpeed.map { "\($0.song)@\($0.bpm)" }
    }

    /// Launches the app with this library instead of ~/Music/PracticeKit.
    @MainActor
    func launch(_ app: XCUIApplication = XCUIApplication()) -> XCUIApplication {
        // Never restore windows saved by an earlier test's launch: the harness
        // kills the app, and macOS may then restore it with no window at all.
        app.launchArguments += ["-ApplePersistenceIgnoreState", "YES"]
        app.launchArguments += ["-opensOnTuner", opensOnTuner ? "YES" : "NO"]
        app.launchArguments += [
            "-asksAboutOnlineLookups", asksAboutOnlineLookups ? "YES" : "NO",
        ]
        // Lay windows out for CI's 1024 by 768 screen on any display, so a
        // layout that overflows there fails here too.
        app.launchEnvironment["PRACTICEKIT_UI_TEST_SCREEN"] = screen
        app.launchEnvironment["PRACTICEKIT_UI_TEST_LIBRARY"] =
            songs.joined(separator: ";") + "|" + songsWithoutStems.joined(separator: ";")
        if let lookedUpLyrics {
            app.launchEnvironment["PRACTICEKIT_UI_TEST_LYRICS"] = lookedUpLyrics
        }
        if journalWontOpen {
            app.launchEnvironment["PRACTICEKIT_UI_TEST_JOURNAL"] = "unopenable"
        }
        if microphoneRefused {
            app.launchEnvironment["PRACTICEKIT_UI_TEST_MICROPHONE"] = "refused"
        }
        if soundUnavailable {
            app.launchEnvironment["PRACTICEKIT_UI_TEST_SOUND"] = "unavailable"
        }
        if quizShowsChordBoxes {
            app.launchEnvironment["PRACTICEKIT_UI_TEST_QUIZ"] = "chord-boxes"
        }
        if quizShowsMutedChordsOnTheNeck {
            app.launchEnvironment["PRACTICEKIT_UI_TEST_QUIZ"] = "muted-chords-on-the-neck"
        }
        if let scalesPassed {
            app.launchEnvironment["PRACTICEKIT_UI_TEST_SCALES"] = scalesPassed.rawValue
        }
        if let held {
            app.launchEnvironment["PRACTICEKIT_UI_TEST_HELD_AT_FULL_SPEED"] = held
        }
        if let stuckAt {
            app.launchEnvironment["PRACTICEKIT_UI_TEST_STUCK_AT"] = "\(stuckAt.song)@\(stuckAt.bpm)"
        }
        if !imports.isEmpty {
            app.launchEnvironment["PRACTICEKIT_UI_TEST_IMPORT"] = imports.joined(separator: ";")
        }
        app.launch()
        return app
    }
}
