import Foundation

/// A machine-learning model PracticeKit downloads once: a folder of files at a
/// pinned revision, each checked by size and SHA-256 before it is used.
///
/// Only this file can make one, so the compiler holds every address the app
/// downloads a model from to the ones written here: a case of `Published`,
/// which `all` lists and a test holds to NOTICE, or a test's stand-in's,
/// which never resolves.
public struct ModelAsset: Sendable, Equatable {
    /// One file of the model, as published at the pinned revision.
    public struct File: Sendable, Equatable {
        /// The path inside the model folder.
        public let path: String
        /// The exact size in bytes.
        public let size: Int64
        /// The SHA-256 of the contents, lowercase hex.
        public let sha256: String

        /// A file at `path` of `size` bytes with the given SHA-256.
        public init(path: String, size: Int64, sha256: String) {
            self.path = path
            self.size = size
            self.sha256 = sha256
        }
    }

    /// Why a model's address could not be formed.
    public enum Failure: Error, Equatable {
        /// The source and file path do not make a valid URL.
        case invalidSource(String)
    }

    /// The folder name the model is installed under.
    public let name: String
    /// Every file the model needs.
    public let files: [File]
    /// The address the files are published under, without a trailing slash.
    public var source: String { address }

    // Private, as the initializers are: an initializer in another file
    // could set a public stored address itself.
    private let address: String

    /// The total download size in bytes.
    public var totalSize: Int64 { files.reduce(0) { $0 + $1.size } }

    /// The address of one file.
    public func url(for file: File) throws -> URL {
        guard let url = URL(string: source + "/" + file.path) else {
            throw Failure.invalidSource(source + "/" + file.path)
        }
        return url
    }

    /// Every model the app downloads.
    package static let all = Published.allCases.map(ModelAsset.init)

    /// Demucs `htdemucs_ft` exported for Core AI by arraypress/stems-demucs,
    /// pinned to the revision the separation spike measured
    /// (`spikes/separation-compare/REPORT.md`). MIT licensed; see NOTICE.
    public static let htdemucsFT = ModelAsset(.htdemucsFT)

    /// A test's stand-in for a model, named `name`, whose `files` the test's
    /// own transport serves. Its address is on `.invalid`, a domain reserved
    /// never to resolve (RFC 6761), so it can't download from the network.
    public static func standIn(named name: String, files: [File]) -> ModelAsset {
        ModelAsset(standIn: name, files: files)
    }

    /// Each model the app downloads, its address written once, below.
    private enum Published: CaseIterable {
        case htdemucsFT
    }

    private init(_ model: Published) {
        switch model {
        case .htdemucsFT:
            name = "stems-htdemucs_ft-float32.aimodel"
            address =
                "https://huggingface.co/arraypress/stems-demucs/resolve/"
                + "fa4fdc9a42f22056055a046cf12c483f7558ca47/stems-htdemucs_ft-float32.aimodel"
            files = [
                File(
                    path: "metadata.json", size: 567,
                    sha256: "3149a07cb0a60a893f76bdd05819cf8b0345c68db57f3512fbeaf2f3534d9b06"),
                File(
                    path: "main.hash", size: 32,
                    sha256: "9fe6e2dc731037e81f2be630c05203dd8f4c7a2d6214d958a46acfabefdba8c4"),
                File(
                    path: "main.mlirb", size: 672_808_173,
                    sha256: "ae30bcb20fc51087c76b26be28aed738e1c7709d583416fd117c37aa12138079"),
            ]
        }
    }

    private init(standIn name: String, files: [File]) {
        self.name = name
        address = "https://example.invalid/" + name
        self.files = files
    }
}
