import Audio
import Foundation
import Testing

/// A FLAC file's comments, read and set without decoding its audio, and
/// checked here against the format itself, as any player reads it.
struct FLACCommentsTests {
    /// A folder of its own for one test's files, so a test sees all a
    /// write left in it.
    private static func makeFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "FLACCommentsTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// A second of a tone in FLAC, written by Core Audio as the app
    /// writes its stems, in `folder`.
    private static func writeFLAC(in folder: URL) throws -> URL {
        let file = folder.appending(path: "tone.flac")
        let tone = (0..<44_100).map { Float(0.25 * sin(Double($0) * 2 * .pi * 440 / 44_100)) }
        try AudioFile.write(
            AudioSamples(channels: [tone, tone.map { $0 / 2 }], sampleRate: 44_100), to: file,
            as: .flac)
        return file
    }

    /// One of a FLAC's metadata blocks, as the format lays it out.
    private struct Block: Equatable {
        let type: UInt8
        let isLast: Bool
        let body: [UInt8]
    }

    /// The metadata blocks of the FLAC `file`: `fLaC`, then blocks each
    /// headed by a byte (the last block's flag and its type) and a
    /// 24-bit big-endian length.
    private static func blocks(of file: URL) throws -> [Block] {
        let bytes = [UInt8](try Data(contentsOf: file))
        try #require(bytes.starts(with: Array("fLaC".utf8)))
        var blocks: [Block] = []
        var offset = 4
        while blocks.last?.isLast != true {
            try #require(offset + 4 <= bytes.count)
            let length =
                Int(bytes[offset + 1]) << 16 | Int(bytes[offset + 2]) << 8
                | Int(bytes[offset + 3])
            try #require(offset + 4 + length <= bytes.count)
            blocks.append(
                Block(
                    type: bytes[offset] & 0x7F, isLast: bytes[offset] & 0x80 != 0,
                    body: Array(bytes[(offset + 4)..<(offset + 4 + length)])))
            offset += 4 + length
        }
        return blocks
    }

    /// The comments in the FLAC `file`'s VORBIS_COMMENT block (type 4):
    /// its vendor, then each `FIELD=value`, every length 32-bit
    /// little-endian; none without the block.
    private static func comments(in file: URL) throws -> [String] {
        guard let body = try blocks(of: file).first(where: { $0.type == 4 })?.body else {
            return []
        }
        func length(at offset: Int) -> Int {
            (0..<4).reduce(0) { $0 | Int(body[offset + $1]) << (8 * $1) }
        }
        var offset = 4 + length(at: 0)
        let count = length(at: offset)
        offset += 4
        var comments: [String] = []
        for _ in 0..<count {
            let size = length(at: offset)
            comments.append(
                try #require(
                    String(bytes: body[(offset + 4)..<(offset + 4 + size)], encoding: .utf8)))
            offset += 4 + size
        }
        return comments
    }

    /// `file` with its VORBIS_COMMENT block taken out, the block before
    /// it marked last if it was, as a FLAC written without one is.
    private static func removeComments(from file: URL) throws {
        let blocks = try blocks(of: file)
        var bytes = Array("fLaC".utf8)
        let kept = blocks.filter { $0.type != 4 }
        for (index, block) in kept.enumerated() {
            let last: UInt8 = index == kept.count - 1 ? 0x80 : 0
            let length = block.body.count
            bytes += [last | block.type, UInt8(length >> 16), UInt8(length >> 8 & 0xFF)]
            bytes += [UInt8(length & 0xFF)] + block.body
        }
        let audio = try Data(contentsOf: file).dropFirst(
            4 + blocks.reduce(0) { $0 + 4 + $1.body.count })
        try (Data(bytes) + audio).write(to: file)
    }

    @Test func aFieldSetIsReadBackAndTheAudioIsAsItWas() throws {
        // Arrange
        let folder = try Self.makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = try Self.writeFLAC(in: folder)
        let audio = try AudioFile.load(file)
        let blocksBefore = try Self.blocks(of: file)
        let commentsBefore = try Self.comments(in: file)

        // Act
        try FLACComments.set("PRACTICEKIT_TEST", to: "-1.234 dB", in: file)

        // Assert: read back, among the comments Core Audio wrote, every
        // other block as it was, the last marked, the audio the same and
        // nothing left beside the file
        #expect(try FLACComments.value(of: "PRACTICEKIT_TEST", in: file) == "-1.234 dB")
        #expect(try Self.comments(in: file) == commentsBefore + ["PRACTICEKIT_TEST=-1.234 dB"])
        let blocksAfter = try Self.blocks(of: file)
        #expect(blocksAfter.map(\.type) == blocksBefore.map(\.type))
        #expect(
            blocksAfter.filter { $0.type != 4 }.map(\.body)
                == blocksBefore.filter { $0.type != 4 }.map(\.body))
        #expect(
            blocksAfter.map(\.isLast) == blocksAfter.indices.map { $0 == blocksAfter.count - 1 })
        #expect(try AudioFile.load(file).channels == audio.channels)
        #expect(
            try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))
                == ["tone.flac"])
    }

    @Test func aFieldSetAgainReplacesItsValueWhateverItsCase() throws {
        // Arrange
        let folder = try Self.makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = try Self.writeFLAC(in: folder)
        try FLACComments.set("PRACTICEKIT_TEST", to: "1", in: file)
        try FLACComments.set("OTHER", to: "kept", in: file)

        // Act
        try FLACComments.set("practicekit_test", to: "2", in: file)

        // Assert
        #expect(try FLACComments.value(of: "PRACTICEKIT_TEST", in: file) == "2")
        #expect(try FLACComments.value(of: "OTHER", in: file) == "kept")
        let named = try Self.comments(in: file).filter {
            $0.uppercased().hasPrefix("PRACTICEKIT_TEST=")
        }
        #expect(named == ["practicekit_test=2"])
    }

    @Test func aFLACWithoutCommentsIsGivenThem() throws {
        // Arrange
        let folder = try Self.makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = try Self.writeFLAC(in: folder)
        let audio = try AudioFile.load(file)
        try Self.removeComments(from: file)
        let typesBefore = try Self.blocks(of: file).map(\.type)

        // Act
        try FLACComments.set("PRACTICEKIT_TEST", to: "-0.500 dB", in: file)

        // Assert
        #expect(try FLACComments.value(of: "PRACTICEKIT_TEST", in: file) == "-0.500 dB")
        let blocks = try Self.blocks(of: file)
        #expect(blocks.map(\.type).filter { $0 != 4 } == typesBefore)
        #expect(blocks.filter { $0.type == 4 }.count == 1)
        #expect(blocks.map(\.isLast) == blocks.indices.map { $0 == blocks.count - 1 })
        #expect(try AudioFile.load(file).channels == audio.channels)
    }

    @Test func aFieldNotThereReadsNil() throws {
        // Arrange
        let folder = try Self.makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = try Self.writeFLAC(in: folder)
        try FLACComments.set("OTHER", to: "value", in: file)

        // Act
        let value = try FLACComments.value(of: "PRACTICEKIT_TEST", in: file)

        // Assert
        #expect(value == nil)
    }

    @Test func aFLACWithoutCommentsReadsNil() throws {
        // Arrange
        let folder = try Self.makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = try Self.writeFLAC(in: folder)
        try Self.removeComments(from: file)

        // Act
        let value = try FLACComments.value(of: "PRACTICEKIT_TEST", in: file)

        // Assert
        #expect(value == nil)
    }

    @Test func aFileThatIsntFLACIsRefusedAndLeftAsItWas() throws {
        // Arrange
        let folder = try Self.makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "tone.flac")
        try Data("not audio".utf8).write(to: file)

        // Act & Assert
        #expect(throws: FLACComments.Failure.notFLAC) {
            try FLACComments.value(of: "PRACTICEKIT_TEST", in: file)
        }
        #expect(throws: FLACComments.Failure.notFLAC) {
            try FLACComments.set("PRACTICEKIT_TEST", to: "1", in: file)
        }
        #expect(try Data(contentsOf: file) == Data("not audio".utf8))
    }

    @Test func aFLACCutShortInItsMetadataIsRefused() throws {
        // Arrange: cut inside its first block
        let folder = try Self.makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = try Self.writeFLAC(in: folder)
        try Data(contentsOf: file).prefix(20).write(to: file)

        // Act & Assert
        #expect(throws: FLACComments.Failure.cutShort) {
            try FLACComments.value(of: "PRACTICEKIT_TEST", in: file)
        }
        #expect(throws: FLACComments.Failure.cutShort) {
            try FLACComments.set("PRACTICEKIT_TEST", to: "1", in: file)
        }
    }

    @Test func commentsTooLongForABlockAreRefusedAndTheFileLeftAsItWas() throws {
        // Arrange
        let folder = try Self.makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = try Self.writeFLAC(in: folder)
        let before = try Data(contentsOf: file)

        // Act & Assert: a block holds less than 16 MiB
        #expect(throws: FLACComments.Failure.tooLong) {
            try FLACComments.set(
                "PRACTICEKIT_TEST", to: String(repeating: "a", count: 1 << 24), in: file)
        }
        #expect(try Data(contentsOf: file) == before)
    }
}
