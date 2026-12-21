import Foundation
import Journal
import Library
import PracticeVocabulary
import SongTempo
import Testing

/// The disk the journal is on: while it is full the journal's saves
/// fail. The journal is made to refuse each save as invalid, the one
/// failed save it carries on after (any other closes it), so a change
/// tried again once the disk is freed is saved by the same journal.
@MainActor
final class Disk {
    /// What the journal's store answers a save while the disk is full: a
    /// required value missing (Core Data's
    /// `NSValidationMissingMandatoryPropertyError`).
    private static let refused = NSError(domain: NSCocoaErrorDomain, code: 1_570)

    /// Whether the journal's saves fail.
    var isFull = false

    /// Lets the journal save unless the disk is full.
    func beforeSaving() throws {
        guard isFull else { return }
        throw Self.refused
    }

    /// Room again.
    func free() {
        isFull = false
    }
}

/// A song (Harbor Road, found at 184 BPM) with Sam's runs on it at 70 and
/// 84 BPM, kept as shares of its full speed, in a journal on a disk that
/// can fill up.
@MainActor
struct PlayedSong {
    /// When Sam played the runs: an hour ago.
    static let played = Date.now - 3_600

    let song: Song
    let disk: Disk
    let journal: Journal
    let sam: Person
    /// The session Sam played the runs in.
    let session: PracticeSession

    init(name: String = "Harbor Road", tempoBPM: Double = 184) throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "SongTempoTests-\(UUID().uuidString)/\(name)")
        let id = SongID()
        let found = FoundSong(
            id: id, title: name, recordingSeconds: 214, stemsID: UUID(),
            foundTempoBPM: tempoBPM)
        song = Song(
            id: id, folder: folder, stems: nil,
            facts: SongFacts(
                title: name, artist: nil, album: nil, recordingSeconds: 214,
                recordingTuningSemitones: nil, stemsID: found.stemsID,
                tempo: SongTempo(foundBPM: tempoBPM)))
        let disk = Disk()
        self.disk = disk
        journal = try Journal(storage: .inMemory, beforeSaving: disk.beforeSaving)
        try journal.begin(found)
        try journal.finish(id)
        sam = try journal.addPerson(named: "Sam", role: .student)
        session = try journal.startSession(
            for: sam, song: song.id,
            steps: [.init(step: .song, minutes: 10)], at: Self.played)
        try play([70, 84], at: Self.played)
    }

    /// Sam plays a clean run at each of `tempos`, in BPM at the song's
    /// full speed now, at `date`.
    func play(_ tempos: [Int], at date: Date) throws {
        let fullSpeed = try #require(savedTempo)
        for (index, tempo) in tempos.enumerated() {
            try journal.recordRep(
                clean: true, coldRun: false,
                tempo: .song(speed: Double(tempo) / Double(fullSpeed)),
                in: session.orderedSteps[0], at: date + Double(index))
        }
    }

    /// The runs' tempos, in the order played, as they read now.
    var tempos: [Int?] { session.orderedSteps[0].orderedReps.map(\.tempoBPM) }

    /// The runs' tempos as kept.
    var keptTempos: [RepTempo] { session.orderedSteps[0].orderedReps.map(\.tempo) }

    /// The song's tempo as saved.
    var saved: SongTempo? {
        do {
            return try journal.songs(withIDs: [song.id])[song.id]?.tempo
        } catch {
            Issue.record(error)
            return nil
        }
    }

    /// The song's tempo as saved, in whole BPM.
    var savedTempo: Int? { saved?.fullSpeedBPM }

    /// Fills the disk.
    func fillDisk() {
        disk.isFull = true
    }

    /// Frees the disk, as the test ends.
    func remove() {
        disk.free()
    }
}
