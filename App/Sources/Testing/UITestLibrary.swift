#if DEBUG
    import AppKit
    import Audio
    import AudioEngine
    import ImageIO
    import Journal
    import Library
    import PracticeVocabulary
    import Theory
    import UniformTypeIdentifiers
    import Foundation

    /// A synthesized song library for UI tests, built by the app itself.
    ///
    /// The UI-test runner is sandboxed: anything it writes lives in its own
    /// container, and the app reading another app's container triggers a
    /// privacy prompt that blocks the window. So the runner only names the
    /// songs, `PRACTICEKIT_UI_TEST_LIBRARY="Song A;Song B|Song C"` (playable
    /// songs, then songs whose stems are missing), and the app writes short
    /// tones (never recorded music) into its own temporary folder. In this mode
    /// the player renders offline, so tests never need a sound device.
    enum UITestLibrary {
        static let variable = "PRACTICEKIT_UI_TEST_LIBRARY"
        /// The songs whose folders are in the Trash, unnoted
        /// (``trashUnnoted(_:in:)``).
        fileprivate static let trashedUnnoted = "PRACTICEKIT_UI_TEST_TRASHED_UNNOTED"

        /// Read once: the player's output asks at every read of the play
        /// position, thirty times a second, and a launch's environment
        /// doesn't change.
        static let isActive = ProcessInfo.processInfo.environment[variable] != nil

        /// Whether the test holds each read of the library until it lets
        /// the read go on (`PRACTICEKIT_UI_TEST_LIBRARY_READ=held`), as a
        /// slow or sleeping drive does.
        private static let readsAreHeld =
            ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_LIBRARY_READ"] == "held"
        /// Whether the test let the library's reads go on, from the File
        /// menu under UI test.
        @MainActor static var readsGoOn = false

        /// Waits, while the test holds the library's reads, until it lets
        /// them go on, or the read is given up for a later one.
        @MainActor
        static func holdReadIfAsked() async {
            guard readsAreHeld else { return }
            while !readsGoOn {
                do {
                    try await Task.sleep(for: .milliseconds(100))
                } catch {
                    // Given up for a later read, which waits in its turn.
                    return
                }
            }
        }

        /// Whether the test refuses the app the microphone.
        static var microphoneRefused: Bool {
            ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_MICROPHONE"] == "refused"
        }

        /// Whether the test's sound input is an interface with two inputs,
        /// so the guitar's input can be chosen.
        static var inputHasTwo: Bool {
            ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_MICROPHONE"] == "two-inputs"
        }

        /// Whether the test's microphone, allowed, can't start.
        static var inputFailsToStart: Bool {
            ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_MICROPHONE"] == "no-input"
        }

        /// Whether the Mac's sound devices change under Play's rig each
        /// time it starts again, after it played and stopped, as
        /// headphones or an interface plugged in do: the looper started
        /// with the rig then pauses on it.
        static var soundDevicesChangeAsPlayStartsAgain: Bool {
            ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_MICROPHONE"]
                == "devices-change"
        }

        /// Whether the test's library is on a drive with no Trash, as a
        /// network drive may be: a take's Delete asks, then deletes its
        /// recording for good.
        static var libraryHasNoTrash: Bool {
            ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_TRASH"] == "none"
        }

        /// Whether the test opens the first window against the screen's
        /// trailing edge, as a person may leave it, so a window growing
        /// there is seen staying on its screen.
        static var windowAtTrailingEdge: Bool {
            ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_WINDOW_AT"] == "trailing"
        }

        /// Whether the test asks for a quiz of chord boxes only.
        static var quizShowsChordBoxes: Bool {
            ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_QUIZ"] == "chord-boxes"
        }

        /// Whether the test asks for a quiz of chord shapes on the neck
        /// that leave a string unplayed, and nothing else.
        static var quizShowsMutedChordsOnTheNeck: Bool {
            ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_QUIZ"]
                == "muted-chords-on-the-neck"
        }

        /// What the tuner hears: the A string 8 cents sharp unless asked,
        /// in tune, or nothing, as from a guitar in another input.
        static var tunerHears: SynthesizedInput.Signal {
            switch ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_TUNER"] {
            case "in-tune": .aString(cents: 0)
            case "nothing": .silence
            default: .aString(cents: 8)
            }
        }

        /// Whether the tuner's input hears its own reference, though
        /// silent, for four seconds from each string clicked, as the Mac's
        /// microphone hears its speakers.
        static var tunerHearsItsReference: Bool {
            ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_REFERENCE"] == "heard"
        }

        /// Whether the test makes the sound output fail to start: a
        /// song's, what plays along on Play, and a scale's sound.
        static var soundUnavailable: Bool {
            ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_SOUND"] == "unavailable"
        }

        /// Whether the test makes the metronome's first player fail to
        /// reach the sound output, as with none connected as the app
        /// opens; one made again, by Try Again, reaches it.
        static var metronomeUnavailableAtFirst: Bool {
            ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_SOUND"]
                == "metronome-unavailable-at-first"
        }

        /// Whether the test makes every metronome player fail to reach the
        /// sound output, as with none connected: Try Again, ⌘K and the
        /// bar's No Click Sound are each refused.
        static var metronomeUnavailable: Bool {
            ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_SOUND"]
                == "metronome-unavailable"
        }

        /// Whether the test quit the app and opened it again: this launch
        /// keeps the library and settings the one before it left, as a
        /// person's relaunch does.
        static var isRelaunch: Bool {
            ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_RELAUNCH"] == "YES"
        }

        /// The requested library's folder, built once per launch so every
        /// window and Settings see the same songs; nil when not under UI test.
        static var folder: URL? { launch?.folder }

        /// This launch's library, and the lock it holds in it while it
        /// runs, so another launch's sweep (``sweepEarlierLaunches(in:now:)``)
        /// keeps it and all else this launch writes.
        private struct Launch: Sendable {
            let folder: URL
            let hold: LaunchLeftovers.Hold
        }

        private static let launch = make(from: ProcessInfo.processInfo.environment)

        /// How each launch's library folder is named, with the launch's
        /// name after: the one the test gives it (`PRACTICEKIT_UI_TEST_LAUNCH`),
        /// which its relaunch keeps.
        private static let libraryPrefix = "PracticeKitUITests-"

        private static func make(from environment: [String: String]) -> Launch? {
            guard let spec = environment[variable] else { return nil }
            let name = environment["PRACTICEKIT_UI_TEST_LAUNCH"] ?? UUID().uuidString
            let folder = FileManager.default.temporaryDirectory
                .appending(path: "\(libraryPrefix)\(name)", directoryHint: .isDirectory)
            let run = run(from: environment)
            // The library the first launch made, never the newest in the
            // temporary folder, which another run's launch may have made since.
            if isRelaunch { return Launch(folder: folder, hold: hold(in: folder, for: run)) }
            sweepEarlierLaunches(in: run)
            let parts = spec.split(separator: "|", omittingEmptySubsequences: false)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            // Held before the library fills, as another launch may sweep.
            let hold = hold(in: folder, for: run)
            makeAnotherRunsLibraryIfAsked(environment)
            UITestJournal.prepareIfAsked(inLibrary: folder, environment: environment)
            for song in names(parts.first) { write(song, in: folder) }
            // Replies kept to go on from that can't be read: no one may
            // open their folder.
            if environment["PRACTICEKIT_UI_TEST_REPLIES"] == "unreadable" {
                let replies = folder.appending(
                    path: ".practicekit/replies", directoryHint: .isDirectory)
                try? FileManager.default.createDirectory(
                    at: replies, withIntermediateDirectories: true)
                try? FileManager.default.setAttributes(
                    [.posixPermissions: 0], ofItemAtPath: replies.path(percentEncoded: false))
            }
            // A song whose folder can't be opened: no one may read it.
            if let locked = environment["PRACTICEKIT_UI_TEST_LOCKED_SONG"] {
                write(locked, in: folder)
                try? FileManager.default.setAttributes(
                    [.posixPermissions: 0],
                    ofItemAtPath: songFolder(locked, in: folder).path(percentEncoded: false))
            }
            // Songs the journal has no details for, as after a fresh start:
            // tracks and a mix named for the song, never known
            // (``know(in:)``), so Add Again offers to list them.
            for song in names(environment["PRACTICEKIT_UI_TEST_UNKNOWN_SONGS"]?[...]) {
                try? writeStems(in: stemsFolder(song, in: folder))
                let mixes = songFolder(song, in: folder).appending(path: "mixes")
                try? FileManager.default.createDirectory(
                    at: mixes, withIntermediateDirectories: true)
                try? Data().write(to: mixes.appending(path: "\(song) - guitar only.flac"))
            }
            trashUnnoted(names(environment[trashedUnnoted]?[...]), in: folder)
            for song in names(parts.dropFirst().first) {
                let mixes = songFolder(song, in: folder).appending(path: "mixes")
                try? FileManager.default.createDirectory(
                    at: mixes, withIntermediateDirectories: true)
                try? Data().write(to: mixes.appending(path: "\(song) - drums only.m4a"))
            }
            return Launch(folder: folder, hold: hold)
        }

        /// The run of the UI tests this launch is one of, by the token the
        /// run gives every app it launches (``UITestQuitSignal``): a launch
        /// given none, as `scripts/check-app-settles.sh` opens the app, is
        /// a run of its own.
        private static func run(from environment: [String: String]) -> LaunchLeftovers.Run {
            LaunchLeftovers.Run(
                token: environment[UITestQuitSignal.variable] ?? UUID().uuidString)
        }

        /// Holds the lock in `folder`, this launch's library, for as long
        /// as the launch runs. A launch that can't is refused, at once and
        /// saying why: run on without it, another run's sweep could take
        /// its library away mid-test, a failure far from its cause.
        private static func hold(
            in folder: URL, for run: LaunchLeftovers.Run
        ) -> LaunchLeftovers.Hold {
            do {
                return try LaunchLeftovers.hold(in: folder, for: run)
            } catch {
                preconditionFailure(
                    "UI test: the launch can't run without its library's lock. \(error)")
            }
        }

        /// A playable song for `song`, four seconds long, with what its name
        /// asks for; the journal keeps its title (``know(in:)``).
        private static func write(_ song: String, in folder: URL) {
            // A name with "Long" in it gets a 64-second song whose drums
            // are quiet, then loud, every 16 seconds: parts to suggest.
            try? writeStems(in: stemsFolder(song, in: folder), long: song.contains("Long"))
            // A name with "Tabbed" in it has a tab beside it: two parts,
            // four bars of quarter notes at 120, which the journal names
            // (``keepTab(of:id:in:)``).
            if song.contains("Tabbed") {
                Self.writeTab(of: song, in: songFolder(song, in: folder))
            }
            writeDamage(to: song, in: folder)
        }

        /// The tempo found in `song`, as its name asks: a name ending in a
        /// tempo ("Song 120") has it found already, as an import would
        /// have kept it. The drums pulse at 120 BPM, so 120 is theirs and
        /// 40 every third pulse: a slower tempo makes a longer bar.
        private static func foundTempo(of song: String) -> Double? {
            song.split(separator: " ").last.flatMap { Double($0) }
        }

        /// How far from A = 440 Hz `song` was recorded, as its name asks:
        /// one with "Detuned" in it 22 cents flat.
        private static func detuning(of song: String) -> Double? {
            song.contains("Detuned") ? -0.22 : nil
        }

        /// What is wrong with `song`, as its name asks: its tracks
        /// unreadable, out of line or silent, or its takes unsavable.
        private static func writeDamage(to song: String, in folder: URL) {
            // A name ending in "Unreadable" has its drums damaged, so its
            // separated tracks are there but can't be read.
            if song.hasSuffix("Unreadable") {
                try? Data("not audio".utf8).write(
                    to: stemsFolder(song, in: folder).appending(path: "drums.flac"))
            }
            // A name ending in "Mismatched" has drums a second long beside
            // four-second tracks: each reads, but they don't line up.
            if song.hasSuffix("Mismatched") {
                try? writeSilentDrums(seconds: 1, in: stemsFolder(song, in: folder))
            }
            // A name with "Beatless" in it has silent drums, so no beats
            // are found in it.
            if song.contains("Beatless") {
                try? writeSilentDrums(seconds: 4, in: stemsFolder(song, in: folder))
            }
            // A name ending in "Unsaved" can't keep a take: a file
            // stands where its takes folder would go.
            if song.hasSuffix("Unsaved") {
                try? Data().write(to: songFolder(song, in: folder).appending(path: "takes"))
            }
        }

        /// Another run's library, newer than this launch's, as a launch of
        /// another run of the UI tests makes in the temporary folder they
        /// share, when the test asks (`PRACTICEKIT_UI_TEST_ANOTHER_RUN`):
        /// the test runner can't write there itself, as it is sandboxed.
        private static func makeAnotherRunsLibraryIfAsked(_ environment: [String: String]) {
            guard environment["PRACTICEKIT_UI_TEST_ANOTHER_RUN"] == "YES" else { return }
            let library = FileManager.default.temporaryDirectory
                .appending(
                    path: "\(libraryPrefix)\(UUID().uuidString)", directoryHint: .isDirectory)
            try? FileManager.default.createDirectory(
                at: library, withIntermediateDirectories: false)
        }

        private static func names(_ list: Substring?) -> [String] {
            (list ?? "").split(separator: ";").map(String.init)
        }
    }

    extension UITestLibrary {
        /// Keeps the test's songs in `journal`, as their imports would
        /// have, but those it knows already, from the launch before a
        /// relaunch: each titled with its name, as an import titles a
        /// song; a name ending in "Tagged" by "The Fixtures", as a file
        /// from a store names its artist.
        @MainActor
        static func know(in journal: Journal) throws {
            let environment = ProcessInfo.processInfo.environment
            guard let spec = environment[variable] else { return }
            let parts = spec.split(separator: "|", omittingEmptySubsequences: false)
            let songs =
                names(parts.first) + names(parts.dropFirst().first)
                + [environment["PRACTICEKIT_UI_TEST_LOCKED_SONG"]].compactMap(\.self)
                + names(environment[trashedUnnoted]?[...])
            let known = try journal.songs(withIDs: Set(songs.map { SongID(sampleNamed: $0) }))
            for song in songs where known[SongID(sampleNamed: song)] == nil {
                let id = SongID(sampleNamed: song)
                try journal.begin(
                    FoundSong(
                        id: id, title: song,
                        artist: song.hasSuffix("Tagged") ? "The Fixtures" : nil,
                        recordingSeconds: song.contains("Long") ? 64 : 4,
                        recordingTuningSemitones: detuning(of: song), stemsID: id.uuid,
                        foundTempoBPM: foundTempo(of: song)))
                try journal.finish(id)
                try keepKey(of: song, id: id, in: journal)
                try keepTuning(of: song, id: id, in: journal)
                try keepSections(of: song, id: id, in: journal)
                try keepFoundChords(of: song, id: id, in: journal)
                try keepTab(of: song, id: id, in: journal)
            }
        }

        /// Keeps the chords found in `song` as its name asks: one ending
        /// in "Chorded" has had its chords found, G D C F three times and
        /// an end on G, two seconds each, F being the rock song's borrowed
        /// chord, and its key heard as G major (``keepKey(of:id:in:)``).
        /// Opening the song hears its tones again, as A, at a time a test
        /// can't know; on G at both ends and most often, it stays G major.
        @MainActor
        private static func keepFoundChords(
            of song: String, id: SongID, in journal: Journal
        )
            throws
        {
            guard song.hasSuffix("Chorded") else { return }
            let symbols = Array(repeating: ["G", "D", "C", "F"], count: 3).joined() + ["G"]
            let changes = symbols.enumerated().compactMap { index, symbol in
                Chord(symbol: symbol).map {
                    ChordTimeline.Change(time: Double(index) * 2, chord: $0)
                }
            }
            try journal.keepFoundChords(changes, of: id)
        }

        /// Keeps the sections of `song` its name asks for: one with "Parts"
        /// in it has a verse and a chorus marked, after its sections were
        /// found, as only a song opened before can have; opening it finds
        /// none beside them. One also ending in "Chorded" has them over its
        /// found chords (``keepFoundChords(of:id:in:)``): the verse to 6
        /// seconds, before the first F, and the chorus to 24, holding every
        /// F, so F is said to sound in the chorus. One with "Nested" in it
        /// also has a hard bar marked inside the chorus.
        @MainActor
        private static func keepSections(of song: String, id: SongID, in journal: Journal) throws {
            guard song.contains("Parts") else { return }
            let chorusStart: Double = song.hasSuffix("Chorded") ? 6 : 2
            let chorusEnd: Double = song.hasSuffix("Chorded") ? 24 : 4
            let inside =
                song.contains("Nested")
                ? [SongSection(name: "Hard bar", start: chorusStart + 0.5, end: chorusEnd - 0.5)]
                : []
            // None found, so no bar is measured.
            try journal.keepFoundSections([], of: id, barSeconds: { _ in 0 })
            try journal.setSections(
                SongSections(
                    [
                        SongSection(name: "Verse", start: 0, end: chorusStart),
                        SongSection(name: "Chorus", start: chorusStart, end: chorusEnd),
                    ] + inside), of: id)
        }

        /// Keeps how `person`, the person practicing, set up the test's
        /// songs in the player, as each name asks: one with "Shifted" in it
        /// has its Key up 2 frets, and one with "Slowed" in it its speed
        /// at 75% (its tuning: ``keepTuning(of:id:in:)``). The people are
        /// made after the songs, so this comes once they are, and not on a
        /// relaunch, which keeps what the first launch kept; `person` is
        /// read only for such a song, as reading the people makes them.
        @MainActor
        static func keepSetups(
            in journal: Journal, for person: @autoclosure () -> Person?
        ) throws {
            guard !isRelaunch, let spec = ProcessInfo.processInfo.environment[variable] else {
                return
            }
            let parts = spec.split(separator: "|", omittingEmptySubsequences: false)
            let songs = names(parts.first).filter {
                $0.contains("Shifted") || $0.contains("Slowed")
            }
            guard !songs.isEmpty, let person = person() else { return }
            for song in songs {
                var settings = SongSettings()
                if song.contains("Shifted") { settings.keyShift = KeyShift(semitones: 2) }
                if song.contains("Slowed") { settings.speed = 0.75 }
                try journal.setSongSettings(
                    settings, of: SongID(sampleNamed: song), for: person, at: .now)
            }
        }

        /// Keeps how `song` was recorded as its name asks, as a person
        /// would have said in its Tuning sheet.
        @MainActor
        private static func keepTuning(of song: String, id: SongID, in journal: Journal) throws {
            // A name with "Dropped" in it was recorded in Drop D, and one
            // with "Flat" in it in E♭ standard, a half step down.
            if song.contains("Dropped") {
                try journal.setTuning(SongTuning(tuning: .dropD), ofSong: id)
            }
            if song.contains("Flat") {
                try journal.setTuning(SongTuning(tuning: .halfStepDown), ofSong: id)
            }
        }

        /// Keeps the key of `song` as its name asks, as the player and
        /// the person would have: one ending in "Chorded" heard as G
        /// major, with its chords found (``keepFoundChords(of:id:in:)``); one
        /// with "Keyed" in it chosen as G Mixolydian.
        @MainActor
        private static func keepKey(of song: String, id: SongID, in journal: Journal) throws {
            if song.hasSuffix("Chorded") {
                try journal.keepHeardKey(ModalScale(home: PitchClass(7), mode: .ionian), ofSong: id)
            }
            if song.contains("Keyed") {
                try journal.chooseKey(
                    ModalScale(home: PitchClass(7), mode: .mixolydian), ofSong: id)
            }
        }

        /// Gives each song whose name ends in "Unplayable" two takes of the
        /// person practicing's that can't be played, kept in `journal`: one
        /// whose sound was damaged, recorded first, and one whose sound is
        /// missing. `person` is read only for such a song. A take is its
        /// person's, and the people are made after the library's folder,
        /// so the journal's opening keeps them, on the first launch.
        @MainActor
        static func keepUnplayableTakes(
            in journal: Journal, for person: @autoclosure () -> Person?
        ) throws {
            guard let folder, !isRelaunch,
                let spec = ProcessInfo.processInfo.environment[variable]
            else { return }
            let playable = spec.split(separator: "|", omittingEmptySubsequences: false).first
            let songs = names(playable).filter { $0.hasSuffix("Unplayable") }
            guard !songs.isEmpty, let person = person() else { return }
            for song in songs {
                let songFolder = Self.songFolder(song, in: folder)
                let damaged = try TakeFiles.save(
                    Take(samples: [Float](repeating: 0, count: 4_410), sourceStart: 0, speed: 1),
                    recordedBy: person.id, at: .now.addingTimeInterval(-60), in: songFolder,
                    sampleRate: 44_100)
                try Data("not a sound".utf8).write(
                    to: TakeFiles.sound(of: damaged.id, recordedBy: person.id, in: songFolder))
                let missing = TakeFacts(sourceStartStemFrame: 0, speed: 1, recordedAt: .now)
                for take in [damaged, missing] {
                    try journal.addTake(take, of: SongID(sampleNamed: song), recordedBy: person)
                }
            }
        }

        /// A two-part, four-bar MusicXML tab beside the song `song`, in its
        /// folder `folder`, named for the tab the journal keeps
        /// (``sampleTab(of:)``).
        private static func writeTab(of song: String, in folder: URL) {
            func part(_ id: String, frets: [Int]) -> String {
                let bars = (1...4).map { number in
                    let notes = frets.map { fret in
                        "<note><duration>1</duration><notations><technical><string>6</string>"
                            + "<fret>\(fret + number)</fret></technical></notations></note>"
                    }
                    return "<measure number=\"\(number)\">"
                        + (number == 1 ? "<attributes><divisions>1</divisions></attributes>" : "")
                        + notes.joined() + "</measure>"
                }
                return "<part id=\"\(id)\">" + bars.joined() + "</part>"
            }
            let score =
                "<score-partwise><part-list><score-part id=\"P1\"><part-name>Rhythm</part-name>"
                + "</score-part><score-part id=\"P2\"><part-name>Lead</part-name></score-part>"
                + "</part-list>" + part("P1", frets: [0, 0, 0, 0])
                + part("P2", frets: [5, 7, 5, 7]) + "</score-partwise>"
            let tab = sampleTab(of: song)
            try? Data(score.utf8).write(
                to: folder.appending(path: "tab-\(tab.id.uuidString).musicxml"))
        }

        /// The tab of the sample song `song`, bar 1 at the start: named for
        /// the song's ID, the same at every launch.
        private static func sampleTab(of song: String) -> AdoptedTab {
            AdoptedTab(id: SongID(sampleNamed: song).uuid)
        }

        /// Keeps the tab of `song` its name asks for: one with "Tabbed" in
        /// it has the tab written beside it (``writeTab(of:in:)``).
        @MainActor
        private static func keepTab(of song: String, id: SongID, in journal: Journal) throws {
            guard song.contains("Tabbed") else { return }
            try journal.setTab(sampleTab(of: song), ofSong: id)
        }
    }

    extension UITestLibrary {
        /// The folder of the sample song `song` in the library `folder`,
        /// named for its ID, the same at every launch.
        static func songFolder(_ song: String, in folder: URL) -> URL {
            SongFolder.folder(
                of: SongID(sampleNamed: song), in: LibraryLocation(folder: folder))
        }

        /// The sample song `song`'s tracks in the library `folder`.
        private static func stemsFolder(_ song: String, in folder: URL) -> URL {
            SongFolder.stems(SongID(sampleNamed: song).uuid, in: songFolder(song, in: folder))
        }
    }

    extension UITestLibrary {
        /// Four tones in `folder`, drums, bass, other and vocals, four
        /// seconds long, or 64 when `long`, the drums pulsing at 120 BPM,
        /// in FLAC as an import writes them (``writeTrack(_:to:)``).
        private static func writeStems(in folder: URL, long: Bool = false) throws {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let sampleRate = long ? 22_050.0 : 44_100.0
            let frames = Int(Double(long ? 64 : 4) * sampleRate)
            for (index, stem) in ["drums", "bass", "other", "vocals"].enumerated() {
                let frequency = 220.0 * Double(index + 1)
                let tone = (0..<frames).map { frame in
                    let seconds = Double(frame) / sampleRate
                    let quiet = long && stem == "drums" && Int(seconds / 16) % 2 == 0
                    // The drums pulse at 120 BPM (a tone that dies away on
                    // each beat), so the beat tracker has beats to find.
                    let pulse =
                        stem == "drums"
                        ? exp(-seconds.truncatingRemainder(dividingBy: 0.5) / 0.05) : 1
                    return Float((quiet ? 0.01 : 0.2) * pulse * sin(2 * .pi * frequency * seconds))
                }
                try writeTrack(
                    AudioSamples(channels: [tone, tone], sampleRate: sampleRate),
                    to: folder.appending(path: "\(stem).flac"))
            }
        }

        /// `seconds` of silent drums in `folder`, over the drums there.
        private static func writeSilentDrums(seconds: Int, in folder: URL) throws {
            let silence = [Float](repeating: 0, count: seconds * 44_100)
            try writeTrack(
                AudioSamples(channels: [silence, silence], sampleRate: 44_100),
                to: folder.appending(path: "drums.flac"))
        }

        /// `audio` as a stem's FLAC at `file`, as an import writes one:
        /// tagged with the gain it was stored at, none, as the tones need
        /// no headroom.
        private static func writeTrack(_ audio: AudioSamples, to file: URL) throws {
            try AudioFile.write(audio, to: file, as: .flac)
            try StemFiles.tag(file, storedAt: Decibels(0))
        }
    }

    extension UITestLibrary {
        /// A picture, an orange square, as Choose Artwork…'s panel would
        /// give one: written in a hidden folder of the test's library,
        /// which lists no songs from it.
        static func writeArtworkPicture() throws -> URL {
            let file = try chosenFolder().appending(path: "Poster.png")
            let side = 64
            guard
                let context = CGContext(
                    data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
            else { throw CocoaError(.fileWriteUnknown) }
            context.setFillColor(red: 1, green: 0.5, blue: 0, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: side, height: side))
            guard let image = context.makeImage(),
                let destination = CGImageDestinationCreateWithURL(
                    file as CFURL, UTType.png.identifier as CFString, 1, nil)
            else { throw CocoaError(.fileWriteUnknown) }
            CGImageDestinationAddImage(destination, image, nil)
            guard CGImageDestinationFinalize(destination) else {
                throw CocoaError(.fileWriteUnknown)
            }
            return file
        }

        /// A second of a tone as a song file without artwork, "No
        /// Artwork.flac", beside ``writeArtworkPicture()``'s.
        static func writeSongFileWithoutArtwork() throws -> URL {
            let file = try chosenFolder().appending(path: "No Artwork.flac")
            let tone = (0..<44_100).map { Float(0.2 * sin(2 * .pi * 220 * Double($0) / 44_100)) }
            try AudioFile.write(
                AudioSamples(channels: [tone, tone], sampleRate: 44_100), to: file, as: .flac)
            return file
        }

        /// The hidden folder of the test's library the files chosen in
        /// its stead are written in.
        private static func chosenFolder() throws -> URL {
            guard let folder else { throw CocoaError(.fileNoSuchFile) }
            let chosen = folder.appending(path: ".Chosen", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: chosen, withIntermediateDirectories: true)
            return chosen
        }
    }

    extension UITestLibrary {
        /// Where what the app moves to the Trash goes under UI test, and
        /// returns where it went (``AppTrash``): a hidden folder of the
        /// test's library, which the library lists no songs from and is
        /// swept away with it, never the Mac's own Trash.
        @Sendable
        static func trash(_ item: URL) throws -> URL {
            guard let folder else { throw CocoaError(.fileNoSuchFile) }
            let trash = trashFolder(in: folder)
            try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
            let moved = trash.appending(path: "\(UUID().uuidString) \(item.lastPathComponent)")
            try FileManager.default.moveItem(at: item, to: moved)
            return moved
        }

        /// Whether `item` is in the test's Trash (``trash(_:)``).
        @Sendable
        static func trashHolds(_ item: URL) -> Bool {
            guard let folder else { return false }
            return item.resolvingSymlinksInPath().pathComponents
                .starts(with: trashFolder(in: folder).resolvingSymlinksInPath().pathComponents)
        }

        /// The folders of `songs` the test's Trash holds, by song
        /// (``AppTrash/songFolders(of:)``), undated, as on a disk that
        /// keeps no date of a move: the test's went there as the app
        /// opened, which a date would say as just now, as a move noted.
        @concurrent
        static func songFoldersInTrash(_ songs: Set<SongID>) async -> [SongID: SongFolderInTrash] {
            guard let folder else { return [:] }
            return SongFolder.folders(of: songs, inTrash: trashFolder(in: folder)).mapValues {
                SongFolderInTrash(folder: $0.folder, movedThereAt: nil)
            }
        }

        /// The test's Trash in its library `folder` (``trash(_:)``).
        private static func trashFolder(in folder: URL) -> URL {
            folder.appending(path: ".Trash", directoryHint: .isDirectory)
        }

        /// Moves the sample song `song`'s folder to the test's Trash, as
        /// Finder would, behind the app's back: nothing is noted, and no
        /// window hears of it until it reads the library again.
        static func moveToTheTrashInFinder(_ song: String) throws {
            guard let folder else { throw CocoaError(.fileNoSuchFile) }
            let trash = trashFolder(in: folder)
            try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
            try FileManager.default.moveItem(
                at: songFolder(song, in: folder),
                to: trash.appending(path: SongID(sampleNamed: song).folderName))
        }

        /// Moves the folders of the songs the test names
        /// (`PRACTICEKIT_UI_TEST_TRASHED_UNNOTED`) to the test's Trash in
        /// its library `folder`, with no note in the journal, which knows
        /// them ready (``know(in:)``): as a crash between a move to the
        /// Trash and its note leaves them. Each keeps its name there, as
        /// in the Mac's Trash, where ``trash(_:)`` adds to the name.
        fileprivate static func trashUnnoted(_ songs: [String], in folder: URL) {
            let trash = trashFolder(in: folder)
            try? FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
            for song in songs {
                write(song, in: folder)
                try? FileManager.default.moveItem(
                    at: songFolder(song, in: folder),
                    to: trash.appending(path: SongID(sampleNamed: song).folderName))
            }
        }
    }

    extension UITestLibrary {
        /// What every UI-test launch writes to the temporary folder: its
        /// library, imports, model and review reports.
        fileprivate static let prefixes = ["PracticeKitUITest", "UITestReview-"]

        /// Removes what earlier launches left in the temporary folder. Each
        /// launch wrote a library of about 45 MB and nothing removed it, so
        /// a day of UI tests filled the disk (3,439 of them, 2026-12-04).
        /// Only items from before this launch of `run` go, so this launch's
        /// own are never touched, and none a launch still running uses, by
        /// the lock it holds in its library; scripts/check-ui-test-leftovers.sh
        /// checks it after every UI test run.
        static func sweepEarlierLaunches(in run: LaunchLeftovers.Run, now: Date = .now) {
            LaunchLeftovers(in: FileManager.default.temporaryDirectory, prefixes: prefixes)
                .sweep(launchedAt: NSRunningApplication.current.launchDate ?? now, in: run)
        }
    }
#endif
