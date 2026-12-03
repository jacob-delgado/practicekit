/// Planar float storage with stable pointers for the C interface. Allocates,
/// so it is for offline work and setup, never the render thread.
final class Planar {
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

    /// A copy of `channels` starting at `offset`, padded with silence to `frames`.
    convenience init(_ channels: [[Float]], offset: Int = 0, frames: Int) {
        self.init(channels: channels.count, frames: frames)
        for (pointer, channel) in zip(pointers, channels) {
            let available = max(0, min(frames, channel.count - offset))
            channel.withUnsafeBufferPointer { source in
                guard let base = source.baseAddress, available > 0 else { return }
                pointer.update(from: base + offset, count: available)
            }
        }
    }

    var readable: [UnsafePointer<Float>?] { pointers.map { UnsafePointer($0) } }
    var writable: [UnsafeMutablePointer<Float>?] { pointers.map { $0 } }

    /// The samples from `offset` to the end, one array per channel.
    func arrays(from offset: Int = 0) -> [[Float]] {
        pointers.map { Array(UnsafeBufferPointer(start: $0 + offset, count: frames - offset)) }
    }

    deinit {
        for pointer in pointers { pointer.deallocate() }
    }
}
