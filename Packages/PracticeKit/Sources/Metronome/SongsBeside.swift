/// The songs open beside the metronome, each in a window of its own, in
/// the order they opened: the last is the one ⌘K, the bar's button and
/// the Metronome window answer for (``ClickHandOff``), and closing it
/// falls back to the one opened before. Each is held by identity.
public struct SongsBeside<Song: AnyObject> {
    /// Every song open, the first opened first.
    public private(set) var all: [Song] = []
    /// The song the metronome last started beside, while there is one.
    private weak var startedBeside: Song?

    /// None open.
    public init() {}

    /// The song opened last, still open.
    public var last: Song? { all.last }

    /// `song` opens, or is shown again: it is last.
    public mutating func open(_ song: Song) {
        all.removeAll { $0 === song }
        all.append(song)
    }

    /// `song` closes.
    public mutating func close(_ song: Song) {
        all.removeAll { $0 === song }
    }

    /// The metronome started beside `song`, the song in the window it was
    /// started from, or beside none.
    public mutating func metronomeStarted(beside song: Song?) {
        startedBeside = song
    }

    /// Whether `song`, starting to play on its found beats, takes the
    /// click from the metronome running: unless it was started beside
    /// another song still open, in another window, whose it is.
    public func takesTheClick(_ song: Song) -> Bool {
        guard let startedBeside, startedBeside !== song else { return true }
        return !all.contains { $0 === startedBeside }
    }
}
