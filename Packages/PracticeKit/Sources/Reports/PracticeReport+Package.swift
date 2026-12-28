import Foundation
import Journal

/// A report's package on disk: its name, and what saving it puts there.
extension PracticeReport {
    /// The file of `recording` in the package at `package`, named by its
    /// identity alone.
    public static func file(of recording: Recording, in package: URL) -> URL {
        package.appending(path: "recordings/\(recording.id.uuidString).flac")
    }

    /// Writes the package at `url`: `report.json`, and in `recordings/` a copy
    /// of each listed recording's file from `files` (by its identity).
    ///
    /// Written whole in the system's folder for replacements on `url`'s
    /// volume, then put in place of what was at `url`, so a package saved
    /// over keeps nothing of the one before, such as the takes the person
    /// chose to leave out this time, and one that fails partway leaves the
    /// one before as it was. `replaceItem` puts the package written, its
    /// second URL, in place of the one at its first: the system's replace,
    /// unless a test stands in for a volume where that fails partway.
    public func write(
        to url: URL, recordings files: [UUID: URL] = [:],
        replaceItem: (URL, URL) throws -> Void = {
            _ = try FileManager.default.replaceItemAt($0, withItemAt: $1)
        }
    ) throws {
        try writeWhole(to: url, recordings: files, replaceItem: replaceItem)
    }

    /// Writes the package at `url` as ``write(to:recordings:replaceItem:)``
    /// does, away from the caller's actor: the takes' files can take a while to
    /// copy, and the window that saves goes on meanwhile.
    @concurrent
    public func writeInBackground(
        to url: URL, recordings files: [UUID: URL] = [:],
        replaceItem: @escaping @Sendable (URL, URL) throws -> Void = {
            _ = try FileManager.default.replaceItemAt($0, withItemAt: $1)
        }
    ) async throws {
        try writeWhole(to: url, recordings: files, replaceItem: replaceItem)
    }

    /// The package written whole in the system's folder for replacements,
    /// then put in place of what was at `url`.
    private func writeWhole(
        to url: URL, recordings files: [UUID: URL], replaceItem: (URL, URL) throws -> Void
    ) throws {
        let fileManager = FileManager.default
        let staging = try fileManager.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: url, create: true)
        defer {
            do {
                try fileManager.removeItem(at: staging)
            } catch {
                // Left among the system's temporary items, which it clears
                // itself; the package is written or not either way.
            }
        }
        let package = staging.appending(path: url.lastPathComponent)
        try fileManager.createDirectory(
            at: package.appending(path: "recordings"), withIntermediateDirectories: true)
        for recording in recordings {
            guard let source = files[recording.id] else { continue }
            try fileManager.copyItem(at: source, to: Self.file(of: recording, in: package))
        }
        try FileCoding.encoder.encode(self).write(to: package.appending(path: "report.json"))
        if fileManager.fileExists(atPath: url.path(percentEncoded: false)) {
            do {
                try replaceItem(url, package)
            } catch {
                Self.putBack(after: error, at: url)
                throw error
            }
        } else {
            try fileManager.moveItem(at: package, to: url)
        }
    }

    /// Puts the package a failed replace moved aside back at `url`, where
    /// the person saved it. On a volume that can't swap two items at once
    /// (FAT, exFAT), the system replaces in two moves, and a failure
    /// between them leaves the earlier package in a temporary folder,
    /// named in the error.
    private static func putBack(after error: Error, at url: URL) {
        let fileManager = FileManager.default
        // The key's name as NSFileManager.h documents it; the SDK has no
        // constant for it.
        let movedAside = "NSFileOriginalItemLocationKey"
        guard
            let aside = (error as NSError).userInfo[movedAside] as? URL,
            !fileManager.fileExists(atPath: url.path(percentEncoded: false))
        else { return }
        do {
            try fileManager.moveItem(at: aside, to: url)
        } catch {
            // The save's own failure is what the caller is told: the
            // volume that refused the replace refused this move too.
        }
    }

    /// The report or reply in the package at `url`. Its version and kind
    /// are read before the rest, so a file another version of PracticeKit
    /// made is refused as such (``OtherVersion``), never read with its
    /// meaning lost: one newer than ``currentVersion``, and one older than
    /// this one reads, of any kind. A file that isn't a report or reply,
    /// or is damaged, throws the decoder's error.
    public static func read(from url: URL) throws -> PracticeReport {
        let data = try Data(contentsOf: url.appending(path: "report.json"))
        try FileCoding.decoder.decode(FileHeader.self, from: data).refuseAnotherVersion()
        return try FileCoding.decoder.decode(PracticeReport.self, from: data)
    }

    /// The name `personName`'s report made at `date` is saved or shared
    /// under: their name and the day it is where they are, as "Sam
    /// 2026-12-13.practicekit". ISO 8601 alone says the day in UTC,
    /// already tomorrow on an evening in the Americas.
    public static func fileName(
        for personName: String, madeAt date: Date, in timeZone: TimeZone
    ) -> String {
        let day = date.formatted(Date.ISO8601FormatStyle(timeZone: timeZone).year().month().day())
        return "\(inFileName(personName)) \(day).\(fileExtension)"
    }

    /// The name a reply to `personName`'s report is saved under, as
    /// "Reply to Sam.practicekit".
    public static func replyFileName(to personName: String) -> String {
        "Reply to \(inFileName(personName)).\(fileExtension)"
    }

    /// `personName` as a file name holds it: a slash or colon becomes a
    /// hyphen, since a slash would make a folder of the name's start and
    /// the Finder shows a colon as a slash.
    private static func inFileName(_ personName: String) -> String {
        personName.replacing(/[\/:]/, with: "-")
    }
}

extension PracticeReport {
    /// A report or reply another version of PracticeKit made, which this
    /// one can't read: refused before the rest of the file is read.
    public enum OtherVersion: Error, Equatable, Sendable {
        /// A report an earlier PracticeKit made of `personName`'s practice,
        /// in a form this one no longer reads.
        case older(personName: String)
        /// A reply `reviewer` wrote with an earlier PracticeKit, in a form
        /// this one no longer reads.
        case olderReply(reviewer: String)
        /// A file a newer PracticeKit made: a report, a reply, or nil for a
        /// kind this version has no name for.
        case newer(Kind?)

        /// What the person opening it is told, with what to do next. An
        /// older report's practice can't be shared again, as updating
        /// starts its person's practice history afresh: a new report holds
        /// what they practice from then on. None of an older reply's
        /// comments, goals or marks arrive: its reviewer updates and
        /// replies to a new report, as theirs can't open the old one
        /// either, and is asked for what is still needed. A newer file
        /// opens once this PracticeKit is updated, by Check for Updates
        /// where the app offers it, as the journal screen says. An empty
        /// name is said as who sent or wrote it.
        public func sentence(canCheckForUpdates: Bool) -> String {
            switch self {
            case .older(let personName):
                "This report was made by an earlier PracticeKit, which this one can't read, and "
                    + "the practice in it can't be shared again. "
                    + (personName.isEmpty
                        ? "Ask the person who sent it to update PracticeKit and share a new "
                            + "report: it holds what they practice from the update on."
                        : "Ask \(personName) to update PracticeKit and share a new report: it "
                            + "holds what \(personName) practices from the update on.")
            case .olderReply(let reviewer):
                (reviewer.isEmpty ? "This reply" : "This reply from \(reviewer)")
                    + " was made by an earlier PracticeKit, which this one can't read, so none of "
                    + "its comments, goals or marks are here. Ask "
                    + (reviewer.isEmpty ? "the person who wrote it" : reviewer)
                    + " to update PracticeKit, then share a new report for them to reply to, and "
                    + "ask for anything from this reply you still need."
            case .newer(let kind):
                "This \(Self.name(of: kind)) is from a newer version of PracticeKit. "
                    + (canCheckForUpdates
                        ? "Check for updates, then open it again."
                        : "Install the newest PracticeKit to open it.")
            }
        }

        /// What a file of `kind` is called in a sentence.
        private static func name(of kind: Kind?) -> String {
            switch kind {
            case .report: "report"
            case .reply: "reply"
            case nil: "file"
            }
        }
    }
}

/// What a file says of itself, read before the rest: its format's version,
/// its kind, whose report it is and who replied. Kind and names may be
/// missing or named otherwise in a file a newer version made.
private struct FileHeader: Decodable {
    /// The oldest version this one reads, of a report or a reply: an
    /// earlier one names its songs by title alone, which two songs can
    /// share.
    private static let oldest = 3

    let version: Int
    let kind: String?
    let personName: String?
    let reviewer: String?

    /// Refuses the file when another version made it: a newer one,
    /// whatever its kind, or one older than this one reads.
    func refuseAnotherVersion() throws(PracticeReport.OtherVersion) {
        let kind = self.kind.flatMap(PracticeReport.Kind.init(rawValue:))
        if version > PracticeReport.currentVersion { throw .newer(kind) }
        guard version < Self.oldest else { return }
        switch kind {
        case .report: if let personName { throw .older(personName: personName) }
        case .reply: if let reviewer { throw .olderReply(reviewer: reviewer) }
        case nil: return
        }
    }
}
