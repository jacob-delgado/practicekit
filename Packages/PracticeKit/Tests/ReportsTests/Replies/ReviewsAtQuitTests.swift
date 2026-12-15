import Foundation
import Reports
import Testing

/// The replies Quit asks about: a closed window's reply that couldn't be
/// kept is held to try again, but never over a window opened on its
/// report since, whose reply goes on from what was kept and is the newer.
@MainActor
struct ReviewsAtQuitTests {
    private static let monday = OpenedReport.monday

    /// A window on `opened`'s report with a comment written that couldn't
    /// be kept: the replies' folder is blocked until the caller frees it.
    private static func notKept(_ opened: OpenedReport) throws -> ReviewModel {
        let model = opened.model()
        model.read()
        try "in the way".write(to: opened.drafts.folder, atomically: true, encoding: .utf8)
        model.draft[day: monday] = "Lovely tone."
        model.keepWhatWaits()
        return model
    }

    @Test func aClosedReplyNotKeptIsLetGoOnceItsReportOpensAgain() throws {
        // Arrange: closed with Close Anyway, then the folder freed
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        var reviews = ReviewsAtQuit()
        let closed = try Self.notKept(opened)
        reviews.join(closed)
        reviews.closed(closed)
        let heldOnClosing = reviews.all.contains { $0 === closed }
        try FileManager.default.removeItem(at: opened.drafts.folder)

        // Act: the report opens again, in a new window
        let reopened = opened.model()
        reopened.read()
        reviews.join(reopened)

        // Assert: Quit tries only the newer window's
        #expect(heldOnClosing)
        #expect(reviews.all.map(ObjectIdentifier.init) == [ObjectIdentifier(reopened)])
    }

    @Test func aReplyNotKeptClosedWhileAnotherWindowShowsItsReportIsNotHeld() throws {
        // Arrange: two windows on the report, the first's reply not kept
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        var reviews = ReviewsAtQuit()
        let other = opened.model()
        other.read()
        reviews.join(other)
        let closing = try Self.notKept(opened)
        reviews.join(closing)

        // Act
        reviews.closed(closing)

        // Assert
        #expect(reviews.all.map(ObjectIdentifier.init) == [ObjectIdentifier(other)])
    }

    @Test func aClosedReplyNotKeptIsHeldWhileNoWindowShowsItsReport() throws {
        // Arrange
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        var reviews = ReviewsAtQuit()
        let closing = try Self.notKept(opened)
        reviews.join(closing)

        // Act
        reviews.closed(closing)

        // Assert: still asked about, and tried again, at Quit
        #expect(reviews.all.map(ObjectIdentifier.init) == [ObjectIdentifier(closing)])
        #expect(reviews.showing.isEmpty)
    }
}
