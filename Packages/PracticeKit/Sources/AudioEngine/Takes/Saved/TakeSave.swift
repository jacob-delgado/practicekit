import Foundation
import PracticeVocabulary

/// A take's save, known by one ID throughout, the take's: its sound
/// converted and written off the main actor, counted as that ID while it
/// is (``TakeSaves``), so Quit and leaving ask about it by it; and Try
/// Again's, writing the same take under it. One ID for both, so a take
/// accepted lost while it saved is never asked about again as it fails.
public struct TakeSave: Sendable {
    /// The take's ID, and its save's.
    public let id: UUID
    private let recording: Recording
    private let person: UUID
    private let recordedAt: Date
    private let folder: URL
    private let sampleRate: Double

    /// `recording`, the person `person`'s take, recorded at `recordedAt`
    /// (as it stopped, not as it is written), to save beside the song in
    /// `folder` at the song's `sampleRate`.
    public init(
        _ recording: Recording, recordedBy person: UUID, at recordedAt: Date, in folder: URL,
        sampleRate: Double
    ) {
        id = UUID()
        self.recording = recording
        self.person = person
        self.recordedAt = recordedAt
        self.folder = folder
        self.sampleRate = sampleRate
    }

    /// Saves the take off the main actor, counted as its ID until it is
    /// written; the task gives its row. Once: a second save of the same
    /// take would write its file twice at once, and the first to end
    /// would stop the count Quit waits on while the second still writes.
    /// A save that failed is saved again with ``again()``.
    public func start() -> Task<TakeFacts, any Error> {
        TakeSaves.save(
            recording, as: id, recordedBy: person, at: recordedAt, in: folder,
            sampleRate: sampleRate)
    }

    /// Saves the take again, now, as Try Again does once its save failed:
    /// the same take, under the same ID. Returns its row. On the main
    /// actor, as the window's notice and Quit try every failed save: at
    /// once, each knowing whether it worked before Quit goes on (the
    /// library's problems, `LibraryProblems.Work.atOnce`), which a save
    /// off the main actor couldn't tell them in time.
    public func again() throws -> TakeFacts {
        try TakeFiles.save(
            recording.take(id: id), recordedBy: person, at: recordedAt, in: folder,
            sampleRate: sampleRate)
    }
}
