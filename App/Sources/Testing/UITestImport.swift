import PracticeVocabulary

#if DEBUG
    import AVFoundation
    import Audio
    import Foundation
    import Library
    import Pipeline
    import Separation
    import Synchronization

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
        /// `PRACTICEKIT_UI_TEST_IMPORT_HOLDS=separation` holds each song
        /// separating until it is stopped, so the next one waits its turn;
        /// `separation-slow` separates each song over about six seconds;
        /// `separation-slow-to-stop` holds each song separating, and takes
        /// a minute to stop;
        /// `tracks-caught-aside` has a crash catch a song's tracks aside as
        /// an earlier run separated it again, for the window to put back as
        /// it opens;
        /// `separator-wont-start-once` fails the model's first load, as a
        /// separator that won't start, and loads it after;
        /// `model-download` holds the model downloading until cancelled;
        /// `model-missing` leaves the model missing as the app opens, until
        /// the person downloads it; `model-download-fails` leaves it
        /// missing too, and its download fails.
        static let holdsVariable = "PRACTICEKIT_UI_TEST_IMPORT_HOLDS"

        /// Whether the model is downloaded as the app opens, as it is
        /// unless the test has it missing.
        static var downloadsTheModelAtLaunch: Bool {
            let holds = ProcessInfo.processInfo.environment[holdsVariable]
            return holds != "model-missing" && holds != "model-download-fails"
        }

        /// A model with no files, which "downloads" at once without the
        /// network, and a stand-in separator.
        static func separationModel() -> SeparationModel {
            let root = FileManager.default.temporaryDirectory
                .appending(path: "PracticeKitUITestModels-\(UUID().uuidString)")
            let holds = ProcessInfo.processInfo.environment[holdsVariable]
            let transport: (any DownloadTransport)? =
                switch holds {
                case "model-download": HeldTransport()
                case "model-download-fails": FailingTransport()
                default: nil
                }
            return SeparationModel(
                store: transport.map { ModelStore(root: root, transport: $0) }
                    ?? ModelStore(root: root),
                asset: ModelAsset(
                    name: "stand-in.aimodel", source: "https://example.invalid",
                    files: transport == nil
                        ? [] : [.init(path: "model.bin", size: 1_000_000, sha256: "")])
            ) { [firstLoadFails = FirstLoadFails()] _ in
                switch holds {
                case "separation": HeldSeparator() as any StemSeparating
                case "separation-slow": SlowSeparator()
                case "separation-slow-to-stop": SlowToStopSeparator()
                case "separator-wont-start-once": try firstLoadFails.load()
                default: CopySeparator()
                }
            }
        }

        /// Imports “Song Caught” into `library`, then separates it again
        /// as an earlier run of the app on this Mac, which a crash stops
        /// with its tracks moved aside, as the hold asks.
        static func catchTracksAside(in library: LibraryLocation) async {
            guard ProcessInfo.processInfo.environment[holdsVariable] == "tracks-caught-aside"
            else { return }
            do {
                try await importThenCrash(in: library)
            } catch {
                // The test finds the song unplayable, and says so.
                NSLog("UI test: catching tracks aside failed: \(error)")
            }
        }

        private static func importThenCrash(in library: LibraryLocation) async throws {
            let folder = FileManager.default.temporaryDirectory
                .appending(path: "PracticeKitUITestCaught-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let file = folder.appending(path: "Song Caught.wav")
            try writeTone(to: file, sampleRate: 44_100, seconds: 2)
            _ = try await SongImporter(
                library: library, separator: CopySeparator(), trashItem: UITestLibrary.trash,
                trashHolds: UITestLibrary.trashHolds
            ).importSong(from: file)
            let crash = MovesStopAfterTheFirst()
            let earlierRun = SongImporter(
                library: library, separator: CopySeparator(),
                launch: ImportLaunch(on: ImportLaunch.current.mac), moveItem: crash.move,
                trashItem: UITestLibrary.trash, trashHolds: UITestLibrary.trashHolds)
            do {
                _ = try await earlierRun.importSong(from: file)
            } catch {
                // The crash, as asked: its tracks are aside.
            }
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
        /// "Name@22050" one at that sample rate, "Name+4" one four seconds
        /// long, as long as a fixture song, and a name with an extension
        /// ("Notes.pdf") a file of text, which isn't a song.
        private static func write(_ entry: String, in folder: URL) -> URL? {
            guard URL(filePath: entry).pathExtension.isEmpty else {
                let file = folder.appending(path: entry)
                return (try? Data("Not a song".utf8).write(to: file)) == nil ? nil : file
            }
            let lengthParts = entry.split(separator: "+")
            let seconds = lengthParts.count > 1 ? Double(lengthParts[1]) ?? 2 : 2
            let rateParts = lengthParts.first?.split(separator: "@") ?? []
            let rate = rateParts.count > 1 ? Double(rateParts[1]) ?? 44_100 : 44_100
            guard let name = rateParts.first, (0.5...600).contains(seconds),
                (8_000...192_000).contains(rate)
            else { return nil }
            let file = folder.appending(path: "\(name).wav")
            return (try? writeTone(to: file, sampleRate: rate, seconds: seconds)) == nil
                ? nil : file
        }

        private static func writeTone(to file: URL, sampleRate: Double, seconds: Double) throws {
            let frames = AVAudioFrameCount(seconds * sampleRate)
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

    /// Fails each download, as with no connection.
    private struct FailingTransport: DownloadTransport {
        func download(
            _ url: URL, resumingAt offset: Int64, appendingTo destination: URL,
            progress: @escaping @Sendable (Int64) -> Void
        ) async throws {
            throw URLError(.notConnectedToInternet)
        }
    }

    /// Downloads nothing, waiting until the download is cancelled.
    private struct HeldTransport: DownloadTransport {
        func download(
            _ url: URL, resumingAt offset: Int64, appendingTo destination: URL,
            progress: @escaping @Sendable (Int64) -> Void
        ) async throws {
            try await Task.sleep(for: .seconds(3_600))
            throw CancellationError()
        }
    }

    /// Separates half way, then waits there until the import is stopped.
    private struct HeldSeparator: StemSeparating {
        func separate(
            _ audio: AudioSamples, progress: @escaping @Sendable (Double) -> Void
        ) async throws -> [Stem: AudioSamples] {
            progress(0.5)
            try await Task.sleep(for: .seconds(3_600))
            throw CancellationError()
        }
    }

    /// Separates a tenth at a time, over about six seconds, then as
    /// ``CopySeparator`` does.
    private struct SlowSeparator: StemSeparating {
        func separate(
            _ audio: AudioSamples, progress: @escaping @Sendable (Double) -> Void
        ) async throws -> [Stem: AudioSamples] {
            for step in 1...10 {
                try await Task.sleep(for: .milliseconds(600))
                progress(Double(step) / 10)
            }
            return try await CopySeparator().separate(audio) { _ in }
        }
    }

    /// Holds a song separating, and takes a minute to stop, as one partway
    /// through a long stretch of a song might.
    private struct SlowToStopSeparator: StemSeparating {
        func separate(
            _ audio: AudioSamples, progress: @escaping @Sendable (Double) -> Void
        ) async throws -> [Stem: AudioSamples] {
            progress(0.5)
            // A task of its own, which Stop doesn't cancel: the wait is the
            // point.
            _ = await Task { try await Task.sleep(for: .seconds(60)) }.result
            throw CancellationError()
        }
    }

    /// Moves files as the file system does, until a crash stops it after
    /// the first: what moved stays where it went.
    private final class MovesStopAfterTheFirst: Sendable {
        private let moves = Mutex(0)

        func move(_ item: URL, to destination: URL) throws {
            let move = moves.withLock {
                $0 += 1
                return $0
            }
            guard move == 1 else { throw CocoaError(.fileWriteUnknown) }
            try FileManager.default.moveItem(at: item, to: destination)
        }
    }

    /// Fails the model's first load, as a separator that won't start, and
    /// loads a ``CopySeparator`` after.
    private final class FirstLoadFails: Sendable {
        private let loads = Mutex(0)

        func load() throws -> any StemSeparating {
            let load = loads.withLock {
                $0 += 1
                return $0
            }
            if load == 1 { throw StemSeparator.Failure.modelUnavailable }
            return CopySeparator()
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
