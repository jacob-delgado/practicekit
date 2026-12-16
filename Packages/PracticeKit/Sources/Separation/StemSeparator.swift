import Audio
import Foundation
import Library
import PracticeVocabulary
import VocalIsolation

/// Splits a song into drums, bass, other and vocals with Demucs `htdemucs_ft`
/// on the GPU through Core AI (swift-vocal-isolation, MIT; see NOTICE).
public final class StemSeparator: Sendable {
    /// Why a song could not be separated.
    public enum Failure: Error, Equatable {
        /// The model folder is missing or Core AI could not load it. Installing
        /// the model again (``ModelStore``) is the recovery.
        case modelUnavailable
        /// The song has no audio to separate.
        case emptyAudio
        /// The model ran but did not produce the four stems.
        case separationFailed
    }

    private let separator: DemucsSeparator

    /// A separator using the installed model folder at `model`. A load
    /// given up throws `CancellationError`, so a Stop is never taken for a
    /// damaged model, which the app would delete.
    public init(model: URL) async throws {
        do {
            separator = try await DemucsSeparator(
                contentsOf: model, computeUnit: .gpu, verifying: true)
        } catch _ where Task.isCancelled {
            throw CancellationError()
        } catch {
            throw Failure.modelUnavailable
        }
    }

    /// Separates `audio`, reporting progress from 0 to 1, and returns each
    /// stem at the input's sample rate and length. Cancelling the task stops
    /// between chunks.
    public func separate(
        _ audio: AudioSamples, progress: @escaping @Sendable (Double) -> Void = { _ in }
    ) async throws -> [Stem: AudioSamples] {
        guard audio.frameCount > 0 else { throw Failure.emptyAudio }
        let result: DemucsSeparator.Stems
        do {
            result = try await separator.separate(
                audio.channels, sampleRate: audio.sampleRate, progress: progress)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw Failure.separationFailed
        }
        return try Self.stems(from: result)
    }

    private static func stems(from result: DemucsSeparator.Stems) throws -> [Stem: AudioSamples] {
        var stems: [Stem: AudioSamples] = [:]
        for stem in Stem.allCases {
            guard let channels = result[stem.rawValue] else { throw Failure.separationFailed }
            stems[stem] = AudioSamples(channels: channels, sampleRate: result.sampleRate)
        }
        return stems
    }
}
