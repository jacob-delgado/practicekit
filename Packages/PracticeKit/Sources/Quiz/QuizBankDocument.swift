import PracticeVocabulary
import Theory

extension QuizBank {
    /// The whole bank as Markdown, topic by topic and rank by rank, for
    /// review: `docs/quiz-bank.md`.
    public static var document: String {
        var lines = [
            "# Daily Quiz question bank",
            "",
            "Generated from `Packages/PracticeKit/Sources/Quiz/`; a test fails when this file and",
            "the generator differ. Rewrite it with `PRACTICEKIT_WRITE_QUIZ_BANK=1 just test`.",
            "Ear-training questions start on a different root each time they play.",
            "",
            "\(all.count) questions.",
        ]
        for topic in QuizTopic.allCases {
            lines += ["", "## \(topic.title)"]
            for rank in QuizRank.allCases {
                let questions = questions(of: topic, at: rank)
                guard !questions.isEmpty else { continue }
                lines += [
                    "", "### \(rank.title) (\(questions.count))", "",
                    "| Question | Shown or played | Answer | Wrong choices | Why |",
                    "|---|---|---|---|---|",
                ]
                lines += questions.map(row)
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private static func row(_ question: QuizQuestion) -> String {
        let cells = [
            question.prompt, shown(question.presentation), question.answer,
            question.choices.dropFirst().joined(separator: "; "), question.explanation,
        ]
        return "| "
            + cells.map { $0.replacingOccurrences(of: "|", with: "\\|") }.joined(separator: " | ")
            + " |"
    }

    /// What goes with the prompt, in words.
    static func shown(_ presentation: QuizQuestion.Presentation) -> String {
        switch presentation {
        case .text: ""
        case .chordDiagram(let chord): "Chord box \(chord.voicing.chart)"
        case .chordOnNeck(let chord):
            "Dots: "
                + chord.voicing.frets.enumerated().map { index, fret in
                    let string = stringNames[5 - index]
                    return fret.map { "\(string) fret \($0)" } ?? "\(string) muted"
                }
                .joined(separator: ", ")
        case .fretboard(let notes):
            "Dots: "
                + notes.map { "\(stringNames[$0.string - 1]) fret \($0.fret)" }.joined(
                    separator: ", ")
        case .sound(let sound): "Plays " + heard(sound)
        }
    }

    private static func heard(_ sound: QuizSound) -> String {
        func list(_ notes: [Int]) -> String { notes.map(String.init).joined(separator: ", ") }
        return switch sound {
        case .melody(let notes): "notes \(list(notes)) in turn"
        case .together(let notes): "notes \(list(notes)) together"
        case .strum(let notes): "a chord of \(list(notes))"
        case .chords(let chords): "chords of " + chords.map(list).joined(separator: ", then ")
        case .cadenceThenNote(let minor, let note):
            "a \(minor ? "minor" : "major") cadence, then \(note)"
        }
    }
}
