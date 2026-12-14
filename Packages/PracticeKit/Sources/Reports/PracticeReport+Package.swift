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
    /// one before as it was.
    public func write(to url: URL, recordings files: [UUID: URL] = [:]) throws {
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
            _ = try fileManager.replaceItemAt(url, withItemAt: package)
        } else {
            try fileManager.moveItem(at: package, to: url)
        }
    }

    /// The report or reply in the package at `url`.
    public static func read(from url: URL) throws -> PracticeReport {
        return try FileCoding.decoder.decode(
            PracticeReport.self, from: Data(contentsOf: url.appending(path: "report.json")))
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
