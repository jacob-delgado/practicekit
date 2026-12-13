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
    /// How many times someone else had been chosen as it opened.
    private let personSwitchesBefore: Int

    /// Turns the song's own click on, `clickIsOn` already or not, as
    /// `handOff` stands, with someone else chosen `personSwitches` times
    /// so far.
    public init(_ handOff: ClickHandOff, clickIsOn: Bool, personSwitches: Int) {
        changes = clickIsOn ? [] : handOff.songClickSet(on: true)
        turnedOn = !clickIsOn
        stoppedMetronome = changes.contains(.stopMetronome)
        personSwitchesBefore = personSwitches
    }

    /// Closing, as `handOff` stands and the click `clickIsOn`, with
    /// someone else chosen `personSwitches` times so far: a click the
    /// sheet turned on, still on, goes off; and a metronome it took over
    /// from clicks again while the song is paused, as it was. A click the
    /// person turned off is theirs, a song playing has its own click, as
    /// Play would have given it, and a switch to someone else since
    /// stopped everything for good.
    public func ended(
        _ handOff: ClickHandOff, clickIsOn: Bool, personSwitches: Int
    ) -> [ClickHandOff.Change] {
        guard turnedOn, clickIsOn else { return [] }
        let off = handOff.songClickSet(on: false)
        guard stoppedMetronome, personSwitches == personSwitchesBefore, case .songPaused = handOff
        else { return off }
        return off + [.startMetronome]
    }
}
