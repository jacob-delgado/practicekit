import Foundation

/// A review window's reply by each reviewer chosen while it's open, each
/// kept for the window's life: choosing a reviewer again goes on with
/// their reply as written, even what couldn't be kept, which a reply read
/// afresh would lose.
@MainActor
public final class RepliesByReviewer {
    private let url: URL
    private let readReport: (URL) throws -> PracticeReport
    private let library: URL?
    private var replies: [String: ReviewModel] = [:]

    /// The replies to the report at `url`, read by `readReport`, each
    /// reviewer's kept in their own folder in `library`: none in a
    /// preview, which keeps no replies.
    public init(
        url: URL, readReport: @escaping (URL) throws -> PracticeReport, library: URL?
    ) {
        self.url = url
        self.readReport = readReport
        self.library = library
    }

    /// `reviewer`'s reply: the one the window showed before, if they were
    /// chosen before.
    public func reply(by reviewer: String) -> ReviewModel {
        if let shown = replies[reviewer] { return shown }
        let reply = ReviewModel(
            url: url, readReport: readReport,
            drafts: library.map { ReplyDrafts(inLibrary: $0, reviewer: reviewer) })
        replies[reviewer] = reply
        return reply
    }
}
