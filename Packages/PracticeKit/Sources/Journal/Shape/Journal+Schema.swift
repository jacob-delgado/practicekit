import Foundation
import PracticeVocabulary
import SwiftData

extension Journal {
    /// Every model the journal stores, in one store: no versions and no
    /// migrations. docs/data-model.md says why each exists, and
    /// `Tests/JournalTests/Shape/journal.shape.txt` lists their shape.
    public static let schema = Schema([
        CanPlayEntry.self, CardAnswer.self, CardReview.self, ChangeDrill.self, CoveredRep.self,
        GatePartPass.self, Goal.self, GoalDueDay.self, GoalItem.self, GoalTarget.self,
        GuitarOffRep.self, HelpShown.self, HelpTaken.self, KeptRunThrough.self,
        KeyShiftedRep.self, LessonDay.self, LoopedRep.self, OnlineLookups.self, Person.self,
        PlayTime.self, PracticeSession.self, QuizAnswer.self, QuizDay.self, ReplyItemSent.self,
        ReportComment.self, ReportCommentPeriod.self, ReportSuggestion.self, RepRecord.self,
        ScaleColdRun.self, ScaleProgress.self, SessionEnding.self, SessionStep.self,
        Setlist.self, SongProgress.self, SongRating.self, StepDetail.self, StepTime.self,
        SuggestedGoalTarget.self, TheoryLessonDone.self,
    ])

    /// The journal's version, which goes up by one exactly when a build
    /// must not read the journals before it: its layout's fingerprint
    /// changed, or a stored enum lost a raw value.
    public static let schemaVersion = 1

    /// The journal's shape, as `just journal-shape` lists it.
    public static var shape: JournalShape {
        JournalShape(
            schema: schema, version: schemaVersion, owners: owners, enums: storedEnums)
    }

    /// Whose each model's rows are: only a person is this Mac's record.
    private static var owners: [String: JournalShape.Owner] {
        Dictionary(
            uniqueKeysWithValues: schema.entities.map {
                ($0.name, $0.name == "Person" ? .macsRecord : .personsOwn)
            })
    }

    /// Every column that stores an enum's raw value.
    private static let storedEnums: [JournalShape.StoredEnum] = [
        .init("Goal.kindValue", Goal.Kind.self),
        .init("Goal.sourceValue", Goal.Source.self),
        .init("KeptRunThrough.ending", ReviewRun.Ending.self),
        .init("KeptRunThrough.kind", ReviewRun.Kind.self),
        .init("LessonDay.feelingValue", PracticeSession.Feeling.self),
        .init("Person.roleValue", Person.Role.self),
        .init("PracticeSession.feelingValue", PracticeSession.Feeling.self),
        .init("ReportSuggestion.answerValue", ReportSuggestion.Answer.self),
        .init("ReportSuggestion.kindValue", ReportSuggestion.Kind.self),
        .init("ReportSuggestion.status", SongProgress.Status.self),
        .init("SessionEnding.reasonValue", PracticeSession.Ending.self),
        .init("SessionStep.kind", StepKind.self),
        .init("SongProgress.statusValue", SongProgress.Status.self),
        .init("SongRating.feelingValue", PracticeSession.Feeling.self),
        .init("StepTime.kind", StepKind.self),
        .init("SuggestedGoalTarget.kindValue", Goal.Kind.self),
    ]
}
