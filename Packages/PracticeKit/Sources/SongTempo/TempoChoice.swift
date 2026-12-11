import Library

/// What Song Tempo has chosen (docs/design.md, *Songs*): a correction of
/// the tempo there is, or none to keep it; a tempo of the person's own,
/// tapped or typed; and the tempo field, closed, asked to open, or typed
/// in. One value, so the field can't be typed in without what to put back
/// on Escape, or say a tempo was refused once it has closed.
public struct TempoChoice: Equatable, Sendable {
    /// The correction chosen; nil keeps the tempo there is.
    public private(set) var chosen: TempoCorrection?
    /// A tempo of the person's own, tapped or typed, that nothing listed
    /// gives; nil before there is one.
    public private(set) var own: TempoCorrection?
    /// The tempo field.
    public private(set) var field = Field.closed
    /// How many times the field was asked to open, so each request is
    /// told from the last.
    private var requests = 0

    /// The tempo field, a button until it is clicked or asked to open.
    public enum Field: Equatable, Sendable {
        /// A button showing the tempo chosen.
        case closed
        /// Asked to open, by a digit pressed or the empty own row chosen,
        /// and not yet typed in.
        case opening(Opening)
        /// Typed in.
        case typing(Typing)
    }

    /// A request to open the field, with the digits pressed so far: those
    /// pressed before the field has the keyboard are typed into it. Nil
    /// digits open it on the tempo there is.
    public struct Opening: Equatable, Sendable {
        /// The digits pressed so far.
        public let digits: String?
        /// Which request this is: a new one for every press.
        public let request: Int
    }

    /// The field while it is typed in.
    public struct Typing: Equatable, Sendable {
        /// What was chosen as typing began, to put back on Escape.
        fileprivate let chosenBefore: TempoCorrection?
        fileprivate let ownBefore: TempoCorrection?
        /// Whether what's typed is a song's tempo: Return can't use one
        /// that isn't.
        public fileprivate(set) var isATempo = true
        /// The number Return was refused on, outside a song's tempos, or
        /// nil when it was no number; nil too once typing goes on.
        public fileprivate(set) var refused: Refusal?
        /// The latest request to open the field, if it was asked to.
        public fileprivate(set) var opening: Opening?
    }

    /// Return refused on what was typed: a number no song's tempo is, or
    /// none (nil).
    public struct Refusal: Equatable, Sendable {
        /// The number typed, if it was one.
        public let bpm: Double?
    }

    /// The sheet as it opens, with `chosen` chosen (a preview's).
    public init(chosen: TempoCorrection? = nil) {
        self.chosen = chosen
    }

    /// Whether the field is typed in: it takes Space, T and Escape then.
    public var isTyping: Bool {
        guard case .typing = field else { return false }
        return true
    }

    /// The number Return was refused on, while the field is typed in.
    public var refused: Refusal? {
        guard case .typing(let typing) = field else { return nil }
        return typing.refused
    }

    /// The latest request to open the field, until it closes.
    public var opening: Opening? {
        switch field {
        case .closed: nil
        case .opening(let opening): opening
        case .typing(let typing): typing.opening
        }
    }

    /// Whether the person's own tempo is the one chosen.
    public var isOwnChosen: Bool { own != nil && chosen == own }

    /// Whether Return does anything: a tempo to use, or one to keep when
    /// the song `hasTempo`, and not while what's typed is no tempo. A
    /// tempo can be changed only when the journal is open (`canCorrect`).
    public func canUse(hasTempo: Bool, canCorrect: Bool) -> Bool {
        if case .typing(let typing) = field, !typing.isATempo { return false }
        return chosen == nil ? hasTempo : canCorrect
    }

    /// Whether there is anything to cancel: not with a confirmed tempo
    /// (one the song `hasTempo` and that `isEstimated` not) and nothing
    /// else chosen, where Done alone closes the sheet.
    public func canCancel(hasTempo: Bool, isEstimated: Bool) -> Bool {
        !(hasTempo && !isEstimated && chosen == nil)
    }
}

/// Choosing a tempo.
extension TempoChoice {
    /// A listed row chosen: `correction`, or nil for the tempo there is.
    public mutating func choose(_ correction: TempoCorrection?) {
        chosen = correction
        forgetRefusal()
    }

    /// The person's own row chosen: their tempo, once there is one;
    /// before, the field opens for it to be typed.
    public mutating func chooseOwn() {
        if let own { chosen = own } else { ask(digits: nil) }
        forgetRefusal()
    }

    /// `bpm` typed, or stepped to by − and +: the tempo there is, the
    /// correction of `tempo` listed that gives it, or a tempo of the
    /// person's own.
    public mutating func choose(typing bpm: Int, in tempo: CorrectableTempo) {
        let typed = tempo.choice(typing: bpm)
        if case .typed = typed { own = typed }
        chosen = typed
        forgetRefusal()
    }

    /// What taps came to, `reading`, for a song that `hasTempo` or not: a
    /// tempo listed is chosen, and one of the person's own is offered.
    /// Taps rush, so with a tempo listed a tempo of their own is chosen
    /// only once it was.
    public mutating func hear(_ reading: TapReading?, hasTempo: Bool) {
        switch reading {
        case .matchesTempo: chosen = nil
        case .matches(let correction): chosen = correction
        case .differs(let bpm), .near(_, let bpm):
            let ownWasChosen = isOwnChosen
            own = .tapped(bpm: bpm)
            if !hasTempo || ownWasChosen { chosen = own }
        case .tooFast, .tooSlow, nil: break
        }
        forgetRefusal()
    }

    private mutating func forgetRefusal() {
        guard case .typing(var typing) = field else { return }
        typing.refused = nil
        field = .typing(typing)
    }
}

/// The tempo field.
extension TempoChoice {
    /// `digit` pressed with the field a button, or before it has the
    /// keyboard: it opens with every digit pressed so far, so none is lost
    /// when two come before the field sees the first.
    public mutating func press(digit: Int) {
        ask(digits: (opening?.digits ?? "") + "\(digit)")
    }

    private mutating func ask(digits: String?) {
        requests += 1
        let opening = Opening(digits: digits, request: requests)
        switch field {
        case .closed, .opening: field = .opening(opening)
        case .typing(var typing):
            typing.opening = opening
            field = .typing(typing)
        }
    }

    /// The field opened: Escape puts back what is chosen now.
    public mutating func beginTyping() {
        field = .typing(Typing(chosenBefore: chosen, ownBefore: own, opening: opening))
    }

    /// The field's text now reads as `bpm`, or as no number: a song's
    /// tempo is chosen as it's typed, so Return uses it.
    public mutating func type(_ bpm: Double?, in tempo: CorrectableTempo) {
        forgetRefusal()
        let isATempo = bpm.map { TempoCorrection.songTempos.contains($0.rounded()) } ?? false
        if case .typing(var typing) = field {
            typing.isATempo = isATempo
            field = .typing(typing)
        }
        if isATempo, let bpm { choose(typing: Int(bpm.rounded()), in: tempo) }
    }

    /// Return on what isn't a song's tempo: the field stays open, saying
    /// so.
    public mutating func refuse(_ bpm: Double?) {
        guard case .typing(var typing) = field else { return }
        typing.refused = Refusal(bpm: bpm)
        field = .typing(typing)
    }

    /// The field closed with the tempo typed or chosen another way.
    public mutating func endTyping() {
        field = .closed
    }

    /// Escape, or a click away from what can't be a tempo: the field
    /// closes, and what was chosen as typing began comes back.
    public mutating func cancelTyping() {
        if case .typing(let typing) = field {
            chosen = typing.chosenBefore
            own = typing.ownBefore
        }
        field = .closed
    }
}
