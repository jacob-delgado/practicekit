/// What the Theory page shows (docs/design.md, *Theory and cards*): a key
/// chosen on the circle of fifths, or one mode of a key's family. Each
/// view carries the other's choice across: Keys shows the parent key of
/// the mode shown, and Modes shows a key from its own major, the first of
/// its family (G Ionian for G major).
public enum TheoryPage: Hashable, Sendable {
    /// Keys, with this key chosen.
    case keys(Key)
    /// Modes, showing this mode.
    case modes(ModalScale)

    /// Which view it is, named as the lessons' chapters are.
    public var showing: TheoryLesson.Chapter {
        switch self {
        case .keys: .keys
        case .modes: .modes
        }
    }

    /// The key chosen, or the parent key of the mode shown.
    public var key: Key {
        switch self {
        case .keys(let key): key
        case .modes(let modal): modal.parent
        }
    }

    /// The mode shown, or the chosen key's own major.
    public var modal: ModalScale {
        switch self {
        case .keys(let key): key.mode(.ionian)
        case .modes(let modal): modal
        }
    }

    /// The page in `chapter`'s view, keeping what it shows: G Mixolydian
    /// turns to C major, and G major to G Ionian.
    public func showing(_ chapter: TheoryLesson.Chapter) -> TheoryPage {
        switch chapter {
        case .keys: .keys(key)
        case .modes: .modes(modal)
        }
    }

    /// The page with `key` chosen, in the view it is in: on Modes, its
    /// family from its own major, as a note on the Modes circle shows it,
    /// so a song's key never leaves the mode before it shown.
    public func choosing(_ key: Key) -> TheoryPage {
        switch self {
        case .keys: .keys(key)
        case .modes: .modes(key.mode(.ionian))
        }
    }
}
