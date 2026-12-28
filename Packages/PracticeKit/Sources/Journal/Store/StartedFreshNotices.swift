import Foundation

/// The notices that say the journal started afresh, until shown: a change
/// of shape once per journal version (``Journal/schemaVersion``), as each
/// sets another journal aside, and a library's own journal once, as it
/// stays until the person removes it. Each is kept by a flag in the app's
/// settings, not by whether the earlier journal is still there, so a
/// notice is neither repeated nor missed while it is.
@MainActor
public struct StartedFreshNotices {
    /// A notice: what started afresh, and why.
    public enum Notice: Equatable, Sendable {
        /// An open set a journal of an earlier version aside, beside the
        /// journal's folder, and started a new one.
        case newShape
        /// The library keeps a journal of its own, as builds before this
        /// one kept it, which this build doesn't read.
        case keptInLibrary
    }

    private let defaults: UserDefaults
    private let version: Int

    /// The notices of the journal at `version`, whose flags are kept in
    /// `defaults`.
    public init(defaults: UserDefaults, version: Int = Journal.schemaVersion) {
        self.defaults = defaults
        self.version = version
    }

    /// The notice due for the journal kept in `journalFolder` and the
    /// library at `library`, if one is: a change of shape first, then a
    /// library's own journal.
    public func due(journalFolder: URL, library: URL) -> Notice? {
        let notices = [
            Self.anEarlierVersionIsSetAside(beside: journalFolder) ? Notice.newShape : nil,
            Self.keepsAJournal(library) ? Notice.keptInLibrary : nil,
        ]
        return notices.compactMap(\.self).first { !defaults.bool(forKey: key(of: $0)) }
    }

    /// The notices shown on this Mac that still hold, for anyone who
    /// practices here to read again, as only whoever opened the app saw
    /// them: this version's change of shape, then a library's own journal.
    public var shownNotices: [Notice] {
        [Notice.newShape, .keptInLibrary].filter { defaults.bool(forKey: key(of: $0)) }
    }

    /// Records `notice` as shown, so it isn't due again: a change of shape
    /// for this version, a library's journal ever.
    public func shown(_ notice: Notice) {
        defaults.set(true, forKey: key(of: notice))
    }

    private func key(of notice: Notice) -> String {
        switch notice {
        case .newShape: "journalStartedFresh.newShape.\(version)"
        case .keptInLibrary: "journalStartedFresh.keptInLibrary"
        }
    }

    /// Whether a journal of an earlier version is set aside beside
    /// `journalFolder`.
    private static func anEarlierVersionIsSetAside(beside journalFolder: URL) -> Bool {
        let parent = journalFolder.deletingLastPathComponent()
        let items: [String]
        do {
            items = try FileManager.default.contentsOfDirectory(
                atPath: parent.path(percentEncoded: false))
        } catch {
            // No folder beside the journal's, so nothing set aside there.
            return false
        }
        let prefix = "\(journalFolder.lastPathComponent) (earlier version, set aside "
        return items.contains { $0.hasPrefix(prefix) }
    }

    /// Whether `library` keeps a journal of its own, where builds before
    /// this one kept it.
    private static func keepsAJournal(_ library: URL) -> Bool {
        FileManager.default.fileExists(
            atPath: library.appending(path: ".practicekit/journal.store").path(
                percentEncoded: false))
    }
}
