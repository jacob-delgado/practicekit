import AVFoundation

struct Clip {
    var channels: [[Float]]
    let sampleRate: Double

    var frames: Int { channels.first?.count ?? 0 }
    var duration: Double { Double(frames) / sampleRate }

    var mono: [Float] {
        guard let first = channels.first else { return [] }
        var sum = first
        for channel in channels.dropFirst() {
            for index in sum.indices { sum[index] += channel[index] }
        }
        let scale = 1 / Float(channels.count)
        return sum.map { $0 * scale }
    }

    /// Pads with silence or truncates every channel to `length` frames.
    func fitted(to length: Int) -> Clip {
        let fitted = channels.map { channel -> [Float] in
            channel.count >= length
                ? Array(channel.prefix(length))
                : channel + [Float](repeating: 0, count: length - channel.count)
        }
        return Clip(channels: fitted, sampleRate: sampleRate)
    }
}

enum AudioIOError: Error { case bufferAllocation }

enum AudioIO {
    static func load(_ url: URL, start: Double, duration: Double) throws -> Clip {
        let file = try AVAudioFile(
            forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
        let format = file.processingFormat
        file.framePosition = AVAudioFramePosition(start * format.sampleRate)
        let count = AVAudioFrameCount(duration * format.sampleRate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count),
            let data = buffer.floatChannelData
        else { throw AudioIOError.bufferAllocation }
        try file.read(into: buffer, frameCount: count)
        let frames = Int(buffer.frameLength)
        let channels = (0..<Int(format.channelCount)).map { channel in
            Array(UnsafeBufferPointer(start: data[channel], count: frames))
        }
        return Clip(channels: channels, sampleRate: format.sampleRate)
    }

    static func save(_ clip: Clip, to url: URL) throws {
        guard
            let format = AVAudioFormat(
                commonFormat: .pcmFormatFloat32, sampleRate: clip.sampleRate,
                channels: AVAudioChannelCount(clip.channels.count), interleaved: false),
            let buffer = AVAudioPCMBuffer(
                pcmFormat: format, frameCapacity: AVAudioFrameCount(clip.frames)),
            let data = buffer.floatChannelData
        else { throw AudioIOError.bufferAllocation }
        buffer.frameLength = AVAudioFrameCount(clip.frames)
        for (index, channel) in clip.channels.enumerated() {
            channel.withUnsafeBufferPointer { source in
                data[index].update(from: source.baseAddress!, count: clip.frames)
            }
        }
        let file = try AVAudioFile(
            forWriting: url, settings: format.settings,
            commonFormat: .pcmFormatFloat32, interleaved: false)
        try file.write(from: buffer)
    }
}

/// Planar float storage with stable pointers for C APIs.
final class PlanarBuffer {
    let pointers: [UnsafeMutablePointer<Float>]
    let frames: Int

    init(channels: Int, frames: Int) {
        self.frames = frames
        pointers = (0..<channels).map { _ in
            let pointer = UnsafeMutablePointer<Float>.allocate(capacity: max(frames, 1))
            pointer.initialize(repeating: 0, count: max(frames, 1))
            return pointer
        }
    }

    convenience init(_ clip: Clip) {
        self.init(channels: clip.channels.count, frames: clip.frames)
        for (pointer, channel) in zip(pointers, clip.channels) {
            channel.withUnsafeBufferPointer { pointer.update(from: $0.baseAddress!, count: frames) }
        }
    }

    var readable: [UnsafePointer<Float>?] { pointers.map { UnsafePointer($0) } }
    var writable: [UnsafeMutablePointer<Float>?] { pointers.map { $0 } }

    func clip(sampleRate: Double) -> Clip {
        Clip(
            channels: pointers.map { Array(UnsafeBufferPointer(start: $0, count: frames)) },
            sampleRate: sampleRate)
    }

    deinit { pointers.forEach { $0.deallocate() } }
}
