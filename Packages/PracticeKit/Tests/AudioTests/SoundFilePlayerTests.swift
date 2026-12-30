import AVFoundation
import Audio
import CoreAudio
import Testing

/// Whether the Mac has a sound output to play to: a CI runner may have
/// none, and nothing plays there.
private func hasSoundOutput() -> Bool {
    var device = AudioObjectID(kAudioObjectUnknown)
    var size = UInt32(MemoryLayout<AudioObjectID>.size)
    var address = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice,
        mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    let status = AudioObjectGetPropertyData(
        AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
    return status == noErr && device != kAudioObjectUnknown
}

/// One sound file played at a time, as a report's take or an imported
/// song's instrument is heard, and its end said.
@MainActor
struct SoundFilePlayerTests {
    /// When the sound playing said its end, each time, after it began.
    @MainActor
    private final class Ends {
        var saidAfter: [Duration] = []
    }

    /// A WAV of `seconds` of silence in `folder`, so a test plays nothing
    /// a person hears.
    private static func silence(seconds: Double, in folder: URL) throws -> URL {
        let url = folder.appending(path: "silence.wav")
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1))
        let frames = AVAudioFrameCount(seconds * format.sampleRate)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
        buffer.frameLength = frames
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        try file.write(from: buffer)
        return url
    }

    /// A fresh folder of the test's own.
    private static func folder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "SoundFilePlayerTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    @Test func aFileThatIsntSoundIsntRead() throws {
        // Arrange
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let notes = folder.appending(path: "notes.wav")
        try Data("not a sound".utf8).write(to: notes)
        let player = SoundFilePlayer()

        // Act & Assert
        #expect(throws: SoundFilePlayer.Failure.notRead) {
            try player.play(notes) {}
        }
    }

    /// A fifth of a second of sound says its end once it has played,
    /// never before, and once only.
    @Test(.enabled(if: hasSoundOutput(), "no sound output to play to"))
    func aSoundPlayedToItsEndSaysSoOnceAsItEnds() async throws {
        // Arrange
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let sound = try Self.silence(seconds: 0.2, in: folder)
        let player = SoundFilePlayer()
        let ends = Ends()
        let clock = ContinuousClock()

        // Act: play, wait five seconds at most for its end, then watch
        // half a second more for another: AVAudioPlayer plays the file in
        // real time and says its end from a thread of its own, so the
        // wait is the behavior under test
        let began = clock.now
        try player.play(sound) { ends.saidAfter.append(clock.now - began) }
        for _ in 0..<100 where ends.saidAfter.isEmpty {
            try await Task.sleep(for: .milliseconds(50))
        }
        try await Task.sleep(for: .milliseconds(500))

        // Assert
        #expect(ends.saidAfter.count == 1)
        #expect(try #require(ends.saidAfter.first) >= .milliseconds(100), "said as it ended")
    }
}
