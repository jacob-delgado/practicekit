import PracticeVocabulary
import Testing
import Theory

struct ChordTimelineTests {
    private static func chord(_ symbol: String) -> Chord {
        Chord(symbol: symbol) ?? Chord(root: PitchClass(0), quality: .major)
    }

    /// G at 0, C at 4, D at 8.
    private static let draft = ChordTimeline(changes: [
        .init(time: 8, chord: chord("D")), .init(time: 0, chord: chord("G")),
        .init(time: 4, chord: chord("C")),
    ])

    @Test func changesAreKeptByTimeAndRepeatsMerge() {
        // Act
        let timeline = ChordTimeline(changes: [
            .init(time: 0, chord: Self.chord("G")), .init(time: 2, chord: Self.chord("G")),
            .init(time: 4, chord: Self.chord("C")),
        ])

        // Assert: the second G was no change
        #expect(timeline.changes.map(\.chord.symbol) == ["G", "C"])
        #expect(Self.draft.changes.map(\.time) == [0, 4, 8])
        #expect(Self.draft.source == .found)
    }

    @Test(arguments: [(0.0, 0), (3.99, 0), (4.0, 1), (100.0, 2)])
    func theChordSoundingIsTheLastToHaveStarted(time: Double, index: Int) {
        // Act & Assert
        #expect(Self.draft.index(at: time) == index)
    }

    /// A lyric line's chords: the one sounding as it starts, then each
    /// change before the next line.
    @Test(arguments: [
        (0.0, 4.0, ["G"]), (2.0, 9.0, ["G", "C", "D"]), (-1.0, 3.0, ["G"]), (5.0, 6.0, ["C"]),
        (9.0, Double.infinity, ["D"]),
        // Sung from just before C, as a pickup into it: C leads
        (3.7, 9.0, ["C", "D"]),
    ])
    func theChordsOverAStretchAreTheOneSoundingAndEachChangeInIt(
        start: Double, end: Double, symbols: [String]
    ) {
        // Act
        let chords = Self.draft.chords(from: start, until: end)

        // Assert
        #expect(chords.map(\.symbol) == symbols)
    }

    @Test(arguments: [(-1.0, 0), (0.0, 1), (3.99, 1), (4.0, 2), (8.0, nil)] as [(Double, Int?)])
    func theNextChangeIsTheFirstToStartAfter(time: Double, index: Int?) {
        // Act & Assert
        #expect(Self.draft.next(after: time) == index)
    }

    /// Beats every half second from the start.
    private static let beats = (0..<24).map { Double($0) * 0.5 }

    /// On the beat C starts on, 8 beats on from G's; on the last beat
    /// before it, 1; past it, the beats to D.
    @Test(arguments: [(0.0, 8), (0.2, 8), (3.5, 1), (3.7, 1), (4.2, 8)])
    func theBeatsToTheNextChangeCountFromTheBeatPlaying(time: Double, count: Int) {
        // Act & Assert
        #expect(Self.draft.beatsUntilNextChange(at: time, on: Self.beats) == count)
    }

    @Test func aChangeOffTheBeatIsCountedToTheBeatNearestIt() {
        // Arrange: C added by hand a little after its beat at 4
        let timeline = ChordTimeline(changes: [
            .init(time: 0, chord: Self.chord("G")), .init(time: 4.15, chord: Self.chord("C")),
        ])

        // Act
        let count = timeline.beatsUntilNextChange(at: 0, on: Self.beats)

        // Assert
        #expect(count == 8)
    }

    @Test func withoutBeatsOrAChangeAheadThereIsNoCount() {
        // Act & Assert
        #expect(Self.draft.beatsUntilNextChange(at: 0, on: []) == nil)
        #expect(Self.draft.beatsUntilNextChange(at: 9, on: Self.beats) == nil)
    }

    @Test func eachChordLastsUntilTheNextOrTheSongsEnd() {
        // Act & Assert
        #expect(Self.draft.end(of: 0, songEnd: 12) == 4)
        #expect(Self.draft.end(of: 2, songEnd: 12) == 12)
    }

    @Test func renamingCorrectsTheDraft() {
        // Arrange
        var timeline = Self.draft

        // Act
        timeline.rename(1, to: Self.chord("Cm"))

        // Assert
        #expect(timeline.changes.map(\.chord.symbol) == ["G", "Cm", "D"])
        #expect(timeline.source == .corrected)
    }

    /// Chords a person added, never found, stay theirs as they change
    /// them: a draft found later replaces only what they say may go.
    @Test func chordsAddedStayAddedAsTheyChange() {
        // Arrange: G added, none found
        var timeline = ChordTimeline(source: .added)
        timeline.add(Self.chord("G"), at: 0)

        // Act
        timeline.add(Self.chord("C"), at: 4)
        timeline.rename(0, to: Self.chord("Em"))

        // Assert
        #expect(timeline.source == .added)
        #expect(timeline.isChangedByAPerson)
    }

    @Test func removingAChangeLetsTheOneBeforeLastLonger() {
        // Arrange
        var timeline = Self.draft

        // Act
        timeline.remove(1)

        // Assert: G now runs to D
        #expect(timeline.changes.map(\.chord.symbol) == ["G", "D"])
        #expect(timeline.end(of: 0, songEnd: 12) == 8)
    }

    @Test func addingAChordSplitsTheOneSoundingOrRenamesAChangeThere() {
        // Arrange
        var timeline = Self.draft

        // Act: Em at 6 (in C), then A at 8.02 (D's start)
        timeline.add(Self.chord("Em"), at: 6)
        timeline.add(Self.chord("A"), at: 8.02)

        // Assert
        #expect(timeline.changes.map(\.chord.symbol) == ["G", "C", "Em", "A"])
        #expect(timeline.changes.map(\.time) == [0, 4, 6, 8])
    }

    /// The journal keeps one change at a time, so a removal put back at a
    /// time a chord was added since leaves the one added since.
    @Test func aRemovalPutBackWhereAChordWasAddedSinceKeepsTheOneAdded() {
        // Arrange: G C D, the C removed, then E added where it was
        var timeline = ChordTimeline(changes: [
            .init(time: 0, chord: Self.chord("G")), .init(time: 4, chord: Self.chord("C")),
            .init(time: 8, chord: Self.chord("D")),
        ])
        let removal = timeline.edit { $0.remove(1) }
        timeline.add(Self.chord("E"), at: 4)

        // Act
        timeline.undo(removal)

        // Assert
        #expect(timeline.changes.map(\.chord.symbol) == ["G", "E", "D"])
        #expect(timeline.changes.map(\.time) == [0, 4, 8])
    }

    @Test func changesGivenAtOneTimeKeepTheFirst() {
        // Act
        let timeline = ChordTimeline(changes: [
            .init(time: 0, chord: Self.chord("G")), .init(time: 4, chord: Self.chord("C")),
            .init(time: 4, chord: Self.chord("Am")),
        ])

        // Assert
        #expect(timeline.changes.map(\.chord.symbol) == ["G", "C"])
    }

    /// Undoing a removal puts back what it took, the chord and a repeat of
    /// the one before that it merged away, and keeps what changed since.
    @Test func aRemovalPutBackKeepsWhatChangedSince() {
        // Arrange: G C G, the C removed, so one long G, then a D added
        var timeline = ChordTimeline(changes: [
            .init(time: 0, chord: Self.chord("G")), .init(time: 4, chord: Self.chord("C")),
            .init(time: 8, chord: Self.chord("G")),
        ])
        let removal = timeline.edit { $0.remove(1) }
        timeline.add(Self.chord("D"), at: 12)

        // Act
        timeline.undo(removal)

        // Assert
        #expect(timeline.changes.map(\.chord.symbol) == ["G", "C", "G", "D"])
        #expect(timeline.changes.map(\.time) == [0, 4, 8, 12])
    }

    /// Undoing a rename names the chord back; one that merged with the
    /// chord before, the D named G after a G, puts the change back.
    @Test(arguments: ["C", "G"])
    func undoingARenamePutsTheChordBack(renamedTo symbol: String) {
        // Arrange: G D Em, the D renamed
        var timeline = ChordTimeline(changes: [
            .init(time: 0, chord: Self.chord("G")), .init(time: 4, chord: Self.chord("D")),
            .init(time: 8, chord: Self.chord("Em")),
        ])
        let before = timeline.changes
        let rename = timeline.edit { $0.rename(1, to: Self.chord(symbol)) }

        // Act
        timeline.undo(rename)

        // Assert
        #expect(timeline.changes == before)
    }

    /// Undoing a chord added takes it out, and keeps a rename made since
    /// of another.
    @Test func undoingAnAddKeepsWhatChangedSince() {
        // Arrange: G D, an Am added at 6, then the D named C
        var timeline = ChordTimeline(changes: [
            .init(time: 0, chord: Self.chord("G")), .init(time: 4, chord: Self.chord("D")),
        ])
        let adding = timeline.edit { $0.add(Self.chord("Am"), at: 6) }
        timeline.rename(1, to: Self.chord("C"))

        // Act
        timeline.undo(adding)

        // Assert
        #expect(timeline.changes.map(\.chord.symbol) == ["G", "C"])
        #expect(!adding.isEmpty)
    }

    /// An edit measures the chords before and after itself, so its Undo
    /// takes out only what it brought: an Edit measured from chords not
    /// yet read, none, brought every chord, and its Undo took them all.
    @Test func anEditHoldsOnlyWhatItChanged() {
        // Arrange: G D Em, as read
        var timeline = ChordTimeline(
            changes: [
                .init(time: 0, chord: Self.chord("G")), .init(time: 4, chord: Self.chord("D")),
                .init(time: 8, chord: Self.chord("Em")),
            ], source: .corrected)
        let read = timeline.changes

        // Act
        let adding = timeline.edit { $0.add(Self.chord("Am"), at: 6) }
        timeline.undo(adding)

        // Assert: only the Am went
        #expect(adding.brought == [.init(time: 6, chord: Self.chord("Am"))])
        #expect(adding.took.isEmpty)
        #expect(timeline.changes == read)
    }

    /// A chord added to a song with none, then undone, leaves none: no
    /// one's work for a new draft to ask about.
    @Test func aChordAddedThenUndoneLeavesNoOnesWork() {
        // Arrange: a song with no chords
        var timeline = ChordTimeline(source: .added)
        let adding = timeline.edit { $0.add(Self.chord("Am7"), at: 0) }

        // Act
        timeline.undo(adding)

        // Assert
        #expect(timeline.changes.isEmpty)
        #expect(!timeline.isChangedByAPerson)
    }

    /// Intro 0–8, verse 8–24, chorus 24–40, verse 40–56.
    private static let sections = SongSections([
        SongSection(name: "Intro", start: 0, end: 8), SongSection(name: "Verse", start: 8, end: 24),
        SongSection(name: "Chorus", start: 24, end: 40),
        SongSection(name: "Verse", start: 40, end: 56),
    ])

    /// G and D in the intro, C in both verses, D again in the chorus.
    private static let song = ChordTimeline(changes: [
        .init(time: 0, chord: chord("G")), .init(time: 4, chord: chord("D")),
        .init(time: 8, chord: chord("G")), .init(time: 12, chord: chord("C")),
        .init(time: 16, chord: chord("G")), .init(time: 24, chord: chord("D")),
        .init(time: 32, chord: chord("G")), .init(time: 44, chord: chord("C")),
        .init(time: 48, chord: chord("G")),
    ])

    @Test(arguments: [("C", "Verse"), ("D", nil), ("G", nil), ("E", nil)] as [(String, String?)])
    func aChordIsPlacedInASectionOnlyWhenItSoundsInNoOther(symbol: String, section: String?) {
        // Act & Assert
        #expect(Self.song.onlySection(of: Self.chord(symbol), in: Self.sections) == section)
    }

    @Test func aChordFoundAMomentBeforeItsSectionCountsInIt() {
        // Arrange: C found just before the verse starts, lasting into it
        let timeline = ChordTimeline(changes: [
            .init(time: 0, chord: Self.chord("G")), .init(time: 7.8, chord: Self.chord("C")),
            .init(time: 16, chord: Self.chord("G")),
        ])

        // Act
        let section = timeline.onlySection(of: Self.chord("C"), in: Self.sections)

        // Assert
        #expect(section == "Verse")
    }

    @Test func aChordOutsideEverySectionIsPlacedNowhere() {
        // Arrange
        let timeline = ChordTimeline(changes: [
            .init(time: 10, chord: Self.chord("C")), .init(time: 14, chord: Self.chord("G")),
            .init(time: 60, chord: Self.chord("C7")),
        ])

        // Act
        let inside = timeline.onlySection(of: Self.chord("C"), in: Self.sections)
        let outside = timeline.onlySection(of: Self.chord("C7"), in: Self.sections)

        // Assert
        #expect(inside == "Verse")
        #expect(outside == nil)
    }

    @Test func aSectionOnlyGuessedIsNotNamed() {
        // Arrange: the first verse a guess the person hasn't kept
        let sections = SongSections([
            SongSection(name: "Verse", start: 8, end: 24, isConfirmed: false),
            SongSection(name: "Verse", start: 40, end: 56),
        ])

        // Act
        let section = Self.song.onlySection(of: Self.chord("C"), in: sections)

        // Assert
        #expect(section == nil)
    }

    @Test func aChordInAPartMarkedInsideASectionIsPlacedInTheSection() {
        // Arrange: a solo marked inside the verse: the song's form there
        // is the verse
        let sections = SongSections([
            SongSection(name: "Verse", start: 0, end: 40),
            SongSection(name: "Solo", start: 20, end: 30),
        ])
        let timeline = ChordTimeline(changes: [
            .init(time: 0, chord: Self.chord("G")), .init(time: 22, chord: Self.chord("E7")),
            .init(time: 28, chord: Self.chord("G")),
        ])

        // Act
        let section = timeline.onlySection(of: Self.chord("E7"), in: sections)

        // Assert
        #expect(section == "Verse")
    }

    @Test func aChordInTwoChorusesOneHoldingASpotIsOnlyInTheChorus() {
        // Arrange: a hard bar saved inside the first chorus, and E7 heard
        // in it and in the second chorus
        let sections = SongSections(
            Self.sections.all + [
                SongSection(name: "Chorus", start: 56, end: 72),
                SongSection(name: "Hard bar", start: 28, end: 32),
            ])
        let timeline = ChordTimeline(changes: [
            .init(time: 24, chord: Self.chord("D")), .init(time: 29, chord: Self.chord("E7")),
            .init(time: 31, chord: Self.chord("D")), .init(time: 60, chord: Self.chord("E7")),
            .init(time: 64, chord: Self.chord("D")),
        ])

        // Act
        let section = timeline.onlySection(of: Self.chord("E7"), in: sections)

        // Assert
        #expect(section == "Chorus")
    }

    @Test(arguments: [("Intro", ["G", "D"]), ("Verse", ["G", "C"]), ("Chorus", ["D", "G"])])
    func eachSectionsChordsAreThoseThatSoundThereEachOnce(name: String, symbols: [String]) {
        // Act
        let chords = Self.song.chords(inSection: name, of: Self.sections)

        // Assert
        #expect(chords.map(\.symbol) == symbols)
    }
}
