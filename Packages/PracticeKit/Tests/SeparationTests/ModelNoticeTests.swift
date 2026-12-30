import Foundation
import Separation
import Testing

/// NOTICE lists every model the app downloads, at the commit its address
/// pins, and no other, as the gates and the SBOM read its models
/// (`notice_models`, in `scripts/lib/notice.sh`). `ModelAsset.all` is
/// every model the app can download: only `ModelAsset.swift` can make
/// one, which the compiler holds, so no test can add one elsewhere.
struct ModelNoticeTests {
    @Test(arguments: ModelAsset.all)
    func pinsTheCommitItDownloads(model: ModelAsset) {
        // Arrange
        let address = model.source

        // Act
        let pinned = PinnedModel(address: address)

        // Assert
        #expect(pinned != nil, "\(address) pins no commit right after /resolve/")
    }

    @Test func noticeListsEveryModelTheAppDownloadsAtItsCommitAndNoOther() throws {
        // Arrange
        let listed = try NoticeModels()

        // Act
        let downloaded = ModelAsset.all.compactMap { PinnedModel(address: $0.source) }

        // Assert
        #expect(Set(downloaded) == Set(listed.models))
    }
}

/// A model as NOTICE names it: the repository it is published in, and the
/// commit the app downloads it at.
private struct PinnedModel: Hashable {
    let repository: String
    let revision: String
}

extension PinnedModel {
    /// The model a Hugging Face address names,
    /// `https://huggingface.co/<owner>/<name>/resolve/<commit>/...`: nil
    /// when what follows `/resolve/` isn't a commit but a branch or a tag,
    /// which can move, or when the address isn't on Hugging Face, where
    /// the SBOM names models (`pkg:huggingface`).
    init?(address: String) {
        let parts = address.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count > 7, parts[0] == "https:", parts[1].isEmpty,
            parts[2] == "huggingface.co", parts[5] == "resolve",
            parts[6].count == 40, parts[6].allSatisfy({ "0123456789abcdef".contains($0) })
        else { return nil }
        self.init(repository: parts[0...4].joined(separator: "/"), revision: String(parts[6]))
    }
}

/// The models the repository's NOTICE lists, as `notice_models` reads them.
private struct NoticeModels {
    let models: [PinnedModel]

    init(file: StaticString = #filePath) throws {
        let root = URL(filePath: "\(file)").deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        models = try Self.read(in: root)
            .split(separator: "\n")
            .map { line in
                let fields = line.split(separator: "\u{1F}", omittingEmptySubsequences: false)
                return PinnedModel(
                    repository: String(fields[0]),
                    revision: fields.count > 1 ? String(fields[1]) : "")
            }
    }

    private static func read(in folder: URL) throws -> String {
        let process = Process()
        process.executableURL = URL(filePath: "/bin/bash")
        process.arguments = [
            "-e", "-o", "pipefail", "-c", "source scripts/lib/notice.sh; notice_models NOTICE",
        ]
        process.currentDirectoryURL = folder
        let output = Pipe()
        process.standardOutput = output
        try process.run()
        let read = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        try #require(process.terminationStatus == 0, "notice_models failed")
        return try #require(String(bytes: read, encoding: .utf8), "notice_models' reading is UTF-8")
    }
}
