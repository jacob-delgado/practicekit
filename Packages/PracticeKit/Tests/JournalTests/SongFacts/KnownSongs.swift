import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing

extension Journal {
    /// A journal kept in memory that knows `songs`, as their imports
    /// leave them, each found at ``KnownSong/tempoBPM``, its saves made
    /// through `beforeSaving`. After every save it checks the rules that
    /// walk a history row by row, the day summaries' fold among them, and
    /// records each a save broke as an issue of the test running.
    static func inMemory(
        knowing songs: SongID..., beforeSaving: @escaping @MainActor () throws -> Void = {}
    ) throws -> Journal {
        let journal = try Journal(storage: .inMemory, beforeSaving: beforeSaving)
        journal.checksWalkingRulesAfterEachSave()
        try journal.know(songs)
        return journal
    }

    /// A journal kept in memory that knows `songs`, as
    /// ``inMemory(knowing:beforeSaving:)``, checking nothing after a
    /// save: for a test that breaks a rule on purpose, the app's mistake
    /// it shows the check finds, or writes a long history, which walking
    /// at every save would make quadratic.
    static func uncheckedInMemory(knowing songs: SongID...) throws -> Journal {
        let journal = try Journal(storage: .inMemory)
        try journal.know(songs)
        return journal
    }

    /// Records, as an issue of the test running, each rule walking a
    /// history that a save broke.
    private func checksWalkingRulesAfterEachSave() {
        afterSaving = { [weak self] in
            guard let self else { return }
            do {
                let broken = try walkingInvariantViolations()
                if !broken.isEmpty { Issue.record("A save broke \(broken)") }
            } catch {
                Issue.record(error, "The rules weren't checked after a save")
            }
        }
    }

    /// Imports `songs`, as a library's songs are: each begun and finished,
    /// so history may name it.
    func know(_ songs: SongID...) throws {
        try know(songs)
    }

    /// Adds a section called `name` to `song`, ten seconds from the end of
    /// its last, and returns its identity, as history names it.
    @discardableResult
    func section(_ name: String, of song: SongID) throws -> SectionID {
        let start = try sections(of: song).all.last?.end ?? 0
        return try section(SongSection(name: name, start: start, end: start + 10), of: song)
    }

    /// Adds `section` to `song`, and returns its identity, as history
    /// names it.
    @discardableResult
    func section(_ section: SongSection, of song: SongID) throws -> SectionID {
        var sections = try sections(of: song)
        sections.add(section)
        try setSections(sections, of: song)
        return section.id
    }

    private func know(_ songs: [SongID]) throws {
        for song in songs {
            try begin(
                FoundSong(
                    id: song, title: "A song", recordingSeconds: 180, stemsID: UUID(),
                    foundTempoBPM: KnownSong.tempoBPM))
            try finish(song)
        }
    }
}

/// What a song the journal knows here was found at, so a run's speed
/// reads as the BPM a test gives it.
enum KnownSong {
    /// The tempo found, in BPM.
    static let tempoBPM = 100.0
}

extension RepTempo {
    /// A song's run read as `bpm` on a song known here
    /// (``KnownSong/tempoBPM``); unmeasured when nil.
    static func song(atBPM bpm: Int?) -> RepTempo {
        bpm.map { .song(speed: Double($0) / KnownSong.tempoBPM) } ?? .unmeasured
    }

    /// `bpm` as `step` keeps it: its share of a song known here on a step
    /// that plays a song, the metronome's on any other; unmeasured when
    /// nil.
    static func played(atBPM bpm: Int?, in step: SessionStep) -> RepTempo {
        guard step.kind.playsSong else { return bpm.map { .metronome(bpm: $0) } ?? .unmeasured }
        return .song(atBPM: bpm)
    }
}
