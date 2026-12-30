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
        /// What's typed, as Return takes it.
        public fileprivate(set) var typed = Typed.aTempo
        /// The latest request to open the field, if it was asked to.
        public fileprivate(set) var opening: Opening?
    }

    /// What's typed in the field, as Return takes it.
    public enum Typed: Equatable, Sendable {
        /// A song's tempo, which Return uses.
        case aTempo
        /// No song's tempo, which Return can't use.
        case noTempo
        /// No song's tempo, which Return was refused on: said until
        /// typing goes on.
        case refused(Refusal)
    }

    /// Return refused on what was typed: a number no song's tempo is, or
    /// none (nil).
    public struct Refusal: Equatable, Sendable {
        /// The number typed, if it was one.
        public let bpm: Double?
    }

    /// The field said what's typed in it, or closed, while it wasn't
    /// typed in: each of those comes between ``beginTyping()`` and its
    /// end.
    public struct NotTyping: Error, Equatable, Sendable {
        /// The refusal.
        public init() {}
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

    /// What's typed, while the field is typed in.
    public var typed: Typed? {
        guard case .typing(let typing) = field else { return nil }
        return typing.typed
    }

    /// The number Return was refused on, while the field is typed in.
    public var refused: Refusal? {
        guard case .refused(let refusal)? = typed else { return nil }
        return refusal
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

    /// Whether Return does anything: a tempo to use, or the song's
    /// `tempo` to keep when it has one, and not while what's typed is no
    /// tempo. A tempo can be changed only when the journal is open
    /// (`canCorrect`).
    public func canUse(in tempo: CorrectableTempo, canCorrect: Bool) -> Bool {
        if let typed, typed != .aTempo { return false }
        return chosen == nil ? tempo.fullSpeed != nil : canCorrect
    }

    /// Whether there is anything to cancel: not with a confirmed tempo
    /// (the song's `tempo`, which `isEstimated` not) and nothing else
    /// chosen, where Done alone closes the sheet.
    public func canCancel(in tempo: CorrectableTempo, isEstimated: Bool) -> Bool {
        !(tempo.fullSpeed != nil && !isEstimated && chosen == nil)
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
    public mutating func choose(bpm: Int, in tempo: CorrectableTempo) {
        let typed = tempo.choice(typing: bpm)
        if case .typed = typed { own = typed }
        chosen = typed
        forgetRefusal()
    }

    /// What taps came to, `reading`, for a song at `tempo`, or with none:
    /// a tempo listed is chosen, and one of the person's own is offered.
    /// Taps rush, so with a tempo listed a tempo of their own is chosen
    /// only once it was. The first taps are often unsteady, so a tapped
    /// tempo offered and not chosen goes once the taps match one listed;
    /// a typed one stays.
    public mutating func hear(_ reading: TapReading?, in tempo: CorrectableTempo) {
        switch reading {
        case .matchesTempo:
            forgetUnsteadyTaps()
            chosen = nil
        case .matches(let correction):
            forgetUnsteadyTaps()
            chosen = correction
        case .differs(let bpm), .near(_, let bpm):
            let ownWasChosen = isOwnChosen
            own = .tapped(bpm: bpm)
            if tempo.fullSpeed == nil || ownWasChosen { chosen = own }
        case .tooFast, .tooSlow, nil: break
        }
        forgetRefusal()
    }

    /// Takes away a tapped tempo of the person's own that was offered
    /// and not chosen.
    private mutating func forgetUnsteadyTaps() {
        guard case .tapped? = own, !isOwnChosen else { return }
        own = nil
    }

    private mutating func forgetRefusal() {
        guard case .typing(var typing) = field, case .refused = typing.typed else { return }
        typing.typed = .noTempo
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
    /// tempo is chosen as it's typed, so Return uses it. Refused unless
    /// typing.
    public mutating func type(_ bpm: Double?, in tempo: CorrectableTempo) throws(NotTyping) {
        guard case .typing(var typing) = field else { throw NotTyping() }
        let isATempo = bpm.map { TempoCorrection.songTempos.contains($0.rounded()) } ?? false
        typing.typed = isATempo ? .aTempo : .noTempo
        field = .typing(typing)
        if isATempo, let bpm { choose(bpm: Int(bpm.rounded()), in: tempo) }
    }

    /// Return on what isn't a song's tempo: the field stays open, saying
    /// so. Refused unless typing.
    public mutating func refuse(_ bpm: Double?) throws(NotTyping) {
        guard case .typing(var typing) = field else { throw NotTyping() }
        typing.typed = .refused(Refusal(bpm: bpm))
        field = .typing(typing)
    }

    /// The field closed with the tempo typed or chosen another way.
    /// Refused unless typing.
    public mutating func endTyping() throws(NotTyping) {
        guard case .typing = field else { throw NotTyping() }
        field = .closed
    }

    /// Escape, or a click away from what can't be a tempo: the field
    /// closes, and what was chosen as typing began comes back. Refused
    /// unless typing.
    public mutating func cancelTyping() throws(NotTyping) {
        guard case .typing(let typing) = field else { throw NotTyping() }
        chosen = typing.chosenBefore
        own = typing.ownBefore
        field = .closed
    }
}
