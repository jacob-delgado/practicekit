import Foundation

/// A journal's folder set aside beside it, never deleted, in two renames
/// so a launch can finish one a crash cut short: first to `Journal
/// (setting aside <when>)`, and once the journal made in its place has
/// opened, to `Journal (set aside <when>)`, or after a change of shape
/// `Journal (earlier version, set aside <when>)`. A name already taken,
/// in either form, takes ` 2`, then ` 3`.
struct SetAside {
    /// Why a journal is set aside.
    enum Reason {
        /// Start Over, chosen by the person.
        case chosen
        /// It was kept in a shape this build doesn't read.
        case earlierVersion
    }

    /// The journal's folder.
    let folder: URL

    init(_ folder: URL) {
        self.folder = StoreFolder.withoutTrailingSlash(folder)
    }

    private var parent: URL { folder.deletingLastPathComponent() }

    /// Sets the folder aside for `reason`, at `now`, and has `open` make
    /// a journal in its place. If `open` fails, what it made goes and the
    /// folder is put back, and its failure is thrown.
    func replace<Opened>(
        because reason: Reason, at now: Date,
        with open: () throws(Journal.OpenFailure) -> Opened
    ) throws(Journal.OpenFailure) -> Opened {
        let names = freeNames(for: reason, at: now)
        let settingAside = parent.appending(path: names.settingAside)
        do {
            try FileManager.default.moveItem(at: folder, to: settingAside)
        } catch {
            throw StoreFolder(parent).whyUnavailable().map { .unavailable($0) } ?? .couldNotOpen
        }
        let opened: Opened
        do {
            opened = try open()
        } catch {
            putBackIfItCan(settingAside)
            throw error
        }
        finish(settingAside, as: names.setAside)
        return opened
    }

    /// Finishes each setting aside a launch cut short: named set aside if
    /// the journal in the folder's place has its version file, so it
    /// opened; else put back, what was begun in its place gone.
    func finishUnfinished() throws(Journal.OpenFailure) {
        for name in unfinished() {
            let settingAside = parent.appending(path: name)
            if FileManager.default.fileExists(atPath: versionFile.path(percentEncoded: false)) {
                finish(settingAside, as: Self.finishedName(of: name))
            } else {
                try putBack(settingAside)
            }
        }
    }

    private var versionFile: URL { folder.appending(path: "journal.version") }

    /// The names begun with "setting aside" beside the folder.
    private func unfinished() -> [String] {
        let names: [String]
        do {
            names = try FileManager.default.contentsOfDirectory(
                atPath: parent.path(percentEncoded: false))
        } catch {
            // No folder beside, so nothing to finish: the open says what
            // stands in its way.
            return []
        }
        let base = folder.lastPathComponent
        return names.filter {
            $0.hasPrefix("\(base) (setting aside ")
                || $0.hasPrefix("\(base) (earlier version, setting aside ")
        }.sorted()
    }

    /// The names for `reason` at `now`, with the first number at which
    /// neither form is taken.
    private func freeNames(
        for reason: Reason, at now: Date
    ) -> (
        settingAside: String, setAside: String
    ) {
        let stamp = Self.stamp(now)
        let because =
            switch reason {
            case .chosen: ""
            case .earlierVersion: "earlier version, "
            }
        var number = 1
        while true {
            let suffix = number == 1 ? "" : " \(number)"
            let settingAside =
                "\(folder.lastPathComponent) (\(because)setting aside \(stamp)\(suffix))"
            let setAside = Self.finishedName(of: settingAside)
            if !exists(settingAside), !exists(setAside) { return (settingAside, setAside) }
            number += 1
        }
    }

    /// Renames `settingAside` to `name`, the setting aside done.
    private func finish(_ settingAside: URL, as name: String) {
        do {
            try FileManager.default.moveItem(at: settingAside, to: parent.appending(path: name))
        } catch {
            // The journal in its place is open; the next launch finishes
            // the renaming.
            return
        }
    }

    /// Puts `settingAside` back after `open` failed, when it can; else a
    /// launch finishes it.
    private func putBackIfItCan(_ settingAside: URL) {
        do {
            try putBack(settingAside)
        } catch {
            // The open's failure is the one to say; the next launch puts
            // the journal back before it opens.
            return
        }
    }

    /// Removes what an open began in the folder's place, which never
    /// opened (it has no version file), and renames `settingAside` back.
    private func putBack(_ settingAside: URL) throws(Journal.OpenFailure) {
        let manager = FileManager.default
        do {
            if exists(folder.lastPathComponent) {
                guard !manager.fileExists(atPath: versionFile.path(percentEncoded: false)) else {
                    throw Journal.OpenFailure.couldNotOpen
                }
                for name in ["journal.store", "journal.store-wal", "journal.store-shm"] {
                    let file = folder.appending(path: name)
                    if manager.fileExists(atPath: file.path(percentEncoded: false)) {
                        try manager.removeItem(at: file)
                    }
                }
                guard
                    try manager.contentsOfDirectory(atPath: folder.path(percentEncoded: false))
                        .isEmpty
                else { throw Journal.OpenFailure.couldNotOpen }
                try manager.removeItem(at: folder)
            }
            try manager.moveItem(at: settingAside, to: folder)
        } catch {
            throw StoreFolder(parent).whyUnavailable().map { .unavailable($0) } ?? .couldNotOpen
        }
    }

    private func exists(_ name: String) -> Bool {
        FileManager.default.fileExists(
            atPath: parent.appending(path: name).path(percentEncoded: false))
    }

    /// The name `settingAside` takes once the setting aside is done.
    private static func finishedName(of settingAside: String) -> String {
        guard let range = settingAside.range(of: "setting aside ") else { return settingAside }
        return settingAside.replacingCharacters(in: range, with: "set aside ")
    }

    /// `date` to the second, in this Mac's time zone, as Finder sorts it.
    private static func stamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        return formatter.string(from: date)
    }
}
