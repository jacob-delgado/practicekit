import XCTest

/// Names the songs the app should synthesize for a UI test (the app builds
/// them itself; see `UITestLibrary` in the app target for why).
struct FixtureLibrary {
    /// The library's songs: four seconds each, or 64 with "Long" in the
    /// name. Other words in a name ask for more (`UITestLibrary`).
    let songs: [String]
    var songsWithoutStems: [String] = []
    /// People added after the first, in order, each a student, as the
    /// person menu's Add adds them: the last practices. The flows keep
    /// tests of their own: adding in Settings
    /// (`PeopleUITests.testAPersonAddedInSettingsIsInAnOpenWindowsMenu`)
    /// and from the person menu
    /// (`WhoIsPracticingUITests.testTheMenuBarChoosesSomeoneAndWaitsForTheirSession`).
    var people: [String] = []
    /// Songs the app writes and queues for import at launch: "Name" a
    /// two-second tone, "Name+4" one as long as a fixture song,
    /// "Name+4#cover" that as an M4A whose tags hold a cover, and
    /// "Notes.pdf" a file that isn't a song.
    var imports: [String] = []
    /// What importing waits on until it is stopped, if anything.
    var importHolds: ImportHold?
    /// Whether each read of the library waits until the test lets it go
    /// on (File › Let the Library Be Read), as a slow drive's does.
    var libraryReadHeld = false
    /// What of an export is held, if anything, as the app's UI-test hook
    /// reads it.
    var heldExport: HeldExport?
    /// Whether the app opens on the tuner, as it does for people; most tests
    /// start past it.
    var opensOnTuner = false
    /// What the tuner hears.
    var tunerHears = TunerHears.aStringSharp
    /// Whether the tuner hears its own reference, though silent, for four
    /// seconds from each string clicked, as the Mac's microphone hears
    /// its speakers.
    var tunerHearsItsReference = false
    /// Whether each person is asked about online lookups on first use, as
    /// people are; most tests start past it.
    var asksAboutOnlineLookups = false
    /// What looking lyrics up answers, in place of LRCLIB: tests never go
    /// online.
    var lookedUpLyrics: String?
    /// What every lookup after the first answers, if not the same.
    var laterLookedUpLyrics: String?
    /// The screen to lay windows out for. Windows open at 90% of it, and
    /// never below the main window's minimum (760 by 560), so a small
    /// screen gives the smallest window a 13-inch laptop could show.
    var screen = "1024x743"
    /// The screen for a window as wide as CI's 1024-by-768 display
    /// allows, 1024 points, so a run on a bigger display lays the bar out
    /// as CI does: a wider screen opens the window at 1200 here and 1024
    /// there, and a bar that fit only here passed here and failed there.
    static let screenAsWideAsCIs = "1138x826"
    /// Whether the first window opens against the screen's trailing edge,
    /// in place of where the Mac places it.
    var windowAtTrailingEdge = false
    /// Whether a helper window takes key over each field as it begins
    /// typing, as AutoFill's suggestions do now and then, passing the keys
    /// on to the field (`UITestFieldHelper`).
    var helperTakesKeyOverFields = false
    /// The click's tempo, as a person sets it, if not 100 BPM. Its
    /// Faster and Slower keep a test of their own
    /// (`ClickUITests.testFasterSlowerAndTheMetronomeWindow`).
    var clickBPM: Int?
    /// How the journal starts, if not as a new one.
    var journal: JournalSetUp?
    /// Whether the Journal's month read takes a second a part, so keys
    /// typed land while one is under way.
    var journalReadsSlowly = false
    /// A song in the library whose folder the app may not open, if any.
    var lockedSong: String?
    /// Songs in the library the journal has no details for, as after a
    /// fresh start: their tracks, and a mix named for each.
    var songsWithoutDetails: [String] = []
    /// Songs whose folders are in the Trash with no note of it in the
    /// journal, which knows them as listed: as a crash between a move to
    /// the Trash and its note leaves them.
    var songsTrashedUnnoted: [String] = []
    /// Whether the replies sent from this library, kept to go on from,
    /// can't be read: no one may open their folder.
    var repliesUnreadable = false
    /// Whether the first reply sent goes where it can't be saved, in
    /// place of the place its panel asks for.
    var replySaveFails = false
    /// Whether a report's takes, played in review, can't be read, as from
    /// a report still copying.
    var takesUnreadable = false
    /// Whether the library is on a drive with no Trash, as a network
    /// drive may be: a take's Delete asks, then deletes it for good.
    var hasNoTrash = false
    /// A song a reviewer's reply, taken in, suggests is Able to Play,
    /// waiting on Today for an answer, if any.
    var suggestedAbleToPlay: String?
    /// The versions of PracticeKit this week's report is written by when
    /// the test reviews it, one each time, in turn; then by this one.
    var reviewedAs: [ReportVersion] = []
    /// Whether the app is refused the microphone, as System Settings'
    /// Privacy pane can refuse it.
    var microphoneRefused = false
    /// Whether the microphone, allowed, can't start, as when its device
    /// is gone.
    var inputFailsToStart = false
    /// Whether the sound input is an audio interface with two inputs, so
    /// the guitar's input can be chosen.
    var inputHasTwo = false
    /// Whether the Mac's sound devices change under Play's rig each time
    /// it starts again, after it played and stopped, as headphones or an
    /// audio interface plugged in do.
    var soundDevicesChangeAsPlayStartsAgain = false
    /// Whether the sound output can't start, as when the chosen output
    /// device is gone: a song's player, what plays along on Play, and a
    /// scale's sound.
    var soundUnavailable = false
    /// Whether the metronome's first player can't reach the sound output,
    /// as when none is connected as the app opens; one made again can.
    var metronomeUnavailableAtFirst = false
    /// Whether no metronome player can reach the sound output, the first
    /// or one made again, as with none connected.
    var metronomeUnavailable = false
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
    /// A song held yesterday at `bpm`, 5 clean in a row, under its full
    /// speed, if any: where it was left off.
    var heldUnderFullSpeed: (song: String, bpm: Int)?
    /// A song played on each of the six days before the test, clean but
    /// never faster than `bpm`, if any: stuck at that tempo.
    var stuckAt: (song: String, bpm: Int)?
    /// A song learned a week before the test, whose review the day before
    /// stopped, if any: one more stop makes it fading.
    var reviewStopped: String?
    /// A song played on five days two weeks before the test and on the
    /// two days before it, if any: enough days to compare.
    var comparable: String?
    /// How many days before the test hold a session with a note, if any:
    /// a day's notes are offered in the report sheet one switch a day.
    var notedDays: Int?
    /// Whether a line of text too faint to read shows under the columns,
    /// and another in the bottom bar, for the test that the audit fails
    /// both (`UITestFaintText`).
    var showsFaintText = false
    /// Whether a line under the columns counts the bodies of the window,
    /// the player and the bar built, and the waveform's peaks drawn
    /// (`UITestBodyRuns`).
    var countsBodyRuns = false
    /// Whether another run of the UI tests launches as this one does,
    /// making a library of its own in the temporary folder they share,
    /// newer than this launch's.
    var anotherRunLaunches = false

    /// What the tuner hears, as the app's UI-test hook reads it.
    enum TunerHears: String {
        /// The A string, 8 cents sharp.
        case aStringSharp = "sharp"
        /// The A string in tune.
        case aStringInTune = "in-tune"
        /// Nothing, as from a guitar in another input.
        case nothing
    }

    /// What of an export is held, as the app's UI-test hook reads it.
    enum HeldExport: String {
        /// The first song's mix in hand, until Stop, then eight seconds
        /// more, so a test reads the export running, then stopping. The
        /// export is the app's own; nothing is written.
        case export = "held"
        /// A copy of many songs' mixes, its sheet open on it running from
        /// launch, with nothing copied: for Quit to meet.
        case copy = "copying"
        /// The same copy still listing the songs' mixes, before its first
        /// count.
        case copyUncounted = "copying-uncounted"
    }

    /// What importing waits on, as the app's UI-test hook reads it.
    enum ImportHold: String {
        /// Each song's separation, so the songs after it wait their turn.
        case separation
        /// Each song's separation takes about six seconds.
        case slowSeparation = "separation-slow"
        /// Each song's separation, which takes a minute to stop.
        case slowToStop = "separation-slow-to-stop"
        /// Tracks an earlier build of the app set aside as it separated a
        /// song again, for the window to put in the Trash as it opens.
        case tracksSetAside = "tracks-set-aside"
        /// The same tracks, left once the window's opening sweep is done,
        /// and then a disk mounting, as the library's drive coming back.
        case tracksSetAsideAsADiskMounts = "tracks-set-aside-as-a-disk-mounts"
        /// The separator, which won't start the first time it is loaded.
        case separatorWontStartOnce = "separator-wont-start-once"
        /// The separation model's download, which runs as the app opens.
        case modelDownload = "model-download"
        /// The separation model, missing as the app opens: songs wait for
        /// it until the person downloads it.
        case modelMissing = "model-missing"
        /// The separation model, missing as the app opens, and its
        /// download failing, as with no connection.
        case modelDownloadFails = "model-download-fails"
        /// Each song's vocals track, damaged once the song is imported,
        /// so its instruments' preview can't read it.
        case stemUnreadable = "stem-unreadable"
        /// A folder where each song in the library saves its cover, so a
        /// cover saved with new tracks can't be written; taken away once
        /// the tracks are in without it.
        case coverInTheWay = "cover-in-the-way"
        /// The same folder, and the cover taken out of the song's file
        /// once its tracks are in, so Save Artwork Again finds none.
        case coverInTheWayThenGone = "cover-in-the-way-then-gone"
    }

    /// Which version of PracticeKit wrote a report, as the app's UI-test
    /// hook writes it.
    enum ReportVersion: String {
        /// An earlier one, whose reports this one no longer reads.
        case older
        /// A later one, whose reports this one can't read yet.
        case newer
    }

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
                + (playedAloneYesterday ? "@alone" : "")
        }
        return heldUnderFullSpeed.map { "\($0.song)@\($0.bpm)" }
    }

    /// What the app's UI-test hooks read as it launches, by variable: only
    /// what this library asks for.
    private var environment: [String: String] {
        let asked: [String: String?] = [
            // Lay windows out for CI's 1024 by 768 screen on any display,
            // so a layout that overflows there fails here too.
            "PRACTICEKIT_UI_TEST_SCREEN": screen,
            "PRACTICEKIT_UI_TEST_WINDOW_AT": windowAtTrailingEdge ? "trailing" : nil,
            "PRACTICEKIT_UI_TEST_LIBRARY": songs.joined(separator: ";") + "|"
                + songsWithoutStems.joined(separator: ";"),
            "PRACTICEKIT_UI_TEST_PEOPLE": people.isEmpty ? nil : people.joined(separator: ";"),
            "PRACTICEKIT_UI_TEST_CLICK_BPM": clickBPM.map(String.init),
            "PRACTICEKIT_UI_TEST_FIELD_HELPER": helperTakesKeyOverFields ? "takes-key" : nil,
            "PRACTICEKIT_UI_TEST_LYRICS": lookedUpLyrics,
            "PRACTICEKIT_UI_TEST_LATER_LYRICS": laterLookedUpLyrics,
            "PRACTICEKIT_UI_TEST_JOURNAL": journal?.rawValue,
            "PRACTICEKIT_UI_TEST_JOURNAL_READS": journalReadsSlowly ? "slow" : nil,
            "PRACTICEKIT_UI_TEST_LOCKED_SONG": lockedSong,
            "PRACTICEKIT_UI_TEST_UNKNOWN_SONGS": songsWithoutDetails.isEmpty
                ? nil : songsWithoutDetails.joined(separator: ";"),
            "PRACTICEKIT_UI_TEST_TRASHED_UNNOTED": songsTrashedUnnoted.isEmpty
                ? nil : songsTrashedUnnoted.joined(separator: ";"),
            "PRACTICEKIT_UI_TEST_REPLIES": repliesUnreadable ? "unreadable" : nil,
            "PRACTICEKIT_UI_TEST_REPLY_SAVE": replySaveFails ? "fails" : nil,
            "PRACTICEKIT_UI_TEST_TAKES": takesUnreadable ? "unreadable" : nil,
            "PRACTICEKIT_UI_TEST_TRASH": hasNoTrash ? "none" : nil,
            "PRACTICEKIT_UI_TEST_SUGGESTED_ABLE_TO_PLAY": suggestedAbleToPlay,
            "PRACTICEKIT_UI_TEST_REVIEWED_AS": reviewedAs.isEmpty
                ? nil : reviewedAs.map(\.rawValue).joined(separator: ";"),
            "PRACTICEKIT_UI_TEST_MICROPHONE": microphone,
            "PRACTICEKIT_UI_TEST_SOUND": sound,
            "PRACTICEKIT_UI_TEST_TUNER": tunerHears.rawValue,
            "PRACTICEKIT_UI_TEST_REFERENCE": tunerHearsItsReference ? "heard" : nil,
            "PRACTICEKIT_UI_TEST_QUIZ": quiz,
            "PRACTICEKIT_UI_TEST_SCALES": scalesPassed?.rawValue,
            "PRACTICEKIT_UI_TEST_HELD_AT_FULL_SPEED": held,
            "PRACTICEKIT_UI_TEST_STUCK_AT": stuckAt.map { "\($0.song)@\($0.bpm)" },
            "PRACTICEKIT_UI_TEST_REVIEW_STOPPED": reviewStopped,
            "PRACTICEKIT_UI_TEST_COMPARABLE": comparable,
            "PRACTICEKIT_UI_TEST_NOTED_DAYS": notedDays.map(String.init),
            "PRACTICEKIT_UI_TEST_IMPORT": imports.isEmpty ? nil : imports.joined(separator: ";"),
            "PRACTICEKIT_UI_TEST_IMPORT_HOLDS": importHolds?.rawValue,
            "PRACTICEKIT_UI_TEST_LIBRARY_READ": libraryReadHeld ? "held" : nil,
            "PRACTICEKIT_UI_TEST_EXPORT": heldExport?.rawValue,
            "PRACTICEKIT_UI_TEST_FAINT_TEXT": showsFaintText ? "YES" : nil,
            "PRACTICEKIT_UI_TEST_BODY_RUNS": countsBodyRuns ? "YES" : nil,
            "PRACTICEKIT_UI_TEST_ANOTHER_RUN": anotherRunLaunches ? "YES" : nil,
            UITestQuitSignal.variable: UITestQuitSignal.runToken,
        ]
        return asked.compactMapValues { $0 }
    }

    /// Launches the app with this library instead of ~/Music/PracticeKit,
    /// and the token it quits itself by as the test ends: every UI test
    /// launches through here (App/CLAUDE.md, *UI tests*).
    @MainActor
    func launch(_ app: XCUIApplication = XCUIApplication()) -> XCUIApplication {
        // Never restore windows saved by an earlier test's launch: the app
        // ends without AppKit saving them (it exits itself as a test ends,
        // or XCTest ends it), and macOS may then restore it with no window.
        app.launchArguments += ["-ApplePersistenceIgnoreState", "YES"]
        // CI's runners always show scroll bars: a layout that fits only without them fails there.
        app.launchArguments += ["-AppleShowScrollBars", "Always"]
        app.launchArguments += UITestLook.launchArguments
        app.launchArguments += ["-opensOnTuner", opensOnTuner ? "YES" : "NO"]
        app.launchArguments += [
            "-asksAboutOnlineLookups", asksAboutOnlineLookups ? "YES" : "NO",
        ]
        app.launchEnvironment.merge(environment) { _, asked in asked }
        // Names the library's folder, which a relaunch opens again.
        app.launchEnvironment["PRACTICEKIT_UI_TEST_LAUNCH"] = UUID().uuidString
        app.launch()
        return app
    }

    /// What the sound output does, if the test asks: refuses every player,
    /// or the metronome's first, or every metronome's.
    private var sound: String? {
        if soundUnavailable { return "unavailable" }
        if metronomeUnavailableAtFirst { return "metronome-unavailable-at-first" }
        return metronomeUnavailable ? "metronome-unavailable" : nil
    }

    /// What the microphone does, if the test asks: refused, failing to
    /// start, its devices changing, or two inputs to choose from.
    private var microphone: String? {
        if microphoneRefused { return "refused" }
        if inputFailsToStart { return "no-input" }
        if soundDevicesChangeAsPlayStartsAgain { return "devices-change" }
        return inputHasTwo ? "two-inputs" : nil
    }

    /// The quiz asked for, if one is: chord shapes on the neck with a
    /// string unplayed over chord boxes, when both are.
    private var quiz: String? {
        if quizShowsMutedChordsOnTheNeck { return "muted-chords-on-the-neck" }
        return quizShowsChordBoxes ? "chord-boxes" : nil
    }
}

extension XCUIApplication {
    /// Quits the app and opens it again on the library and settings the
    /// launch before left, as a person relaunching it would: the same
    /// people, and what they chose. The library is the one the first
    /// launch named (`PRACTICEKIT_UI_TEST_LAUNCH`), never the newest in
    /// the temporary folder, which another run's launch may have made.
    @MainActor
    func relaunch() {
        terminate()
        launchEnvironment["PRACTICEKIT_UI_TEST_RELAUNCH"] = "YES"
        launch()
    }
}

/// How a test's journal starts (`PRACTICEKIT_UI_TEST_JOURNAL`).
enum JournalSetUp: String {
    /// It can't be opened: a file stands where its folder would go.
    case wontOpen = "unopenable"
    /// The launch's first save fails, as on a full disk, closing the
    /// journal until Try Again.
    case saveFails = "save-fails"
    /// The first note of a song moved to the Trash is refused as invalid,
    /// the journal carrying on.
    case trashNoteRefused = "trash-note-refused"
    /// The first status set of a song is refused as invalid, the journal
    /// carrying on.
    case statusRefused = "status-refused"
    /// The first new title of a song is refused as invalid, the journal
    /// carrying on.
    case renameRefused = "rename-refused"
    /// The first Undo of I Know This One is refused as invalid, the
    /// journal carrying on.
    case scaleUndoRefused = "scale-undo-refused"
    /// The practice history can't be read for the first reply taken in,
    /// as a read that fails once; Try Again's read goes through.
    case replyReadFails = "reply-read-fails"
    /// Every reply taken in is refused as invalid, as the store would
    /// refuse it again, the journal carrying on.
    case replyRefused = "reply-refused"
    /// The save of the first reply taken in fails, as on a full disk,
    /// closing the journal until the window's Try Again.
    case replyClosesTheJournal = "reply-closes-the-journal"
    /// It was kept in an earlier version, which the launch sets aside.
    case earlierVersion = "earlier-version"
    /// The library keeps a journal of its own, as builds before kept it.
    case keptInLibrary = "kept-in-library"
    /// The practice history of the person practicing is out of date, as
    /// an earlier build's would be: its first update fails, and the next
    /// waits at each turn until File › Let the Practice History Update.
    case practiceHistoryOutOfDate = "practice-history-out-of-date"
    /// The practice history of the person practicing is out of date, and
    /// its update waits at each turn until File › Let the Practice
    /// History Update; a read fails once at launch, its Try Again working.
    case practiceHistoryOutOfDateReadFails = "practice-history-out-of-date-read-fails"
}
