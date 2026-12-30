import Quiz
import Testing

struct FretboardQuestionTests {
    /// A note on the neck is counted out fret by fret, each fret named,
    /// as the Fretboard cards count it: "(3)" alone read as a degree.
    @Test(arguments: [
        (
            "fretboard.note.6-3",
            "The open low E string is E; count up a half step a fret: F (fret 1), F♯/G♭ (fret 2), G (fret 3). So it's G."
        ),
        (
            "fretboard.note.6-10",
            "Fret 12 on the low E string is E again, an octave up; count down a half step a fret: D♯/E♭ (fret 11), D (fret 10). So it's D."
        ),
    ])
    func whyCountsANoteOutByItsFrets(id: String, why: String) throws {
        // Act
        let question = try #require(QuizBank.all.first { $0.id == id })

        // Assert
        #expect(question.explanation == why)
    }
}
