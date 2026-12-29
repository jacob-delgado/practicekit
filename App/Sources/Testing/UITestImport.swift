import PracticeVocabulary

#if DEBUG
    import AppKit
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
    /// is a file that isn't a song, and "Song F#cover" an M4A whose tags
    /// hold a cover. Separation is a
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
        /// `tracks-set-aside` leaves tracks an earlier build set aside as
        /// it separated a song again, for the window to put in the Trash as
        /// it opens;
        /// `separator-wont-start-once` fails the model's first load, as a
        /// separator that won't start, and loads it after;
        /// `model-download` holds the model downloading until cancelled;
        /// `model-missing` leaves the model missing as the app opens, until
        /// the person downloads it; `model-download-fails` leaves it
        /// missing too, and its download fails;
        /// `stem-unreadable` damages each imported song's vocals track
        /// (``damageAStem(of:)``); `cover-in-the-way` puts a folder where
        /// each song's cover goes as the window opens, which a song in only
        /// partly takes away (``putAFolderWhereCoversGo(in:)``);
        /// `cover-in-the-way-then-gone` does too, and takes the cover out
        /// of the song's file as well, so Save Artwork Again finds none
        /// (``clearTheWayForTheCover(of:from:)``).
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

        /// Leaves in `library` tracks an earlier build of the app on this
        /// Mac set aside as it separated a song again, its run ended, as
        /// the hold asks.
        static func leaveTracksSetAside(in library: LibraryLocation) {
            guard ProcessInfo.processInfo.environment[holdsVariable] == "tracks-set-aside"
            else { return }
            writeTracksSetAside(in: library)
        }

        /// Leaves tracks set aside in `library` once the window's opening
        /// sweep is done, as the hold asks, then has the Mac say a disk
        /// mounted, as the library's drive coming back does: only the
        /// window's sweep as a disk mounts can find them.
        static func mountADiskWithTracksSetAside(in library: LibraryLocation) {
            guard
                ProcessInfo.processInfo.environment[holdsVariable]
                    == "tracks-set-aside-as-a-disk-mounts"
            else { return }
            writeTracksSetAside(in: library)
            NSWorkspace.shared.notificationCenter.post(
                name: NSWorkspace.didMountNotification, object: NSWorkspace.shared)
        }

        /// Writes tracks an earlier build of the app on this Mac set aside
        /// in `library` as it separated a song again, its run ended.
        private static func writeTracksSetAside(in library: LibraryLocation) {
            let run = library.folder.appending(
                path: ".importing/\(ImportLaunch.current.mac)/\(UUID().uuidString)",
                directoryHint: .isDirectory)
            let left = run.appending(path: UUID().uuidString, directoryHint: .isDirectory)
            let stems = left.appending(
                path: "replaced/stems-\(UUID().uuidString)", directoryHint: .isDirectory)
            do {
                try FileManager.default.createDirectory(
                    at: stems, withIntermediateDirectories: true)
                try Data(count: 1_000).write(to: stems.appending(path: "drums.flac"))
                try Data(SongID().folderName.utf8).write(to: left.appending(path: "song"))
                try Data().write(to: run.appending(path: ImportLaunch.lockFileName))
            } catch {
                // The test finds nothing said, and says so.
                NSLog("UI test: leaving tracks set aside failed: \(error)")
            }
        }

        /// Puts a folder where each song of `library` saves its cover, as
        /// the hold asks, so a cover saved with a song's new tracks can't
        /// be written, as in a folder the Mac won't let PracticeKit write.
        static func putAFolderWhereCoversGo(in library: LibraryLocation) {
            guard holdsACoverInTheWay else { return }
            do {
                let songs = try FileManager.default.contentsOfDirectory(
                    at: SongFolder.songs(in: library), includingPropertiesForKeys: nil,
                    options: [.skipsHiddenFiles])
                for song in songs {
                    try FileManager.default.createDirectory(
                        at: song.appending(path: "cover.png/in the way"),
                        withIntermediateDirectories: true)
                }
            } catch {
                // The test finds the artwork saved, and says so.
                NSLog("UI test: putting a folder where covers go failed: \(error)")
            }
        }

        /// Whether the hold puts a folder where covers go.
        private static var holdsACoverInTheWay: Bool {
            let holds = ProcessInfo.processInfo.environment[holdsVariable]
            return holds == "cover-in-the-way" || holds == "cover-in-the-way-then-gone"
        }

        /// Takes away the folder in the way of `song`'s cover, as its new
        /// tracks come in without it, so Save Artwork Again finds the way
        /// clear; and, as the hold asks, the cover out of `file`, the
        /// song's own, so it finds no artwork there either.
        static func clearTheWayForTheCover(of song: SavedSong, from file: URL) async {
            guard holdsACoverInTheWay else { return }
            do {
                try FileManager.default.removeItem(at: song.folder.appending(path: "cover.png"))
                if ProcessInfo.processInfo.environment[holdsVariable]
                    == "cover-in-the-way-then-gone"
                {
                    try await takeTheCover(outOf: file)
                }
            } catch {
                // The test finds the artwork unsaved again, or saved, and
                // says so.
                NSLog("UI test: clearing the way for a cover failed: \(error)")
            }
        }

        /// Writes `file`, an M4A, again with its title alone in its tags.
        private static func takeTheCover(outOf file: URL) async throws {
            let plain = file.deletingLastPathComponent().appending(path: "\(UUID()).m4a")
            guard
                let session = AVAssetExportSession(
                    asset: AVURLAsset(url: file), presetName: AVAssetExportPresetPassthrough)
            else { throw CocoaError(.fileWriteUnknown) }
            // Metadata given replaces the file's own, the cover with it.
            session.metadata = [
                tag(
                    .commonIdentifierTitle,
                    file.deletingPathExtension().lastPathComponent as NSString)
            ]
            try await session.export(to: plain, as: .m4a)
            _ = try FileManager.default.replaceItemAt(file, withItemAt: plain)
        }

        /// Damages the vocals of `stems`, just imported, as the hold
        /// asks: written over with bytes that aren't sound, so whatever
        /// reads it next fails as it would on a track damaged on disk.
        static func damageAStem(of stems: StemFiles) {
            guard ProcessInfo.processInfo.environment[holdsVariable] == "stem-unreadable"
            else { return }
            do {
                try Data("Not a track".utf8).write(to: stems.url(for: .vocals))
            } catch {
                // The test finds the track read, and says so.
                NSLog("UI test: damaging a track failed: \(error)")
            }
        }

        /// The files to queue at launch, written now.
        static func files(from environment: [String: String]) async -> [URL] {
            guard let spec = environment[variable] else { return [] }
            let folder = FileManager.default.temporaryDirectory
                .appending(path: "PracticeKitUITestImports-\(UUID().uuidString)")
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var files: [URL] = []
            for entry in spec.split(separator: ";").map(String.init) {
                let written =
                    entry.hasSuffix(coverMark)
                    ? await writeWithCover(String(entry.dropLast(coverMark.count)), in: folder)
                    : write(entry, in: folder)
                if let written { files.append(written) }
            }
            return files
        }

        /// What ends an entry for a song whose tags hold a cover.
        private static let coverMark = "#cover"

        /// Writes the song `entry` names, as ``write(_:in:)`` does, as an
        /// M4A titled for it whose tags hold a small PNG cover.
        private static func writeWithCover(_ entry: String, in folder: URL) async -> URL? {
            let tones = folder.appending(path: "tones", directoryHint: .isDirectory)
            let file = folder.appending(path: "\(entry.split(separator: "+")[0]).m4a")
            do {
                try FileManager.default.createDirectory(
                    at: tones, withIntermediateDirectories: true)
                guard let tone = write(entry, in: tones), let cover = coverPicture(),
                    let session = AVAssetExportSession(
                        asset: AVURLAsset(url: tone), presetName: AVAssetExportPresetAppleM4A)
                else { return nil }
                session.metadata = [
                    tag(
                        .commonIdentifierTitle,
                        file.deletingPathExtension().lastPathComponent as NSString),
                    tag(.commonIdentifierArtwork, cover as NSData),
                ]
                try await session.export(to: file, as: .m4a)
                return file
            } catch {
                // The test finds the song missing from the list, and says so.
                NSLog("UI test: writing a song with a cover failed: \(error)")
                return nil
            }
        }

        /// A small orange square, as PNG.
        private static func coverPicture() -> Data? {
            let image = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { rect in
                NSColor.orange.setFill()
                rect.fill()
                return true
            }
            guard let tiff = image.tiffRepresentation else { return nil }
            return NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
        }

        private static func tag(
            _ identifier: AVMetadataIdentifier, _ value: some NSCopying & NSObjectProtocol
        ) -> AVMetadataItem {
            let item = AVMutableMetadataItem()
            item.identifier = identifier
            item.value = value
            return item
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
