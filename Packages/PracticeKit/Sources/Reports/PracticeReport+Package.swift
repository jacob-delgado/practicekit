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
    public func write(to url: URL, recordings files: [UUID: URL] = [:]) throws {
        try FileManager.default.createDirectory(
            at: url.appending(path: "recordings"), withIntermediateDirectories: true)
        for recording in recordings {
            guard let source = files[recording.id] else { continue }
            let destination = Self.file(of: recording, in: url)
            do {
                try FileManager.default.removeItem(at: destination)
            } catch let error as CocoaError where error.code == .fileNoSuchFile {
                // No earlier copy to replace.
            }
            try FileManager.default.copyItem(at: source, to: destination)
        }
        try FileCoding.encoder.encode(self).write(
            to: url.appending(path: "report.json"), options: .atomic)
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
        return "\(personName) \(day).\(fileExtension)"
    }
}
