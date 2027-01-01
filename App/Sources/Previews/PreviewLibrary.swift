import Audio
import AudioEngine
import Foundation
import Journal
import Library
import Practice
import PracticeVocabulary

/// Sample data for previews: a journal kept in memory and songs that are
/// only values, so a preview needs no library on disk, network or sound.
@MainActor
struct PreviewLibrary {
    /// Where a failed save or read in a preview is said.
    let problems = LibraryProblems()
    /// The journal, kept in memory.
    let journal: Journal
    /// The person practicing; nil if they or their practice couldn't be
    /// written, which ``problems`` says.
    let person: Person?

    /// A journal with one student who has practiced nothing yet.
    static func empty() -> PreviewLibrary {
        PreviewLibrary { _, _ in }
    }

    /// A journal with three weeks of practice: sessions with reps at rising
    /// tempos, chord-change minutes, and the songs' statuses.
    static func practiced() -> PreviewLibrary {
        PreviewLibrary { journal, person in
            try PreviewHistory(journal: journal, person: person, fullSpeeds: [:]).record()
        }
    }

    /// The same three weeks, played as if `song`'s full speed were `bpm`:
    /// each run at the tempo it was, `bpm` the song's full speed in the
    /// journal, as a page showing it says.
    static func practiced(asIf song: Song, wereAt bpm: Double) -> PreviewLibrary {
        PreviewLibrary { journal, person in
            try journal.confirmTempo(bpm, ofSong: song.id)
            try PreviewHistory(journal: journal, person: person, fullSpeeds: [song.id: bpm])
                .record()
        }
    }

    private init(history: @escaping @MainActor (Journal, Person) throws -> Void) {
        let journal = Self.inMemoryJournal()
        var added: Person?
        problems.attempt(.notSaved("the preview's practice")) {
            let sam = try journal.addPerson(named: "Sam", role: .student)
            try history(journal, sam)
            added = sam
        }
        self.journal = journal
        person = added
    }

    /// A journal kept in memory that knows the sample songs and nothing
    /// else, which opens unless the journal's schema is wrong, as every
    /// journal test would fail first.
    static func inMemoryJournal() -> Journal {
        do {
            let journal = try Journal(storage: .inMemory)
            try know(songs, in: journal)
            return journal
        } catch {
            preconditionFailure("An in-memory journal opens unless its schema is wrong: \(error)")
        }
    }

    /// Keeps `songs` in `journal`, as their imports would have, but those
    /// it knows already.
    static func know(_ songs: [Song], in journal: Journal) throws {
        let known = try journal.songs(withIDs: Set(songs.map(\.id)))
        for song in songs where known[song.id] == nil {
            try journal.begin(FoundSong(id: song.id, facts: song.facts))
            try journal.finish(song.id)
            if let confirmed = song.tempo.confirmedBPM {
                try journal.confirmTempo(confirmed, ofSong: song.id)
            }
        }
    }

    /// Where the sample songs' folders would be: at the top of the startup
    /// disk, where nothing can be made. A song's files there read as none
    /// and a save beside a song fails, so a preview of these songs neither
    /// depends on nor changes anything on disk, and renders the same every
    /// time. A preview that needs a song's files writes them into a folder
    /// of its own (`PlayerModel.preview(withFilesIn:write:)`).
    static let folder = URL(filePath: "/Previews/Library", directoryHint: .isDirectory)

    /// A playable song with a short title, the one most previews show.
    static let typicalSong = song("Harbor Road", tempoBPM: 92, artist: "The Lanterns")
    /// A second playable song, slower, so a history holds more than one.
    static let lessFamiliarSong = song("Morning Light", tempoBPM: 76, artist: "June Avery")
    /// A playable song whose title is long enough to wrap or be cut short.
    static let longTitleSong = song(
        "The Long Way Back Home Through the Valley (Live at the Village Hall, Acoustic)",
        tempoBPM: 120, artist: "The Hollow Pines")
    /// A song whose stems were deleted, so it can't be played.
    static let stemsDeletedSong = song("Old Demo", tempoBPM: nil, artist: nil, isPlayable: false)
    /// The typical song with its tempo confirmed.
    static let confirmedTempoSong = typicalSong.setting(\.tempo, to: typicalSong.tempo.confirming())
    /// The typical song, found at 92 BPM and corrected to half.
    static let halvedTempoSong = typicalSong.setting(
        \.tempo, to: SongTempo(foundBPM: 92, confirmedBPM: 46))
    /// The typical song with no tempo found.
    static let noTempoSong = typicalSong.setting(\.tempo, to: SongTempo())

    /// A typical library: playable songs, one with a long title, and one
    /// whose stems were deleted.
    static let songs: [Song] = [
        typicalSong, lessFamiliarSong, longTitleSong, stemsDeletedSong,
    ]

    /// What the songs are called, as the journal keeps their titles.
    static let names = SongNames(
        Dictionary(uniqueKeysWithValues: songs.map { ($0.id, $0.name) }))

    /// The songs whose stems are all there.
    static var playableSongs: [Song] { songs.filter(\.isPlayable) }

    /// The person a preview's player records and lists the takes of.
    static let practicing = LibraryProblems.Owner(id: UUID(), name: "Sam")

    /// The library a preview's removal deletes takes from: a folder of its
    /// own, made for it, never the person's library.
    static let removedTakes: RemovedPeoplesTakes = {
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "PracticeKit Preview \(UUID().uuidString)", directoryHint: .isDirectory)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            // Shown all the same: a removal in a live preview then says it
            // couldn't be done, as the app would.
        }
        return RemovedPeoplesTakes(in: LibraryLocation(folder: folder))
    }()

    /// Where a sample song in `folder` keeps its stems: named, never read,
    /// as a preview's player starts loaded or failed, never loading.
    static func stems(in folder: URL) -> StemFiles {
        let stems = folder.appending(path: "stems-\(folder.lastPathComponent)")
        func stem(_ stem: Stem) -> URL { stems.appending(path: "\(stem.rawValue).flac") }
        return StemFiles(
            drums: stem(.drums), bass: stem(.bass), other: stem(.other), vocals: stem(.vocals),
            storedGain: Decibels(0))
    }

    /// Folders for `songs` in `library` as an import leaves them, and
    /// their records in `journal`: a playable song's with empty stem
    /// files, another's with only its mixes.
    static func writeSongs(
        _ songs: [Song], into library: LibraryLocation, knownBy journal: Journal
    ) throws {
        try know(songs, in: journal)
        for song in songs {
            let folder = SongFolder.folder(of: song.id, in: library)
            let files =
                song.isPlayable
                ? SongFolder.stems(song.id.uuid, in: folder) : SongFolder.mixes(in: folder)
            try FileManager.default.createDirectory(at: files, withIntermediateDirectories: true)
            guard song.isPlayable else { continue }
            for stem in Stem.allCases {
                try Data().write(to: files.appending(path: "\(stem.rawValue).flac"))
            }
        }
    }

    private static func song(
        _ name: String, tempoBPM: Double?, artist: String?, isPlayable: Bool = true
    ) -> Song {
        let id = SongID(sampleNamed: name)
        let folder = SongFolder.folder(of: id, in: LibraryLocation(folder: Self.folder))
        return Song(
            id: id, folder: folder, stems: isPlayable ? stems(in: folder) : nil,
            facts: SongFacts(
                title: name, artist: artist, recordingSeconds: 214, stemsID: id.uuid,
                tempo: SongTempo(foundBPM: tempoBPM)))
    }
}

extension PreviewLibrary {
    /// Saves a finished session of one `step` to the journal:
    /// `minutes` long from `start`, on `song`, with `cleanReps` reps at
    /// `tempoBPM` in it, rated `feeling` with `note` when one is given. A
    /// failure is said through ``problems``.
    func practice(
        _ step: MethodStep, minutes: Int, on song: Song? = nil, at start: Date,
        cleanReps: Int = 0, tempoBPM: Int? = nil, covering: RepCoverage = .wholeSong,
        feeling: PracticeSession.Feeling? = nil, note: String = ""
    ) {
        guard let person else { return }
        problems.attempt(.notSaved("a preview's practice")) { [journal] in
            let session = try journal.startSession(
                for: person, song: song?.id, steps: [(step: step, minutes: minutes)], at: start)
            for step in session.orderedSteps {
                for _ in 0..<cleanReps {
                    try journal.recordRep(
                        clean: true, coldRun: false,
                        tempo: .played(atBPM: tempoBPM, by: step.kind, on: song?.tempo),
                        covering: covering, in: step, at: start)
                }
            }
            let end = start.addingTimeInterval(Double(minutes * 60))
            try journal.finish(session, at: end, pausedSeconds: 0)
            if feeling != nil || !note.isEmpty {
                try journal.rate(session, feeling: feeling, note: note)
            }
        }
    }

    /// Saves a minute of `change` timed at `count` on `song` at `date`. A
    /// failure is said through ``problems``.
    func timeChanges(_ count: Int, of change: String, on song: Song, at date: Date) {
        guard let person else { return }
        problems.attempt(.notSaved("a preview's chord changes")) { [journal] in
            try journal.recordChanges(count, of: change, in: song.id, for: person, at: date)
        }
    }
}

/// Three weeks of practice, written into a journal for previews.
@MainActor
private struct PreviewHistory {
    let journal: Journal
    let person: Person
    /// The full speed a song is played as if it had, by song, its runs
    /// kept as shares of it.
    let fullSpeeds: [SongID: Double]

    /// Days ago that had a session, oldest first.
    private static let practiceDays = [20, 19, 17, 16, 14, 12, 11, 9, 7, 6, 4, 3, 2, 1]

    func record() throws {
        let songs = PreviewLibrary.playableSongs
        for (index, daysAgo) in Self.practiceDays.enumerated() {
            let song = songs[index % songs.count]
            let progress = Double(index) / Double(Self.practiceDays.count - 1)
            try session(daysAgo: daysAgo, on: song, tempoBPM: Self.tempo(of: song, at: progress))
        }
        try journal.setStatus(.ableToPlay, of: PreviewLibrary.typicalSong.id, for: person)
        try journal.setStatus(
            .workingOn, of: PreviewLibrary.lessFamiliarSong.id, for: person)
        try journal.setStatus(
            .workingOn, of: PreviewLibrary.longTitleSong.id, for: person)
        try journal.setStatus(
            .wantToLearn, of: PreviewLibrary.stemsDeletedSong.id, for: person)
    }

    /// A tempo that climbs from 65% of the song's own toward full speed as
    /// the three weeks go by, as a student's would. A session's reps go up
    /// to 5 faster still, so the tempo stays 5 below the song's own.
    private static func tempo(of song: Song, at progress: Double) -> Int {
        let full = song.tempo.bpm ?? 90
        return min(Int((full * (0.65 + 0.3 * progress)).rounded()), Int(full) - 5)
    }

    /// The day whose session ends with a play-through of another song,
    /// in the month the journal's previews show.
    private static let playThroughDay = 11

    private func session(daysAgo: Int, on song: Song, tempoBPM: Int) throws {
        let start = Self.day(daysAgo).addingTimeInterval(18 * 3600)
        var steps = [
            SessionStep.Plan(step: .warmUp, minutes: 5, exerciseID: WarmUp.spider.id),
            SessionStep.Plan(step: .chordChanges, minutes: 5),
            SessionStep.Plan(step: .song, minutes: 15),
        ]
        let played = PreviewLibrary.lessFamiliarSong
        if daysAgo == Self.playThroughDay {
            steps.append(SessionStep.Plan(step: .review, minutes: 4, item: .song(played.id)))
        }
        let session = try journal.startSession(
            for: person, song: song.id, steps: steps, at: start)
        var clock = start
        for step in session.orderedSteps {
            try journal.enter(step, at: clock)
            if step.kind == .song {
                // A cold run, clean but every third day, two clean, a miss,
                // then five clean in a row, so Progress has a tempo line
                // to draw and cold runs beside it. In the last week a clean
                // cold run is at the day's held tempo, with the guitar off.
                let coldRunIsClean = !daysAgo.isMultiple(of: 3)
                for rep in 0..<9 {
                    let held = rep == 0 && coldRunIsClean && daysAgo < 8
                    try journal.recordRep(
                        clean: rep == 0 ? coldRunIsClean : rep != 3, coldRun: rep == 0,
                        tempo: .played(
                            atBPM: tempoBPM + (held ? 4 : min(rep, 5)), by: step.kind,
                            on: fullSpeeds[song.id].map { SongTempo(foundBPM: $0) } ?? song.tempo),
                        guitar: held ? .silent : .heard, in: step,
                        at: clock.addingTimeInterval(Double(rep) * 60))
                }
            }
            if step.kind == .review {
                try playThrough(played, in: step, at: clock)
            }
            if step.kind == .chordChanges {
                try journal.recordChanges(
                    18 + daysAgo % 5, of: "G→C", in: song.id, for: person, at: clock)
            }
            clock = clock.addingTimeInterval(Double(step.plannedMinutes * 60))
            try journal.leave(step, at: clock)
        }
        let planned = session.orderedSteps.map {
            (kind: $0.kind, seconds: Double($0.plannedMinutes * 60))
        }
        try journal.end(
            session, as: .finished, at: clock,
            measured: .init(
                pausedSeconds: 0,
                tuningSeconds: planned.filter { $0.kind == .tune }.map(\.seconds).reduce(0, +),
                stepSeconds: planned.map(\.seconds)))
        let feelings = PracticeSession.Feeling.allCases
        try journal.rate(session, feeling: feelings[daysAgo % feelings.count], note: "")
    }

    /// A play-through of `song` in `step` at `date`: a miss that kept
    /// going, then a clean run.
    private func playThrough(_ song: Song, in step: SessionStep, at date: Date) throws {
        let fullSpeed = song.tempo.fullSpeedBPM ?? 90
        let slower = RepTempo.played(atBPM: fullSpeed - 10, by: step.kind, on: song.tempo)
        try journal.recordRep(
            clean: false, coldRun: false, tempo: slower, guitar: .heard, in: step, at: date)
        try journal.keepRunThrough(
            ReviewRun.Rating(kind: .playThrough, ending: .keptGoing), ofRunAt: date, in: step)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: slower, guitar: .heard, in: step,
            at: date.addingTimeInterval(180))
    }

    private static func day(_ daysAgo: Int) -> Date {
        let today = Calendar.current.startOfDay(for: .now)
        return Calendar.current.date(byAdding: .day, value: -daysAgo, to: today) ?? today
    }
}
