import Foundation

/// The song files one screen read, and the ones it couldn't: it never
/// saves over one of those, as all it has of the file is what it shows in
/// its place, and saving that would erase what the file holds. Each screen
/// keeps its own, so another screen of the song, or one SwiftUI made and
/// dropped, never vouches for a file this one couldn't read. What couldn't
/// be read is said in the window's notice, where Try Again reads it again.
@MainActor
public final class SongFileReads {
    /// What a change refused over a file that couldn't be read does
    /// meanwhile.
    public enum RefusedChange: Sendable {
        /// It isn't made, to be made again once the file is read: a new
        /// section. Said each time.
        case isNotMade
        /// It lasts until the person leaves the song, and isn't kept: a
        /// fader's, which plays as it moves. Said once until the file is
        /// read.
        case lastsUntilLeft
    }

    /// A file that couldn't be read, and how to read it.
    private struct Unread {
        let what: String
        let error: any Error
        let read: @MainActor () throws -> Void
        var isSaid = false
        var isLastingChangeSaid = false
    }

    private let problems: LibraryProblems
    /// The files that couldn't be read, in the order they failed.
    private var unread: [(file: URL, state: Unread)] = []
    /// A file damaged and set aside as it was read, to say: what it held,
    /// its new name, and the folder it was kept in.
    private struct SetAside {
        let what: String
        let name: String
        let folder: URL
    }

    private var setAside: [SetAside] = []
    /// Files read, to say no more that they couldn't be.
    private var readSinceSaid: [URL] = []

    /// Reads that say what fails in `problems`.
    public init(problems: LibraryProblems) {
        self.problems = problems
    }

    /// The screen is gone, its song left: a change it kept only until
    /// then went with it, and leaving the library no longer loses it.
    isolated deinit {
        problems.forgetChangesKept(over: unread.map(\.file))
    }

    /// Reads `file`, one of a song's files, with `read`: `what` names it,
    /// "Harbor Road's sections". One that can't be read is kept unread, and
    /// one damaged is set aside, the song going on as if it had never been
    /// saved; both are said by ``sayUnread()``, as a screen made in a view's
    /// initializer can't touch the window's notice.
    public func read(_ what: String, file: URL, _ read: @escaping @MainActor () throws -> Void) {
        let earlier = take(file)
        do {
            try read()
            readSinceSaid.append(file)
        } catch SongFile.Failure.damaged(let name) {
            setAside.append(
                SetAside(what: what, name: name, folder: file.deletingLastPathComponent()))
        } catch {
            var state = Unread(what: what, error: error, read: read)
            state.isLastingChangeSaid = earlier?.isLastingChangeSaid ?? false
            unread.append((file, state))
        }
    }

    /// Says the files that couldn't be read and haven't been said, and
    /// those set aside; Try Again reads each again. A file read is said
    /// no more to be unread.
    public func sayUnread() {
        for file in readSinceSaid { problems.noteRead(file) }
        readSinceSaid = []
        for file in setAside { problems.noteDamaged(file.what, keptAs: file.name, in: file.folder) }
        setAside = []
        for index in unread.indices where !unread[index].state.isSaid {
            unread[index].state.isSaid = true
            let (file, state) = unread[index]
            let problem = LibraryProblems.Problem.songFileNotRead(state.what, file: file)
            problems.say(problem, failedWith: state.error) { [weak self] in
                try self?.readAgain(file)
            }
        }
    }

    /// Whether `file` couldn't be read, and hasn't been since.
    public func isUnread(_ file: URL) -> Bool {
        unread.contains { $0.file == file }
    }

    /// Whether a change to `file` may be made and saved: not to one that
    /// couldn't be read. A refused change is said, as `refused` says, and
    /// Try Again reads the file again.
    public func allowsChange(to file: URL, _ refused: RefusedChange) -> Bool {
        guard let index = unread.firstIndex(where: { $0.file == file }) else { return true }
        let state = unread[index].state
        if refused == .lastsUntilLeft {
            guard !state.isLastingChangeSaid else { return false }
            unread[index].state.isLastingChangeSaid = true
        }
        problems.refuse(state.what, over: file, refused) { [weak self] in
            try self?.readAgain(file)
        }
        return false
    }

    /// Saves `file` with `save` through the window's notice, unless it
    /// couldn't be read: then the change is refused, as `refused` says.
    /// `part` names what changed in the file, of the song named `song`:
    /// "speed" of "Harbor Road". A save that fails keeps `unsaved`, what
    /// it would have written, for the song opened again
    /// (``LibraryProblems/unsaved(of:)``). Returns whether it saved.
    @discardableResult
    public func save(
        _ part: String, ofSong song: String, file: URL,
        ifUnread refused: RefusedChange = .isNotMade, keeping unsaved: (any Sendable)? = nil,
        _ save: @escaping @MainActor () throws -> Void
    ) -> Bool {
        guard allowsChange(to: file, refused) else { return false }
        return problems.attempt(
            .notSaved(part, ofSong: song, subject: file), keeping: unsaved, save)
    }

    /// Reads `file` again, if it is still unread: one read is no longer
    /// unread, one damaged is set aside and said, and one that still can't
    /// be read throws, its next change that lasts until the song is left
    /// said again, as the read's failure is said in the refusal's place.
    private func readAgain(_ file: URL) throws {
        guard let state = take(file) else { return }
        do {
            try state.read()
        } catch SongFile.Failure.damaged(let name) {
            problems.noteDamaged(state.what, keptAs: name, in: file.deletingLastPathComponent())
        } catch {
            var state = state
            state.isLastingChangeSaid = false
            unread.append((file, state))
            throw error
        }
    }

    /// Takes `file` off the files unread, as it is read: what the read
    /// sets may be saved, as it is what the file holds.
    private func take(_ file: URL) -> Unread? {
        guard let index = unread.firstIndex(where: { $0.file == file }) else { return nil }
        return unread.remove(at: index).state
    }
}

/// A song opened again, a change to one of its files waiting for Try
/// Again: the notice says what wasn't saved is kept while PracticeKit is
/// open.
extension SongFileReads {
    /// Plays, as `file`'s song opens again on this screen, the change to
    /// it whose save failed and waits for Try Again, then saves it again.
    /// `play` shows the change, over what was read or in place of a
    /// damaged file set aside, and gives back what the screen now shows
    /// and the screen's own save of it: kept, if it saves now; said again,
    /// "Still", if it doesn't, and Try Again then saves through this
    /// screen. Nothing while `file` couldn't be read: the screen shows
    /// what it couldn't read, and never writes over it.
    public func playWaitingChange<Change: Sendable>(
        to file: URL, _ play: (Change) -> (shown: Change, save: @MainActor () throws -> Void)
    ) {
        guard !isUnread(file), let waiting = problems.unsaved(of: file) as? Change else { return }
        let (shown, save) = play(waiting)
        problems.redoWaitingSave(of: file, keeping: shown, save)
    }
}

/// What a song works out as it opens, saved beside it: its sections
/// suggested, its tuning from the library's old transpose.txt. The
/// person made no change, so it never stands in for one of theirs, and
/// leaving never asks about it, as the song's next opening works it out
/// again.
extension SongFileReads {
    /// Whether `file` may be saved with what its song works out as it
    /// opens: not once the file is there, saved since it was read, by
    /// another window or Try Again; nor over one that couldn't be read;
    /// nor while the person's change to it waits for Try Again, which the
    /// save would stand in for. Checked again after any wait, as each of
    /// those may come meanwhile.
    public func mayTidy(_ file: URL) -> Bool {
        !isUnread(file) && !problems.isSaveWaiting(of: file) && !Self.exists(file)
    }

    /// Saves `file` with `save`, holding `part` of the song named `song`
    /// worked out as it opens ("sections"), if it may (``mayTidy(_:)``).
    /// One that fails is said as put right the next time the song opens,
    /// and Try Again saves it only while the file still isn't there; the
    /// person's own save of the file stands in for it. Returns whether
    /// it was saved.
    @discardableResult
    public func tidy(
        _ part: String, ofSong song: String, file: URL,
        _ save: @escaping @MainActor () throws -> Void
    ) -> Bool {
        guard mayTidy(file) else { return false }
        return problems.attempt(.notTidied(whole: part, ofSong: song, file: file)) {
            guard !Self.exists(file) else { return }
            try save()
        }
    }

    private static func exists(_ file: URL) -> Bool {
        FileManager.default.fileExists(atPath: file.path(percentEncoded: false))
    }
}
