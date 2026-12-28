import Foundation
import Journal
import PracticeVocabulary
import Reports
import Synchronization
import Testing

/// A report's package on disk: the name it is saved or shared under, what
/// saving it puts there, and which versions' files it reads.
@MainActor
struct ReportFileTests {
    @Test(arguments: [
        // 6:49 PM on December 13 in Denver, the 14th in UTC
        ("America/Denver", 1_797_212_940.0, "Sam 2026-12-13.practicekit"),
        // 12:30 AM on December 14 in Auckland, the 13th in UTC
        ("Pacific/Auckland", 1_797_161_400.0, "Sam 2026-12-14.practicekit"),
    ])
    func aReportIsNamedForTheDayItIsWhereThePersonIs(
        zone: String, madeAt seconds: Double, name: String
    ) throws {
        // Arrange
        let timeZone = try #require(TimeZone(identifier: zone))

        // Act
        let fileName = PracticeReport.fileName(
            for: "Sam", madeAt: Date(timeIntervalSince1970: seconds), in: timeZone)

        // Assert
        #expect(fileName == name)
    }

    /// A slash would make a folder of the name's start, and a colon shows
    /// as a slash in the Finder.
    @Test(arguments: ["Sam/Alex", "Sam:Alex"])
    func aNameSavesAsOneFileWhateverThePersonsNameHoldsIt(person: String) throws {
        // Arrange: 6:49 PM on December 13 in Denver
        let denver = try #require(TimeZone(identifier: "America/Denver"))

        // Act
        let fileName = PracticeReport.fileName(
            for: person, madeAt: Date(timeIntervalSince1970: 1_797_212_940), in: denver)

        // Assert
        #expect(fileName == "Sam-Alex 2026-12-13.practicekit")
    }

    /// The person's name comes in the report, from someone else's Mac.
    @Test(arguments: ["Sam/Alex", "Sam:Alex"])
    func aReplySavesAsOneFileWhateverThePersonsNameHoldsIt(person: String) {
        // Act
        let fileName = PracticeReport.replyFileName(to: person)

        // Assert
        #expect(fileName == "Reply to Sam-Alex.practicekit")
    }

    private static let day = DateInterval(
        start: Date(timeIntervalSince1970: 1_796_040_000), duration: 86_400)

    /// Sam's report on `day`, carrying `takes`.
    private static func report(
        carrying takes: [PracticeReport.Recording] = []
    ) throws -> PracticeReport {
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        var report = try PracticeReport.make(from: journal, for: sam, in: day)
        report.recordings = takes
        return report
    }

    /// A take of Song A, an hour into `day`.
    private static func take() -> PracticeReport.Recording {
        PracticeReport.Recording(
            song: .init(id: SongID(), name: "Song A"), recordedAt: day.start + 3_600, speed: 1)
    }

    /// A new folder for one test, its take's sound in "take.flac".
    private static func folder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "ReportFile-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("a take".utf8).write(to: folder.appending(path: "take.flac"))
        return folder
    }

    private static func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
    }

    @Test func savingOverAReportLeavesNothingOfIt() throws {
        // Arrange: a report saved with a take, then one without
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let take = Self.take()
        let package = folder.appending(path: "Sam.practicekit")
        try Self.report(carrying: [take]).write(
            to: package, recordings: [take.id: folder.appending(path: "take.flac")])
        let second = try Self.report()

        // Act
        try second.write(to: package)

        // Assert: the second alone, the first's take gone with it
        #expect(try PracticeReport.read(from: package).id == second.id)
        #expect(!Self.exists(PracticeReport.file(of: take, in: package)))
    }

    /// A report's takes can take a while to copy, so the save runs away
    /// from the main actor, wherever it is asked for, and the window
    /// that asked goes on meanwhile.
    @Test func aSaveRunsAwayFromTheMainActor() async throws {
        // Arrange: a report saved with its take, to save over
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let take = Self.take()
        let package = folder.appending(path: "Sam.practicekit")
        let report = try Self.report(carrying: [take])
        let recordings = [take.id: folder.appending(path: "take.flac")]
        try report.write(to: package, recordings: recordings)
        // The save's replace, noting the thread it runs on.
        let onTheMainThread = Mutex<[Bool]>([])
        let replace: @Sendable (URL, URL) throws -> Void = { url, written in
            onTheMainThread.withLock { $0.append(Thread.isMainThread) }
            _ = try FileManager.default.replaceItemAt(url, withItemAt: written)
        }

        // Act
        try await report.writeInBackground(
            to: package, recordings: recordings, replaceItem: replace)

        // Assert: saved, away from the main thread
        #expect(onTheMainThread.withLock { $0 } == [false])
        #expect(try PracticeReport.read(from: package).id == report.id)
        #expect(Self.exists(PracticeReport.file(of: take, in: package)))
    }

    /// A take whose sound has gone fails the save partway, its other
    /// files written.
    @Test func aSaveThatFailsPartwayLeavesTheReportBeforeAsItWas() throws {
        // Arrange: a report saved with its take, then one whose take's
        // sound is gone
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let take = Self.take()
        let package = folder.appending(path: "Sam.practicekit")
        let first = try Self.report(carrying: [take])
        try first.write(to: package, recordings: [take.id: folder.appending(path: "take.flac")])
        let lost = Self.take()
        let second = try Self.report(carrying: [lost])

        // Act & Assert
        #expect(throws: (any Error).self) {
            try second.write(
                to: package, recordings: [lost.id: folder.appending(path: "gone.flac")])
        }

        // Assert: the first, with its take
        #expect(try PracticeReport.read(from: package).id == first.id)
        #expect(Self.exists(PracticeReport.file(of: take, in: package)))
    }

    /// On a volume that can't swap two items at once, FAT or exFAT, the
    /// system replaces in two moves, and a failure between them leaves the
    /// earlier package where the error says.
    @Test func aReplaceThatFailsBetweenItsMovesPutsTheReportBeforeBack() throws {
        // Arrange: a report saved with its take, and one saved over it
        // whose replace moves the first aside, then fails
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let take = Self.take()
        let package = folder.appending(path: "Sam.practicekit")
        let first = try Self.report(carrying: [take])
        try first.write(to: package, recordings: [take.id: folder.appending(path: "take.flac")])
        let aside = folder.appending(path: "Moved aside.practicekit")
        let second = try Self.report()

        // Act & Assert
        #expect(throws: CocoaError.self) {
            try second.write(to: package) { original, _ in
                try FileManager.default.moveItem(at: original, to: aside)
                throw CocoaError(
                    .fileWriteUnknown, userInfo: ["NSFileOriginalItemLocationKey": aside])
            }
        }

        // Assert: the first back where the person saved it, with its take
        #expect(try PracticeReport.read(from: package).id == first.id)
        #expect(Self.exists(PracticeReport.file(of: take, in: package)))
    }

    @Test func aSaveThatFailsPartwayLeavesNothingWhereNothingWas() throws {
        // Arrange: a report whose take's sound is gone
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let package = folder.appending(path: "Sam.practicekit")
        let lost = Self.take()
        let report = try Self.report(carrying: [lost])

        // Act & Assert
        #expect(throws: (any Error).self) {
            try report.write(
                to: package, recordings: [lost.id: folder.appending(path: "gone.flac")])
        }

        // Assert: no half package
        #expect(!Self.exists(package))
    }

    /// Sam's report on `day`, with a session in it, its file written in
    /// `folder` as `version` writes it. The release before version 2 kept
    /// no session's day nor end, so for version 1 the sessions keep neither.
    private static func reportFile(asVersion version: Int, in folder: URL) throws -> URL {
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: nil, steps: [(.warmUp, 10)], at: day.start + 3_600)
        try journal.finish(session, at: day.start + 4_200, pausedSeconds: 0)
        let days = DateInterval(start: day.start - 86_400, duration: 3 * 86_400)
        var report = try PracticeReport.make(from: journal, for: sam, in: days)
        try #require(report.sessions.count == 1)
        report.version = version
        let package = folder.appending(path: "Sam.practicekit")
        try report.write(to: package)
        guard version < 2 else { return package }
        try rewrite(package) { file in
            let sessions = file["sessions"] as? [[String: Any]] ?? []
            file["sessions"] = sessions.map {
                $0.filter { key, _ in key != "day" && key != "endedAt" }
            }
        }
        return package
    }

    /// Changes the JSON of the report in `package` as `change` says.
    private static func rewrite(_ package: URL, _ change: (inout [String: Any]) -> Void) throws {
        let json = package.appending(path: "report.json")
        var file = try #require(
            try JSONSerialization.jsonObject(with: Data(contentsOf: json)) as? [String: Any])
        change(&file)
        try JSONSerialization.data(withJSONObject: file).write(to: json)
    }

    /// Version 1 kept no session's day nor end; version 2 named songs by
    /// title alone, which two songs can share.
    @Test(arguments: [1, 2])
    func aReportAnEarlierVersionWroteIsRefusedAsOlderNamingItsPerson(version: Int) throws {
        // Arrange: Sam's report as an earlier release wrote it
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let package = try Self.reportFile(asVersion: version, in: folder)

        // Act & Assert
        #expect(throws: PracticeReport.OtherVersion.older(personName: "Sam")) {
            try PracticeReport.read(from: package)
        }
    }

    @Test(arguments: [PracticeReport.Kind.report, .reply])
    func aFileANewerVersionWroteIsRefusedAsNewer(kind: PracticeReport.Kind) throws {
        // Arrange: a report, or a reply to it, as the next version writes it
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        var file = try Self.report()
        if kind == .reply { file = file.reply(by: "Ms. Lee") }
        file.version = PracticeReport.currentVersion + 1
        let package = folder.appending(path: "Sam.practicekit")
        try file.write(to: package)

        // Act & Assert
        #expect(throws: PracticeReport.OtherVersion.newer(kind)) {
            try PracticeReport.read(from: package)
        }
    }

    @Test func aNewerFileIsRefusedBeforeTheRestOfItIsRead() throws {
        // Arrange: the next version's file of a kind this version has no
        // name for, its sessions in a form this one can't read
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let package = try Self.reportFile(asVersion: PracticeReport.currentVersion + 1, in: folder)
        try Self.rewrite(package) { file in
            file["kind"] = "lessonNotes"
            file["sessions"] = "in a newer form"
        }

        // Act & Assert
        #expect(throws: PracticeReport.OtherVersion.newer(nil)) {
            try PracticeReport.read(from: package)
        }
    }

    /// What every version 3 file holds, by where it is: the report's
    /// own, a session's or a step's.
    enum Required: String, CaseIterable, Sendable {
        case timeZone, historyBeganOn, recordings, takenBack, cleanInARow
        case practicedSeconds, help, ending
        case changes, reps, passages

        /// The keys of the JSON objects it's in: the report, each session
        /// or each step.
        func removed(from file: inout [String: Any]) {
            switch self {
            case .timeZone, .historyBeganOn, .recordings, .takenBack, .cleanInARow:
                file[rawValue] = nil
            case .practicedSeconds, .help, .ending:
                file["sessions"] = Self.sessions(of: file).map { $0.filter { $0.key != rawValue } }
            case .changes, .reps, .passages:
                file["sessions"] = Self.sessions(of: file).map { session in
                    var session = session
                    let steps = session["steps"] as? [[String: Any]] ?? []
                    session["steps"] = steps.map { $0.filter { $0.key != rawValue } }
                    return session
                }
            }
        }

        private static func sessions(of file: [String: Any]) -> [[String: Any]] {
            file["sessions"] as? [[String: Any]] ?? []
        }
    }

    /// Version 3 is the first a person's practice history writes after
    /// the fresh start, so nothing it holds is missing from a file made
    /// before it was kept: a file without it was damaged, or made by
    /// hand, and is refused rather than read as though it said nothing.
    @Test(arguments: Required.allCases)
    func aFileMissingWhatVersion3HoldsIsRefused(missing: Required) throws {
        // Arrange: Sam's report with a session of a step, then without
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let package = try Self.reportFile(asVersion: PracticeReport.currentVersion, in: folder)
        _ = try PracticeReport.read(from: package)
        try Self.rewrite(package) { missing.removed(from: &$0) }

        // Act & Assert
        #expect(throws: DecodingError.self) {
            try PracticeReport.read(from: package)
        }
    }

    /// Versions 1 and 2 named a goal's or a mark's song by title alone,
    /// which two songs can share.
    @Test(arguments: [1, 2])
    func aReplyAnEarlierVersionWroteIsRefusedAsOlderNamingItsReviewer(version: Int) throws {
        // Arrange: Ms. Lee's reply to Sam's report, as an earlier release
        // wrote it
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        var reply = try Self.report().reply(by: "Ms. Lee")
        reply.comments = [.init(sessionID: nil, day: nil, text: "Lovely tone")]
        reply.version = version
        let package = folder.appending(path: "Reply to Sam.practicekit")
        try reply.write(to: package)

        // Act & Assert
        #expect(throws: PracticeReport.OtherVersion.olderReply(reviewer: "Ms. Lee")) {
            try PracticeReport.read(from: package)
        }
    }
}

/// What a file another version of PracticeKit wrote says, and what to
/// do next.
struct ReportOtherVersionTests {
    /// A refusal, whether the app can check for updates, and what it says.
    struct Refusal: Sendable, CustomTestStringConvertible {
        let otherVersion: PracticeReport.OtherVersion
        let canCheckForUpdates: Bool
        let said: String

        var testDescription: String { "\(otherVersion), updates: \(canCheckForUpdates)" }
    }

    /// An older report's practice can't be shared again, as updating
    /// starts its person's practice history afresh: a new report holds
    /// what they practice from then on. An older reply's comments, goals
    /// and marks never arrive, so the person asks for what they need.
    private static let otherVersions: [Refusal] = [
        Refusal(
            otherVersion: .older(personName: "Sam"), canCheckForUpdates: true,
            said: "This report was made by an earlier PracticeKit, which this one can't read, "
                + "and the practice in it can't be shared again. Ask Sam to update PracticeKit "
                + "and share a new report: it holds what Sam practices from the update on."),
        Refusal(
            otherVersion: .older(personName: "Sam"), canCheckForUpdates: false,
            said: "This report was made by an earlier PracticeKit, which this one can't read, "
                + "and the practice in it can't be shared again. Ask Sam to update PracticeKit "
                + "and share a new report: it holds what Sam practices from the update on."),
        Refusal(
            otherVersion: .older(personName: ""), canCheckForUpdates: true,
            said: "This report was made by an earlier PracticeKit, which this one can't read, "
                + "and the practice in it can't be shared again. Ask the person who sent it to "
                + "update PracticeKit and share a new report: it holds what they practice from "
                + "the update on."),
        Refusal(
            otherVersion: .olderReply(reviewer: "Ms. Lee"), canCheckForUpdates: true,
            said: "This reply from Ms. Lee was made by an earlier PracticeKit, which this one "
                + "can't read, so none of its comments, goals or marks are here. Ask Ms. Lee to "
                + "update PracticeKit, then share a new report for them to reply to, and ask "
                + "for anything from this reply you still need."),
        Refusal(
            otherVersion: .olderReply(reviewer: "Ms. Lee"), canCheckForUpdates: false,
            said: "This reply from Ms. Lee was made by an earlier PracticeKit, which this one "
                + "can't read, so none of its comments, goals or marks are here. Ask Ms. Lee to "
                + "update PracticeKit, then share a new report for them to reply to, and ask "
                + "for anything from this reply you still need."),
        Refusal(
            otherVersion: .olderReply(reviewer: ""), canCheckForUpdates: true,
            said: "This reply was made by an earlier PracticeKit, which this one can't read, so "
                + "none of its comments, goals or marks are here. Ask the person who wrote it to "
                + "update PracticeKit, then share a new report for them to reply to, and ask "
                + "for anything from this reply you still need."),
        Refusal(
            otherVersion: .newer(.report), canCheckForUpdates: true,
            said: "This report is from a newer version of PracticeKit. Check for updates, then "
                + "open it again."),
        Refusal(
            otherVersion: .newer(.reply), canCheckForUpdates: true,
            said: "This reply is from a newer version of PracticeKit. Check for updates, then "
                + "open it again."),
        Refusal(
            otherVersion: .newer(nil), canCheckForUpdates: true,
            said: "This file is from a newer version of PracticeKit. Check for updates, then "
                + "open it again."),
        Refusal(
            otherVersion: .newer(.report), canCheckForUpdates: false,
            said: "This report is from a newer version of PracticeKit. Install the newest "
                + "PracticeKit to open it."),
    ]

    /// A newer file's sentence names Check for Updates only where the app
    /// offers it, as the journal screen's does.
    @Test(arguments: otherVersions)
    func aFileAnotherVersionWroteSaysWhatToDoNext(refusal: Refusal) {
        // Act
        let sentence = refusal.otherVersion.sentence(
            canCheckForUpdates: refusal.canCheckForUpdates)

        // Assert
        #expect(sentence == refusal.said)
    }
}
