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
        case .keys: .keys(key, on: modal.mode == .aeolian ? .relativeMinor : .major)
        case .modes: .modes(modal)
        }
    }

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
