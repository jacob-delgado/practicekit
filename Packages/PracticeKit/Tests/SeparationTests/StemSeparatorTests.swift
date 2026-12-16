import Audio
import Foundation
import Library
import PracticeVocabulary
import Separation
import Testing

/// The separator needs the 673 MB model, which CI never downloads. Without it,
/// only the missing-model path runs; set PRACTICEKIT_SEPARATION_MODEL to an
/// installed model folder to run the separation itself.
struct StemSeparatorTests {
    private static let model = ProcessInfo.processInfo.environment["PRACTICEKIT_SEPARATION_MODEL"]

    @Test func aMissingModelIsReportedAsUnavailable() async throws {
        // Arrange
        let missing = FileManager.default.temporaryDirectory.appending(
            path: "no-such-\(UUID().uuidString).aimodel")

        // Act & Assert
        await #expect(throws: StemSeparator.Failure.modelUnavailable) {
            _ = try await StemSeparator(model: missing)
        }
    }

    /// A Stop while the model loads must read as a stop: taken as a damaged
    /// model, the import screen deletes the 673 MB model it just downloaded.
    @Test func aLoadGivenUpIsAStopNotAnUnavailableModel() async throws {
        // Arrange
        let missing = FileManager.default.temporaryDirectory.appending(
            path: "no-such-\(UUID().uuidString).aimodel")

        // Act: a Stop pressed as the load begins
        let load = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            _ = try await StemSeparator(model: missing)
        }

        // Assert
        await #expect(throws: CancellationError.self) { try await load.value }
    }

    @Test(.enabled(if: model != nil, "PRACTICEKIT_SEPARATION_MODEL is not set"))
    func aSongComesBackAsFourStemsOfItsOwnLengthAndRate() async throws {
        // Arrange
        let separator = try await StemSeparator(
            model: URL(fileURLWithPath: try #require(Self.model)))
        let frames = 48_000 * 3
        let tone = (0..<frames).map { 0.3 * sin(Float($0) * 2 * .pi * 196 / 48_000) }
        let song = AudioSamples(channels: [tone, tone], sampleRate: 48_000)

        // Act
        let stems = try await separator.separate(song)

        // Assert
        #expect(Set(stems.keys) == Set(Stem.allCases))
        #expect(stems.values.allSatisfy { $0.frameCount == frames && $0.sampleRate == 48_000 })
    }
}
