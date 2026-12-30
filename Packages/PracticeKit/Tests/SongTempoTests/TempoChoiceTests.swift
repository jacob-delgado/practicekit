import Library
import SongTempo
import Testing

/// Song Tempo's choice and its tempo field, as the sheet changes them.
struct TempoChoiceTests {
    /// A song at 92 found at 92: Halve gives 46, Double 184.
    private static let tempo = CorrectableTempo(fullSpeed: 92)
    /// A song with no tempo found.
    private static let noTempo = CorrectableTempo(fullSpeed: nil)

    /// `hasTempo` as a song's tempo: 92, or none.
    private static func tempo(if hasTempo: Bool) -> CorrectableTempo {
        hasTempo ? tempo : noTempo
    }

    @Test func aListedRowIsChosen() {
        // Arrange
        var choice = TempoChoice()

        // Act
        choice.choose(.halve)

        // Assert
        #expect(choice.chosen == .halve)
    }

    @Test(arguments: [(92, nil), (46, TempoCorrection.halve), (120, .typed(bpm: 120))])
    func typingATempoChoosesWhatGivesIt(bpm: Int, chosen: TempoCorrection?) {
        // Arrange
        var choice = TempoChoice()

        // Act
        choice.choose(bpm: bpm, in: Self.tempo)

        // Assert
        #expect(choice.chosen == chosen)
    }

    /// A tempo the song has, or a correction listed gives, isn't the
    /// person's own as well: only one nothing listed gives is.
    @Test(arguments: [(92, nil), (46, nil), (120, TempoCorrection.typed(bpm: 120))])
    func aTempoTypedIsYourOwnOnlyWhereNothingListedGivesIt(bpm: Int, own: TempoCorrection?) {
        // Arrange
        var choice = TempoChoice()

        // Act
        choice.choose(bpm: bpm, in: Self.tempo)

        // Assert
        #expect(choice.own == own)
    }

    @Test func aTempoTypedThatNothingListedGivesIsThePersonsOwn() {
        // Arrange
        var choice = TempoChoice()

        // Act
        choice.choose(bpm: 120, in: Self.tempo)
        choice.choose(nil)

        // Assert: kept, to choose again
        #expect(choice.own == .typed(bpm: 120))
        #expect(!choice.isOwnChosen)
    }

    @Test func theOwnRowChoosesTheOwnTempo() {
        // Arrange
        var choice = TempoChoice()
        choice.choose(bpm: 120, in: Self.tempo)
        choice.choose(nil)

        // Act
        choice.chooseOwn()

        // Assert
        #expect(choice.chosen == .typed(bpm: 120))
        #expect(choice.isOwnChosen)
        #expect(choice.field == .closed)
    }

    /// Before there is a tempo of their own, the own row asks the field
    /// to open for one, and what was chosen, the tempo found or a
    /// correction, stays chosen until it is typed.
    @Test(arguments: [nil, TempoCorrection.halve] as [TempoCorrection?])
    func theOwnRowWithNoOwnTempoAsksForOneKeepingWhatIsChosen(chosen: TempoCorrection?) throws {
        // Arrange
        var choice = TempoChoice(chosen: chosen)

        // Act
        choice.chooseOwn()

        // Assert
        let opening = try #require(choice.opening, "the field is asked to open")
        #expect(opening.digits == nil)
        #expect(choice.chosen == chosen)
        #expect(!choice.isTyping)
    }

    @Test func digitsPressedBeforeTheFieldHasTheKeyboardAreAllKept() {
        // Arrange
        var choice = TempoChoice()
        choice.press(digit: 1)
        let first = choice.opening

        // Act: a second before the field opens, a third as it types
        choice.press(digit: 2)
        choice.beginTyping()
        choice.press(digit: 0)

        // Assert: each a request of its own
        #expect(first?.digits == "1")
        #expect(choice.opening?.digits == "120")
        #expect(choice.opening?.request != first?.request)
        #expect(choice.isTyping)
    }

    @Test func whatsTypedIsChosenAsItsTyped() throws {
        // Arrange
        var choice = TempoChoice()
        choice.beginTyping()

        // Act
        try choice.type(46, in: Self.tempo)

        // Assert
        #expect(choice.chosen == .halve)
        #expect(choice.canUse(in: Self.tempo, canCorrect: true))
    }

    @Test(arguments: [nil, 300.0, 12.0])
    func whatIsNoSongsTempoCantBeUsed(typed: Double?) throws {
        // Arrange
        var choice = TempoChoice()
        choice.beginTyping()

        // Act
        try choice.type(typed, in: Self.tempo)

        // Assert: nothing chosen from it, and Return does nothing
        #expect(choice.chosen == nil)
        #expect(choice.typed == .noTempo)
        #expect(!choice.canUse(in: Self.tempo, canCorrect: true))
    }

    @Test func aRefusalIsSaidUntilTypingGoesOn() throws {
        // Arrange
        var choice = TempoChoice()
        choice.beginTyping()
        try choice.type(300, in: Self.tempo)

        // Act: Return, then another digit
        try choice.refuse(300)
        let said = choice.refused
        try choice.type(30, in: Self.tempo)

        // Assert
        #expect(said?.bpm == 300)
        #expect(choice.refused == nil)
        #expect(choice.typed == .noTempo)
    }

    @Test func aRefusalGoesWithTheField() throws {
        // Arrange
        var choice = TempoChoice()
        choice.beginTyping()
        try choice.refuse(nil)

        // Act
        try choice.endTyping()

        // Assert
        #expect(choice.refused == nil)
        #expect(choice.field == .closed)
    }

    @Test func aRowChosenWhileTypingForgetsTheRefusal() throws {
        // Arrange
        var choice = TempoChoice()
        choice.beginTyping()
        try choice.refuse(300)

        // Act
        choice.choose(.double)

        // Assert
        #expect(choice.refused == nil)
    }

    /// What the field says only while it is typed in, by name.
    struct FieldEdit: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let edit: @Sendable (inout TempoChoice) throws(TempoChoice.NotTyping) -> Void
    }

    static let everyFieldEdit = [
        FieldEdit(testDescription: "Typed") { choice throws(TempoChoice.NotTyping) in
            try choice.type(120, in: Self.tempo)
        },
        FieldEdit(testDescription: "Refused") { choice throws(TempoChoice.NotTyping) in
            try choice.refuse(300)
        },
        FieldEdit(testDescription: "Ended") { choice throws(TempoChoice.NotTyping) in
            try choice.endTyping()
        },
        FieldEdit(testDescription: "Cancelled") { choice throws(TempoChoice.NotTyping) in
            try choice.cancelTyping()
        },
    ]

    @Test(arguments: everyFieldEdit)
    func aFieldEditWithTheFieldNotTypedInIsRefused(_ fieldEdit: FieldEdit) {
        // Arrange: asked to open by a digit, not typed in yet
        var choice = TempoChoice(chosen: .halve)
        choice.press(digit: 1)
        let asked = choice

        // Act
        let refused: TempoChoice.NotTyping?
        do {
            try fieldEdit.edit(&choice)
            refused = nil
        } catch {
            refused = error
        }

        // Assert: nothing chosen, said or closed
        #expect(refused == TempoChoice.NotTyping())
        #expect(choice == asked)
    }

    @Test func escapePutsBackWhatWasChosenAsTypingBegan() throws {
        // Arrange: Halve chosen, then 120 typed
        var choice = TempoChoice(chosen: .halve)
        choice.beginTyping()
        try choice.type(120, in: Self.tempo)

        // Act
        try choice.cancelTyping()

        // Assert
        #expect(choice.chosen == .halve)
        #expect(choice.own == nil)
        #expect(choice.field == .closed)
    }

    @Test func theFieldClosedKeepsWhatWasTyped() throws {
        // Arrange
        var choice = TempoChoice()
        choice.press(digit: 1)
        choice.beginTyping()
        try choice.type(120, in: Self.tempo)

        // Act
        try choice.endTyping()

        // Assert
        #expect(choice.chosen == .typed(bpm: 120))
        #expect(choice.opening == nil)
    }

    @Test(arguments: [
        (TapReading.matchesTempo, nil),
        (.matches(.double), TempoCorrection.double),
        (.tooFast, .halve),
        (.tooSlow, .halve),
    ])
    func tapsAgreeingWithATempoListedChooseIt(reading: TapReading, chosen: TempoCorrection?) {
        // Arrange
        var choice = TempoChoice(chosen: .halve)

        // Act
        choice.hear(reading, in: Self.tempo)

        // Assert
        #expect(choice.chosen == chosen)
    }

    @Test func tapsOfTheirOwnBesideATempoListedAreOfferedNotChosen() {
        // Arrange
        var choice = TempoChoice()

        // Act
        choice.hear(.differs(bpm: 120), in: Self.tempo)

        // Assert: taps rush
        #expect(choice.own == .tapped(bpm: 120))
        #expect(choice.chosen == nil)
    }

    /// The first taps are often unsteady: a tempo of their own, offered
    /// beside the tempo listed, goes once the taps settle on one listed.
    @Test(arguments: [TapReading.matchesTempo, .matches(.halve)])
    func tapsSettlingOnATempoListedTakeTheirOwnOfferedAway(settled: TapReading) {
        // Arrange: an unsteady start, offered beside the tempo listed
        var choice = TempoChoice()
        choice.hear(.differs(bpm: 57), in: Self.tempo)

        // Act
        choice.hear(settled, in: Self.tempo)

        // Assert
        #expect(choice.own == nil)
    }

    /// A tempo typed is the person's on purpose: taps matching a tempo
    /// listed leave it offered.
    @Test func tapsSettlingOnATempoListedLeaveATempoTyped() {
        // Arrange: 120 typed, then the tempo there is chosen
        var choice = TempoChoice()
        choice.choose(bpm: 120, in: Self.tempo)
        choice.choose(nil)

        // Act
        choice.hear(.matches(.halve), in: Self.tempo)

        // Assert
        #expect(choice.own == .typed(bpm: 120))
        #expect(choice.chosen == .halve)
    }

    @Test func tapsOfTheirOwnAreChosenWithNoTempoToKeep() {
        // Arrange
        var choice = TempoChoice()

        // Act
        choice.hear(.differs(bpm: 120), in: Self.noTempo)

        // Assert
        #expect(choice.chosen == .tapped(bpm: 120))
    }

    @Test func tapsGoingOnMoveTheOwnTempoOnceChosen() {
        // Arrange
        var choice = TempoChoice()
        choice.hear(.near(nil, bpm: 98), in: Self.tempo)
        choice.chooseOwn()

        // Act
        choice.hear(.near(nil, bpm: 97), in: Self.tempo)

        // Assert
        #expect(choice.chosen == .tapped(bpm: 97))
    }

    @Test(arguments: [
        (nil, true, false, false),
        (nil, true, true, true),
        (nil, false, false, true),
        (TempoCorrection.halve, true, false, true),
    ])
    func cancelIsOfferedWithSomethingToCancel(
        chosen: TempoCorrection?, hasTempo: Bool, isEstimated: Bool, offered: Bool
    ) {
        // Arrange
        let choice = TempoChoice(chosen: chosen)

        // Act
        let canCancel = choice.canCancel(in: Self.tempo(if: hasTempo), isEstimated: isEstimated)

        // Assert
        #expect(canCancel == offered)
    }

    @Test(arguments: [
        (nil, true, false, true),
        (nil, false, true, false),
        (TempoCorrection.halve, true, true, true),
        (TempoCorrection.halve, true, false, false),
    ])
    func returnUsesATempoOnlyWhereItCan(
        chosen: TempoCorrection?, hasTempo: Bool, canCorrect: Bool, usable: Bool
    ) {
        // Arrange
        let choice = TempoChoice(chosen: chosen)

        // Act
        let canUse = choice.canUse(in: Self.tempo(if: hasTempo), canCorrect: canCorrect)

        // Assert
        #expect(canUse == usable)
    }
}
