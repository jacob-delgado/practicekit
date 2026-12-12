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

/// Which song's own click is heard of several on at once, each in a
/// window of its own: one at a time, as two would fight. The one that
/// came on last is heard, so the click a press or Play just asked for is
/// the one heard; every other is held silent until it goes. Each song is
/// held by identity.
public struct OwnClickHeard<Song: AnyObject> {
    /// The songs whose own click was on to be heard when last asked.
    private var on: [ObjectIdentifier] = []
    /// The one of them heard.
    private weak var kept: Song?

    /// None on.
    public init() {}

    /// The song whose own click was heard when last asked, while it is
    /// on; nil with none.
    public var heard: Song? { kept }

    /// `song` plays, its own click on: heard over the others on, as Play
    /// asks for it.
    public mutating func prefer(_ song: Song) {
        kept = song
        if !on.contains(ObjectIdentifier(song)) { on.append(ObjectIdentifier(song)) }
    }

    /// Of the songs whose own click is on to be heard, `heard`, the one
    /// heard: the one that came on last, else the one heard before, else
    /// the last of them. Nil with none.
    public mutating func choose(among heard: [Song]) -> Song? {
        let cameOn = heard.filter { !on.contains(ObjectIdentifier($0)) }
        on = heard.map(ObjectIdentifier.init)
        if let newest = cameOn.last {
            kept = newest
        } else if !heard.contains(where: { $0 === kept }) {
            kept = heard.last
        }
        return kept
    }
}
