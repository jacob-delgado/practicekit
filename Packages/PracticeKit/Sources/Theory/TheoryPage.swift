/// What the Theory page shows (docs/design.md, *Theory and cards*): a key
/// chosen on the circle of fifths, or one mode of a key's family. Each
/// view carries the other's choice across: Keys shows the parent key of
/// the mode shown, or for Aeolian the minor key it is, and Modes shows a
/// key from its own major or minor (G Ionian for G major, E Aeolian for E
/// minor).
public enum TheoryPage: Hashable, Sendable {
    /// Keys, with this key's place chosen on the circle: its major on the
    /// outer ring, or its relative minor on the inner.
    case keys(Key, on: Key.Ring = .major)
    /// Modes, showing this mode.
    case modes(ModalScale)

    /// Which view it is, named as the lessons' chapters are.
    public var showing: TheoryLesson.Chapter {
        switch self {
        case .keys: .keys
        case .modes: .modes
        }
    }

    /// The key whose place is chosen, or the parent key of the mode shown.
    public var key: Key {
        switch self {
        case .keys(let key, _): key
        case .modes(let modal): modal.parent
        }
    }

    /// The mode shown, or the chosen key as a scale: its major, or its
    /// relative minor (E Aeolian at G major's place).
    public var modal: ModalScale {
        switch self {
        case .keys(let key, let ring): key.scale(on: ring)
        case .modes(let modal): modal
        }
    }

    /// The page in `chapter`'s view, keeping what it shows: G Mixolydian
    /// turns to C major, E Aeolian to E minor, and G major to G Ionian.
    public func showing(_ chapter: TheoryLesson.Chapter) -> TheoryPage {
        switch chapter {
        case .keys: .keys(key, on: Self.ring(of: modal))
        case .modes: .modes(modal)
        }
    }

    /// Whether the page answers `card`, so the card asked beside it would
    /// show its own answer: on Keys, a card about keys that names the key
    /// chosen, or a chord card whose answer is the home chord shown, as G
    /// major's neighbors line answers "a fifth above G major?", its own
    /// key "a fifth below D major?" and its I chord "the IV chord in D
    /// major?", and a card about the scale shown as a mode, G Ionian or E
    /// Aeolian, whose notes its neck shows; on Modes, a card about the
    /// mode shown, and beside G Ionian or E Aeolian what G major's or E
    /// minor's page answers, as their panel shows that key's notes and
    /// chords.
    public func answers(_ card: Card) -> Bool {
        switch self {
        case .keys(let key, let ring):
            guard !Cards.modeDecks.contains(card.deck) else {
                return Cards.about(key.scale(on: ring)).contains { $0.id == card.id }
            }
            let names = Set([key.name, Key(key.tonic).name])
            let homeChord = key.scale(on: ring).chords()[0].chord
            return names.contains { card.prompt.contains($0) || card.answer.contains($0) }
                || (Self.chordDecks.contains(card.deck) && Chord(symbol: card.answer) == homeChord)
        case .modes(let modal):
            return Cards.about(modal).contains { $0.id == card.id }
                || (modal.mode.isYardstick && showing(.keys).answers(card))
        }
    }

    /// The page a fifth up, clockwise on the circle, in the same view on
    /// the same ring: D major from G major, B minor from E minor, D
    /// Mixolydian from G Mixolydian.
    public var fifthUp: TheoryPage {
        switch self {
        case .keys(let key, let ring): .keys(key.neighbors.dominant, on: ring)
        case .modes(let modal): .modes(modal.fifthUp)
        }
    }

    /// The page with a song's key chosen, in the view it is in, as Learn
    /// This Key chooses it: a minor song's own key, A minor on Keys and A
    /// Aeolian on Modes, never the C major of its notes; a song in another
    /// mode its parent key on Keys, as Keys shows a mode.
    public func choosing(_ songKey: ModalScale) -> TheoryPage {
        choosing(songKey.parent, on: Self.ring(of: songKey))
    }

    /// The circle's ring `modal` is at on Keys: an Aeolian is the minor
    /// key it is, on the inner ring; any other mode is at its parent's
    /// major.
    private static func ring(of modal: ModalScale) -> Key.Ring {
        modal.mode == .aeolian ? .relativeMinor : .major
    }

    /// The decks whose answer is a chord, so the home chord shown answers
    /// one; a Fretboard card's "G" is a note.
    private static let chordDecks: Set<Card.Deck> = [.primaryChords, .minorChords]

    /// The page with `key`'s place chosen on `ring`, in the view it is in:
    /// on Modes, its family from that major or minor, as a note on the
    /// Modes circle shows it, so a song's key never leaves the mode before
    /// it shown.
    public func choosing(_ key: Key, on ring: Key.Ring = .major) -> TheoryPage {
        switch self {
        case .keys: .keys(key, on: ring)
        case .modes: .modes(key.scale(on: ring))
        }
    }
}
