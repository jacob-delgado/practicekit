import Theory

/// What a step's set-up for a run that tests its song holds for the run
/// only, never saved: Key at the band's key, the capo moved with it, the
/// song's guitar off, and the rest of the band heard with it. A control
/// the person changes ends its part of the set-up.
public struct TestSetUp: Equatable, Sendable {
    /// Key held at the band's key.
    public var holdsKey: Bool
    /// The capo held where Key's move puts it (``KeyMove/capo``).
    public var holdsTheCapo: Bool
    /// The song's guitar held off.
    public var holdsTheGuitarOff: Bool
    /// The rest of the band held heard: drums, bass and vocals, no part
    /// soloed. Held only with the guitar off.
    public var holdsTheBand: Bool

    /// Holding what is given; nothing by default.
    public init(
        holdsKey: Bool = false, holdsTheCapo: Bool = false, holdsTheGuitarOff: Bool = false,
        holdsTheBand: Bool = false
    ) {
        self.holdsKey = holdsKey
        self.holdsTheCapo = holdsTheCapo
        self.holdsTheGuitarOff = holdsTheGuitarOff
        self.holdsTheBand = holdsTheBand
    }

    /// All of it, as the set-up holds it.
    public static let whole = TestSetUp(
        holdsKey: true, holdsTheCapo: true, holdsTheGuitarOff: true, holdsTheBand: true)
}

/// Each step's set-up for a run that tests its song (``TestSetUp``),
/// held by the session, not by the player showing the song, which another
/// screen closes and coming back opens anew: applied to every player that
/// shows the step's song, the person's changes followed, and dropped
/// from the player as the step stops being current, to be applied again
/// on coming back, until its run is played. Never saved, so the person's
/// own Key and mix come back with nothing to write, a quit included.
public struct TestSetUps: Equatable, Sendable {
    private var held: [Int: TestSetUp] = [:]
    /// Where a player moved Key from the person's own to the band's key
    /// for the step's run.
    private var keysMoved: [Int: KeyMove] = [:]
    private var keysGivenBack: [Int: KeyMove] = [:]

    /// None held, as a session starts.
    public init() {}

    /// Notes that `step`'s song was set up for the test: all of the set-up
    /// held for its run, but a capo the person set as it held, which
    /// stays theirs.
    public mutating func setUp(onStep step: Int) {
        var setUp = TestSetUp.whole
        setUp.holdsTheCapo = held[step]?.holdsTheCapo ?? true
        held[step] = setUp
    }

    /// Notes that the guitar was turned off again for `step`'s run, the
    /// band heard with it; Key held as it was.
    public mutating func holdTheGuitarOff(onStep step: Int) {
        var setUp = held[step] ?? TestSetUp()
        setUp.holdsTheGuitarOff = true
        setUp.holdsTheBand = true
        held[step] = setUp
    }

    /// Notes what `step`'s player holds after the person changed one of
    /// its controls, which stays so on coming back to the step: a Key or
    /// a capo of their own has nothing to give back. Nothing while the
    /// step holds no set-up.
    public mutating func follow(_ setUp: TestSetUp, onStep step: Int) {
        guard held[step] != nil else { return }
        held[step] = setUp
        keysMoved[step] = keysMoved[step]?.holding(setUp)
    }

    /// Notes what a player moved of Key and the capo for `step`'s run, as
    /// `move` says, from the person's own: given back as the set-up drops.
    /// Nil, as a player placing Key again leaves it at the person's own,
    /// leaves nothing to give back.
    public mutating func keyMoved(_ move: KeyMove?, onStep step: Int) {
        guard held[step] != nil else { return }
        keysMoved[step] = move
    }

    /// What `step`'s set-up moved of Key and the capo, for a player opened
    /// again to hold from the person's own as they were before the run;
    /// nil when it moved neither.
    public func keyMove(onStep step: Int) -> KeyMove? { keysMoved[step] }

    /// The song's key, read as `step`'s set-up drops, to name in what
    /// Key's return says; the move itself stays as it was made.
    public mutating func keyRead(_ recorded: ModalScale, onStep step: Int) {
        keysMoved[step]?.recorded = recorded
    }

    /// What `step`'s set-up holds, for a player showing its song; nil when
    /// none was set up, or its run was played.
    public func held(onStep step: Int) -> TestSetUp? { held[step] }

    /// `step` stops being current before its run is played: its set-up
    /// drops from the player, and is held still for coming back. Gives the
    /// Key move given back, to say so; nil when none moved.
    public mutating func left(_ step: Int) -> KeyMove? {
        keysMoved.removeValue(forKey: step)
    }

    /// The run that tests `step`'s song was played: its set-up drops for
    /// good. Gives the Key move given back, to say so, and keeps it to say
    /// under the run; nil when none moved.
    public mutating func runPlayed(onStep step: Int) -> KeyMove? {
        held[step] = nil
        guard let key = keysMoved.removeValue(forKey: step) else { return nil }
        keysGivenBack[step] = key
        return key
    }

    /// The Key move given back as `step`'s run was played, to say under
    /// it until the step ends, the reps after it marked; nil when none
    /// was.
    public func keyGivenBack(onStep step: Int) -> KeyMove? { keysGivenBack[step] }
}

/// Key and the capo moved for a run that tests the song: Key from the
/// person's own to the band's key on their guitar, and the capo the
/// player knows on it moved with Key where that keeps the shapes they
/// played (``CapoMove``), the song recorded in ``recorded`` when known.
/// The person's own are kept as they were before the run, to give back
/// what is still held as it ends.
public struct KeyMove: Equatable, Sendable {
    /// The person's own Key.
    public var own: KeyShift
    /// The band's key on the person's guitar, where Key moved to.
    public var bands: KeyShift
    /// The song's recorded key, when known.
    public var recorded: ModalScale?
    /// What the move asks of the capo, until the person moves it; nil when
    /// it asks nothing.
    public var capo: CapoMove?
    /// Whether Key is still held, until the person moves it.
    public var holdsKey: Bool

    /// Key moved from `own` to `bands`, the capo as `capo` says.
    public init(
        own: KeyShift, bands: KeyShift, recorded: ModalScale? = nil, capo: CapoMove? = nil,
        holdsKey: Bool = true
    ) {
        self.own = own
        self.bands = bands
        self.recorded = recorded
        self.capo = capo
        self.holdsKey = holdsKey
    }

    /// Where a run that tests the song holds Key and the capo, from the
    /// person's `own` Key and the capo the player knows on their guitar,
    /// 0 for none known; `bandsKey` gives the band's key on the guitar
    /// with a capo on a fret. Key goes to the band's key, and a capo known
    /// moves the frets Key moved, keeping the person's shapes, or an
    /// octave from there, the lower first, where that is off the neck or
    /// would move the band's key; never higher than fret 7, or than the
    /// person's capo where that sits higher (``Capo/highestFret(withYoursOn:)``).
    /// Where no fret keeps them, the capo comes off, and Key goes to the
    /// band's key without one. Nil when Key plays the band's key already.
    public static func forTheTest(
        own: KeyShift, capo: Int, recorded: ModalScale? = nil,
        bandsKey: (_ capo: Int) -> KeyShift
    ) -> KeyMove? {
        let bands = bandsKey(capo)
        guard !own.isTheBandsKey(matching: bands) else { return nil }
        var move = KeyMove(own: own, bands: bands, recorded: recorded)
        // An octave keeps the shapes, the capo where it is.
        guard !move.frets.isMultiple(of: 12) else { return move }
        guard capo > 0 else {
            move.capo = .unknown
            return move
        }
        let keeping = Self.fretsKeepingTheShapes(
            onFret: capo - move.frets, upTo: Capo.highestFret(withYoursOn: capo))
        if let fret = keeping.first(where: { bands.isTheBandsKey(matching: bandsKey($0)) }) {
            move.capo = .moved(from: capo, to: fret)
            return move
        }
        let withoutACapo = bandsKey(0)
        // The recording's key, where the band's without a capo is the
        // person's own: the set-up says Key moved.
        move.bands = withoutACapo == own ? .none : withoutACapo
        move.capo = .off(from: capo)
        return move
    }

    /// What is left of it once the person changed a control, the set-up
    /// holding `setUp`: Key's part, the capo's; nil when neither.
    public func holding(_ setUp: TestSetUp) -> KeyMove? {
        var left = self
        left.holdsKey = holdsKey && setUp.holdsKey
        if !setUp.holdsTheCapo { left.capo = nil }
        return left.holdsKey || left.capo != nil ? left : nil
    }

    /// The move as said where it holds no capo, the person's own on `fret`
    /// as the player knows it, 0 for none: the set-up names the shapes to
    /// play behind it ("Play G♯m shapes with your capo on fret 1."), or
    /// with none, the shapes to play without one. As it is where it holds
    /// a capo, or moves Key an octave, which asks nothing of the capo.
    public func naming(theirCapoOn fret: Int) -> KeyMove {
        guard capo == nil, !frets.isMultiple(of: 12) else { return self }
        var named = self
        named.capo = fret == 0 ? .unknown : .theirs(on: fret)
        return named
    }

    /// The frets Key moved down to the band's key; up when negative.
    private var frets: Int { own.semitones - bands.semitones }

    /// The frets a capo goes on, to `highest` at most, that play the
    /// shapes a capo on `fret` does, which may be off the neck, the lowest
    /// first: a fret an octave from another plays them an octave higher
    /// or lower.
    private static func fretsKeepingTheShapes(onFret fret: Int, upTo highest: Int) -> [Int] {
        let lowest = (fret % 12 + 12) % 12
        return [lowest, lowest + 12].filter { GuitarSetup.capoFrets.contains($0) && $0 <= highest }
    }

    /// What the set-up says of it, then what it asks of the capo, with
    /// the shapes a guitar in `tuning` plays there once the song's key is
    /// known: "Key was up 1 fret (B♭ minor): the band plays in its own
    /// key, A minor, for this run. Take your capo off and play Am
    /// shapes." With no capo known, the shapes to play without one, right
    /// whatever capo is on.
    public func movedSaid(playedIn tuning: GuitarTuning) -> String {
        let was = "Key was \(own.saidAsMoved(recorded: recorded)): "
        let said: String
        if bands == .none {
            let ownKey =
                HeardKey(recorded: recorded, shift: .none).heardName.map { ", \($0)," } ?? ""
            said = was + "the band plays in its own key\(ownKey) for this run."
        } else {
            said =
                was + "for this run it's \(bands.saidAsMoved(recorded: recorded)), the band's key "
                + "on your guitar."
        }
        let shapes = HeardKey(recorded: recorded, shift: bands)
            .shapes(behindCapo: capo.map { $0.held ?? $0.own } ?? 0, in: tuning)
        guard let asked = capo?.asked(playing: shapes) else { return said }
        return said + " " + asked
    }

    /// What the set-up says of the capo it still holds once the person
    /// moved Key, which is theirs then, at `key`: where it is, not what to
    /// do with it, and once the song's key is known, the shapes a guitar
    /// in `tuning` plays behind it there, which needn't be the ones the
    /// person practiced: "Your capo is still off for this run, so play B♭m
    /// shapes." Nil while it holds Key, whose line says the capo
    /// (``movedSaid(playedIn:)``), and where it holds none.
    public func capoHeldSaid(withKeyAt key: KeyShift, playedIn tuning: GuitarTuning) -> String? {
        guard !holdsKey, let fret = capo?.held else { return nil }
        let held =
            fret == 0
            ? "Your capo is still off for this run"
            : "Your capo is still on fret \(fret) for this run"
        let shapes = HeardKey(recorded: recorded, shift: key).shapes(behindCapo: fret, in: tuning)
        return held + (shapes.map { ", so play \($0) shapes." } ?? ".")
    }

    /// What the coach says as Key and the capo are given back after the
    /// run, of what is still held: "Key is back up 1 fret (B♭ minor), as
    /// you had it: put your capo back on fret 1."
    public var backSaid: String {
        let key =
            holdsKey ? "Key is back \(own.saidAsMoved(recorded: recorded)), as you had it" : nil
        let capo = capo?.givenBack
        guard let key else { return (capo?.capitalizedFirst ?? "") + "." }
        return key + (capo.map { ": \($0)" } ?? "") + "."
    }
}

/// What Key's move for a run that tests the song asks of the capo.
public enum CapoMove: Equatable, Sendable {
    /// None known on the person's guitar: the set-up names the shapes to
    /// play without one.
    case unknown
    /// The capo known on fret `from` moved to fret `to` for the run,
    /// keeping the person's shapes: off at 0.
    case moved(from: Int, to: Int)
    /// The capo known on fret `from` off for the run, as only a fret too
    /// high up the neck keeps the shapes: the set-up names the shapes to
    /// play without it.
    case off(from: Int)
    /// The person's own on fret `on`, which the run doesn't hold and
    /// leaves where it is: the set-up names the shapes to play behind it.
    case theirs(on: Int)

    /// The capo the run holds the player's at; nil with none known, or
    /// the person's own, which it leaves as it is.
    public var held: Int? {
        switch self {
        case .unknown, .theirs: nil
        case .moved(_, let to): to
        case .off: 0
        }
    }

    /// The person's own capo, given back after the run; 0 with none known.
    public var own: Int {
        switch self {
        case .unknown: 0
        case .moved(let from, _), .off(let from), .theirs(let from): from
        }
    }

    /// What the set-up asks of the capo, naming the `shapes` to play
    /// there when the song's key is known; until then the capo's move and
    /// whether the person's shapes still fit; nothing with none known.
    fileprivate func asked(playing shapes: String?) -> String? {
        let move: String
        switch self {
        case .unknown: return shapes.map { "Play \($0) shapes with no capo." }
        case .theirs(let fret):
            return shapes.map { "Play \($0) shapes with your capo on fret \(fret)." }
        case .moved(_, 0), .off: move = "Take your capo off"
        case .moved(_, let to): move = "Move your capo to fret \(to)"
        }
        if let shapes { return move + " and play \(shapes) shapes." }
        guard case .off = self else { return move + " and play the same shapes." }
        return move + ": your shapes would need it too high up the neck."
    }

    /// What Key's return asks of the capo: with none known, only if one
    /// came off, as the set-up named shapes without one; nothing of the
    /// person's own, left where it was.
    fileprivate var givenBack: String? {
        switch self {
        case .unknown: "if you took your capo off for the run, put it back on"
        case .moved(let from, 0), .off(let from): "put your capo back on fret \(from)"
        case .moved(let from, _): "move your capo back to fret \(from)"
        case .theirs: nil
        }
    }
}

extension String {
    /// The sentence with its first letter a capital.
    fileprivate var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

extension KeyShift {
    /// Whether it moves the song a whole octave, which keeps its key.
    fileprivate var isAnOctave: Bool { semitones.magnitude == 12 }

    /// The move in frets as the Key control counts, with the key heard
    /// when the song's recorded key is known: "up 1 fret (B♭ minor)",
    /// "down 2 frets", "an octave up".
    public func saidAsMoved(recorded: ModalScale?) -> String {
        guard !isAnOctave else { return said ?? "" }
        let heard = HeardKey(recorded: recorded, shift: self)
        return heard.move + (heard.heardName.map { " (\($0))" } ?? "")
    }
}
