import Foundation
import Journal
import Library
import PracticeVocabulary
import SongTempo

/// The disk the journal and the songs are on: while it is full the
/// journal's saves fail, and a song's folder can be locked as well, as
/// when the drive goes away, so its info can't be written either. The
/// journal is made to refuse each save as invalid, the one failed save it
/// carries on after (any other closes it), so a change tried again once
/// the disk is freed is saved by the same journal.
@MainActor
final class Disk {
    /// What the journal's store answers a save while the disk is full: a
    /// required value missing (Core Data's
    /// `NSValidationMissingMandatoryPropertyError`).
    private static let refused = NSError(domain: NSCocoaErrorDomain, code: 1_570)

    /// Whether the journal's saves fail.
    var isFull = false
    /// The folders locked when a save fails, until the disk is freed.
    var locksOnFailing: [URL] = []
    private var locked: [URL] = []

    /// Lets the journal save unless the disk is full; then locks the
    /// folders asked for and fails.
    func beforeSaving() throws {
        guard isFull else { return }
        for folder in locksOnFailing { try Self.set(folder, writable: false) }
        locked += locksOnFailing
        locksOnFailing = []
        throw Self.refused
    }

    /// Room again, and every folder locked writable again.
    func free() throws {
        isFull = false
        for folder in locked { try Self.set(folder, writable: true) }
        locked = []
    }

    private static func set(_ folder: URL, writable: Bool) throws {
        try FileManager.default.setAttributes(
            [.posixPermissions: writable ? 0o755 : 0o555],
            ofItemAtPath: folder.path(percentEncoded: false))
    }
}

/// A song (Harbor Road, found at 184 BPM) in a folder of its own, with
/// Sam's runs on it at 70 and 84 BPM in a journal on a disk that can fill
/// up.
@MainActor
struct PlayedSong {
    /// When Sam played the runs: an hour ago.
    static let played = Date.now - 3_600

    let folder: URL
    let song: Song
    let disk: Disk
    let journal: Journal
    let sam: Person
    /// The session Sam played the runs in.
    let session: PracticeSession

    init(name: String = "Harbor Road", tempoBPM: Double = 184) throws {
        folder = FileManager.default.temporaryDirectory
            .appending(path: "SongTempoTests-\(UUID().uuidString)/\(name)")
        let info = SongInfo(tempoBPM: tempoBPM)
        try info.save(to: SongInfo.url(in: folder))
        let id = SongID()
        let found = FoundSong(id: id, title: name, recordingSeconds: 214, stemsID: UUID())
        song = Song(
            id: id, folder: folder, stems: nil,
            facts: SongFacts(
                title: name, artist: nil, album: nil, recordingSeconds: 214,
                recordingTuningSemitones: nil, stemsID: found.stemsID),
            info: info)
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

    /// Sam plays a clean run at each of `tempos`, at `date`.
    func play(_ tempos: [Int], at date: Date) throws {
        for (index, tempo) in tempos.enumerated() {
            try journal.recordRep(
                clean: true, coldRun: false, tempoBPM: tempo, in: session.orderedSteps[0],
                at: date + Double(index))
        }
    }

    /// The runs' tempos, in the order played.
    var tempos: [Int?] { session.orderedSteps[0].orderedReps.map(\.tempoBPM) }

    /// The song's info as saved.
    var info: SongInfo { SongInfo.load(from: SongInfo.url(in: folder)) }

    /// The song's tempo as saved, in whole BPM.
    var savedTempo: Int? { info.fullSpeedBPM }

    /// Fills the disk, and locks the song's folder when the next save
    /// fails, so the info written before it can't be put back.
    func fillDisk(lockingTheSong: Bool = false) {
        disk.isFull = true
        if lockingTheSong { disk.locksOnFailing = [folder] }
    }

    /// A save that was meant to be partly saved, and wasn't.
    struct NotPartlySaved: Error {}

    /// Saves `saving` with `corrector` while the disk is full and the song
    /// gets locked as the journal fails, so only its tempo is saved; then
    /// frees the disk.
    func savePartly(_ saving: TempoCorrector.Saving, with corrector: TempoCorrector) throws {
        fillDisk(lockingTheSong: true)
        defer { try? disk.free() }
        do {
            try corrector.save(saving)
        } catch is LibraryProblems.PartlySaved {
            return
        }
        throw NotPartlySaved()
    }

    /// Removes the song's folder, writable again first.
    func remove() {
        try? disk.free()
        try? FileManager.default.removeItem(at: folder.deletingLastPathComponent())
    }
}
