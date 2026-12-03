/// The play position in a song and its optional A-B loop, in source frames.
///
/// The render thread asks it which stretches of the song to read next; the
/// transport answers with the ranges, wrapping at the loop's end and stopping
/// at the song's.
public struct Transport: Equatable, Sendable {
    /// Why a transport change was refused.
    public enum Failure: Error, Equatable {
        case emptySong
        case positionOutsideSong
        case loopOutsideSong
    }

    /// The song's length in frames.
    public let length: Int
    /// The next frame to be read.
    public private(set) var position = 0
    /// The looped range, if any.
    public private(set) var loop: Range<Int>?
    /// How many times playback has wrapped from the loop's end to its start.
    public private(set) var completedLoopPasses = 0

    /// A transport at the start of a song `length` frames long.
    public init(length: Int) throws(Failure) {
        guard length > 0 else { throw .emptySong }
        self.length = length
    }

    /// Whether playback has reached the end of the song.
    public var isAtEnd: Bool { position >= length }

    /// Moves to `frame`.
    public mutating func seek(to frame: Int) throws(Failure) {
        guard (0...length).contains(frame) else { throw .positionOutsideSong }
        position = frame
    }

    /// Loops `range`; playback wraps from its end to its start.
    public mutating func setLoop(_ range: Range<Int>) throws(Failure) {
        guard !range.isEmpty, range.lowerBound >= 0, range.upperBound <= length else {
            throw .loopOutsideSong
        }
        loop = range
        completedLoopPasses = 0
    }

    /// Stops looping; playback continues past the loop's end.
    public mutating func clearLoop() {
        loop = nil
        completedLoopPasses = 0
    }

    /// The ranges to read for the next `frames` frames, in order, advancing the
    /// position. Fewer frames come back at the end of the song.
    public mutating func advance(by frames: Int) -> [Range<Int>] {
        var reads: [Range<Int>] = []
        advance(by: frames) { reads.append($0) }
        return reads
    }

    /// Like ``advance(by:)``, handing each range to `read` instead of
    /// collecting them, so the render thread allocates nothing.
    public mutating func advance(by frames: Int, read: (Range<Int>) -> Void) {
        var remaining = frames
        while remaining > 0, !isAtEnd {
            let end = segmentEnd()
            let count = min(remaining, end - position)
            read(position..<(position + count))
            position += count
            remaining -= count
            wrapIfAtLoopEnd()
        }
    }

    /// Where the current stretch stops: the loop's end while inside the loop,
    /// otherwise the song's end.
    private func segmentEnd() -> Int {
        guard let loop, loop.contains(position) else { return length }
        return loop.upperBound
    }

    private mutating func wrapIfAtLoopEnd() {
        guard let loop, position == loop.upperBound else { return }
        position = loop.lowerBound
        completedLoopPasses += 1
    }
}
