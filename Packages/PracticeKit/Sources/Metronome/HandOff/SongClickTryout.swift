/// Song Tempo turning the song's own click on as it opens, so the tempo
/// chosen is heard against the song, and putting back what it changed as
/// it closes (docs/design.md, *Songs*): through the hand-off, so beside
/// the metronome over found beats the song's click takes over from it
/// (``ClickHandOff/songClickSet(on:)``), and the metronome clicks again
/// once the sheet closes, unless the person changed the click meanwhile.
public struct SongClickTryout: Equatable, Sendable {
    /// What turning the click on changes; none while it is on already.
    public let changes: [ClickHandOff.Change]
    /// Whether the click was off, so turning it on was the sheet's.
    private let turnedOn: Bool
    /// Whether the song's click took over from the metronome.
    private let stoppedMetronome: Bool

    /// Turns the song's own click on, `clickIsOn` already or not, as
    /// `handOff` stands.
    public init(_ handOff: ClickHandOff, clickIsOn: Bool) {
        changes = clickIsOn ? [] : handOff.songClickSet(on: true)
        turnedOn = !clickIsOn
        stoppedMetronome = changes.contains(.stopMetronome)
    }

    /// Closing, as `handOff` stands and the click `clickIsOn`: a click the
    /// sheet turned on, still on, goes off; and a metronome it took over
    /// from clicks again while the song is paused, as it was. A click the
    /// person turned off is theirs, and a song playing has its own click,
    /// as Play would have given it.
    public func ended(_ handOff: ClickHandOff, clickIsOn: Bool) -> [ClickHandOff.Change] {
        guard turnedOn, clickIsOn else { return [] }
        let off = handOff.songClickSet(on: false)
        guard stoppedMetronome, case .songPaused = handOff else { return off }
        return off + [.startMetronome]
    }
}
