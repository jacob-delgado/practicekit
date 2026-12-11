#if DEBUG
    import AVFoundation
    import Audio
    import Foundation
    import Library
    import Pipeline
    import Separation

    /// Importing under UI test, without the 673 MB model.
    ///
    /// `PRACTICEKIT_UI_TEST_IMPORT="Song D;Song E"` names songs the app writes
    /// as short tones into its own temporary folder (the test runner's sandbox
    /// cannot hand it files) and queues for import at launch; "Notes.pdf"
    /// is a file that isn't a song. Separation is a
    /// stand-in that returns quieter copies of the song, and the model counts
    /// as installed.
    @MainActor
    enum UITestImport {
        static let variable = "PRACTICEKIT_UI_TEST_IMPORT"

        /// A model with no files, which "downloads" at once without the
        /// network, and a stand-in separator.
        static func separationModel() -> SeparationModel {
            let root = FileManager.default.temporaryDirectory
                .appending(path: "PracticeKitUITestModels-\(UUID().uuidString)")
            return SeparationModel(
                store: ModelStore(root: root),
                asset: ModelAsset(
                    name: "stand-in.aimodel", source: "https://example.invalid", files: [])
            ) { _ in CopySeparator() }
        }

        /// The files to queue at launch, written now.
        static func files(from environment: [String: String]) -> [URL] {
            guard let spec = environment[variable] else { return [] }
            let folder = FileManager.default.temporaryDirectory
                .appending(path: "PracticeKitUITestImports-\(UUID().uuidString)")
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            return spec.split(separator: ";").compactMap { write(String($0), in: folder) }
        }

        /// Writes the file `entry` names: "Name" a two-second tone,
        /// "Name@22050" one at that sample rate, and a name with an
        /// extension ("Notes.pdf") a file of text, which isn't a song.
        private static func write(_ entry: String, in folder: URL) -> URL? {
            guard URL(filePath: entry).pathExtension.isEmpty else {
                let file = folder.appending(path: entry)
                return (try? Data("Not a song".utf8).write(to: file)) == nil ? nil : file
            }
            let parts = entry.split(separator: "@")
            let rate = parts.count > 1 ? Double(parts[1]) ?? 44_100 : 44_100
            let file = folder.appending(path: "\(parts[0]).wav")
            return (try? writeTone(to: file, sampleRate: rate)) == nil ? nil : file
        }

        private static func writeTone(to file: URL, sampleRate: Double) throws {
            let frames = AVAudioFrameCount(2 * sampleRate)
            guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2),
                let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
                let data = buffer.floatChannelData
            else { throw CocoaError(.featureUnsupported) }
            buffer.frameLength = frames
            for frame in 0..<Int(frames) {
                let sample = Float(0.3 * sin(2 * .pi * 196 * Double(frame) / sampleRate))
                data[0][frame] = sample
                data[1][frame] = sample
            }
            try AVAudioFile(forWriting: file, settings: format.settings).write(from: buffer)
        }
    }

    /// Splits a song into four quieter copies of itself.
    private struct CopySeparator: StemSeparating {
        func separate(
            _ audio: AudioSamples, progress: @escaping @Sendable (Double) -> Void
        ) async throws -> [Stem: AudioSamples] {
            progress(1)
            let quieter = audio.channels.map { $0.map { $0 / 4 } }
            return Dictionary(
                uniqueKeysWithValues: Stem.allCases.map {
                    ($0, AudioSamples(channels: quieter, sampleRate: audio.sampleRate))
                })
        }
    }
#endif
