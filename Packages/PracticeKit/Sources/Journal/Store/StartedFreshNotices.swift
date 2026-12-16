import Foundation

/// The notices that say the journal started afresh, until shown: a change
/// of shape once per journal version (``Journal/schemaVersion``), as each
/// sets another journal aside, and a library's own journal once, as it
/// stays until the person removes it. Each is kept by a flag in the app's
/// settings, not by whether the earlier journal is still there, so a
/// notice is neither repeated nor missed while it is.
@MainActor
public struct StartedFreshNotices {
    /// A notice, with the folder its Show in Finder shows.
    public enum Notice: Equatable, Sendable {
        /// An open set a journal of an earlier version aside, at
        /// `setAside`, and started a new one.
        case newShape(setAside: URL)
        /// The library, at the URL, keeps a journal of its own, as builds
        /// before this one kept it, which this build doesn't read.
        case keptInLibrary(URL)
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
            Self.newestEarlierVersion(beside: journalFolder).map(Notice.newShape(setAside:)),
            Self.keepsAJournal(library) ? Notice.keptInLibrary(library) : nil,
        ]
        return notices.compactMap(\.self).first { !defaults.bool(forKey: key(of: $0)) }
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

    /// The journal of an earlier version set aside beside `journalFolder`
    /// last, if any, by when its folder was made: its name's time sorts
    /// "… 2)" before the first of its second, and follows the clock.
    private static func newestEarlierVersion(beside journalFolder: URL) -> URL? {
        let parent = journalFolder.deletingLastPathComponent()
        let items: [URL]
        do {
            items = try FileManager.default.contentsOfDirectory(
                at: parent, includingPropertiesForKeys: [.creationDateKey])
        } catch {
            // No folder beside the journal's, so nothing set aside there.
            return nil
        }
        let prefix = "\(journalFolder.lastPathComponent) (earlier version, set aside "
        return items.filter { $0.lastPathComponent.hasPrefix(prefix) }
            .max { made($0) < made($1) }
            .map { parent.appending(path: $0.lastPathComponent, directoryHint: .isDirectory) }
    }

    /// When `item` was made; the distant past when it can't be read.
    private static func made(_ item: URL) -> Date {
        do {
            return try item.resourceValues(forKeys: [.creationDateKey]).creationDate ?? .distantPast
        } catch {
            // Unread, it is the earliest: one read is newer.
            return .distantPast
        }
    }

    /// Whether `library` keeps a journal of its own, where builds before
    /// this one kept it.
    private static func keepsAJournal(_ library: URL) -> Bool {
        FileManager.default.fileExists(
            atPath: library.appending(path: ".practicekit/journal.store").path(
                percentEncoded: false))
    }
}
