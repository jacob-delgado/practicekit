import Foundation
import PracticeVocabulary
import SwiftData
import Theory

extension Journal {
    /// Every model the journal stores, in one store: no versions and no
    /// migrations. docs/data-model.md says why each exists, and
    /// `Tests/JournalTests/Shape/journal.shape.txt` lists their shape.
    public static let schema = Schema(models)

    /// The models, by type.
    static let models: [any PersistentModel.Type] = [
        CardAnswer.self, CardReview.self, ChangeDrill.self, ChordShapeChoice.self,
        GatePartPass.self, Goal.self,
        HelpShown.self, HelpTaken.self, LessonDay.self, LyricLine.self, PedalAssignment.self,
        Person.self, PersonPreferences.self, PlayTime.self,
        PracticeSession.self, QuizAnswer.self, QuizDay.self, QuizDayStanding.self,
        QuizQuestionSummary.self, RemovedPerson.self,
        ReportComment.self, ReportSuggestion.self, RepRecord.self, RunThroughRecord.self,
        SavedRig.self, ScaleColdRun.self, ScaleProgress.self, SectionDaySummary.self,
        SectionRecord.self, SectionRig.self, SoundDeviceRecord.self, TakeRecord.self,
        SessionStep.self, Setlist.self, SetlistEntry.self, SongChord.self, SongDaySummary.self,
        SongProgress.self, SongRecord.self, SongSetup.self, StemStrip.self,
        TakenBackReplyItem.self, TheoryLessonDone.self, TimelineChord.self,
    ]

    /// The journal's version, which goes up by one exactly when a build
    /// must not read the journals before it: its layout's fingerprint
    /// changed, or a stored enum lost a raw value. `just journal-shape`
    /// records each in `Tests/JournalTests/Shape/journal.versions.txt`.
    public static let schemaVersion = 28

    /// The journal's shape, as `just journal-shape` lists it.
    public static var shape: JournalShape {
        JournalShape(
            schema: schema, version: schemaVersion, owners: owners, naturalKeys: naturalKeys,
            enums: storedEnumColumns.map(\.listed))
    }

    /// Whose each model's rows are: only a person, who was removed, and
    /// the sound devices someone chose are this Mac's record.
    private static var owners: [String: JournalShape.Owner] {
        Dictionary(
            uniqueKeysWithValues: schema.entities.map {
                ($0.name, owner(of: $0.name))
            })
    }

    /// Whose rows of the model `name` are.
    private static func owner(of name: String) -> JournalShape.Owner {
        switch name {
        case "Person", "RemovedPerson", "SoundDeviceRecord": .macsRecord
        case "SongRecord", "SectionRecord", "SongChord", "TimelineChord", "LyricLine": .songsFact
        default: .personsOwn
        }
    }

    /// Every column that stores an enum's raw value, a rank's number
    /// among them, each once: the listing names their values, and an open
    /// refuses a journal holding one no case has (docs/data-model.md, *How
    /// the shape changes*).
    nonisolated static let storedEnumColumns: [StoredEnumColumn] = [
        .init(\Goal.itemKindValue, PracticeItemKind.self),
        .init(\Goal.kindValue, Goal.Kind.self),
        .init(\Goal.sourceValue, Goal.Source.self),
        .init(\HelpShown.reasonValue, HelpReason.self),
        .init(\HelpTaken.suggestionValue, CoachSuggestion.self),
        .init(\LessonDay.feelingValue, PracticeSession.Feeling.self),
        .init(\PedalAssignment.actionValue, ControlAction.self),
        .init(\PedalAssignment.triggerKindValue, PedalAssignment.TriggerKind.self),
        .init(\Person.roleValue, Person.Role.self),
        .init(\PersonPreferences.appearanceValue, Person.Preferences.Appearance.self),
        .init(\PersonPreferences.guitarInputKindValue, PersonPreferences.GuitarInputKind.self),
        .init(\PersonPreferences.theoryViewValue, TheoryLesson.Chapter.self),
        .init(\PracticeSession.endingValue, PracticeSession.Ending.self),
        .init(\PracticeSession.feelingValue, PracticeSession.Feeling.self),
        .init(\QuizAnswer.outcomeValue, QuizOutcome.self),
        .init(\QuizAnswer.rank, QuizRank.self, unnamed: .read),
        .init(\QuizDayStanding.best, QuizRank.self, unnamed: .read),
        .init(\QuizDayStanding.topicValue, QuizTopic.self, unnamed: .read),
        .init(\QuizQuestionSummary.outcomeValue, QuizOutcome.self),
        .init(\ReportSuggestion.answerValue, SuggestionAnswer.self),
        .init(\ReportSuggestion.goalKindValue, Goal.Kind.self),
        .init(\ReportSuggestion.itemKindValue, PracticeItemKind.self),
        .init(\ReportSuggestion.kindValue, ReportSuggestion.Kind.self),
        .init(\ReportSuggestion.statusValue, SongProgress.Status.self),
        .init(\RepRecord.coverageValue, RepCoverage.Kind.self),
        .init(\RunThroughRecord.kindValue, ReviewRun.Kind.self),
        .init(\RunThroughRecord.missValue, ReviewRun.Ending.self),
        .init(\SavedRig.cabinetValue, Rig.Cabinet.self),
        .init(\SavedRig.slotValue, RigSlot.self),
        .init(\SectionRig.slotValue, RigSlot.self),
        .init(\SessionStep.stepValue, MethodStep.self),
        .init(\SongProgress.statusValue, SongProgress.Status.self),
        .init(\SongRecord.chosenKeyModeValue, Mode.self),
        .init(\SongRecord.guitarTuningValue, GuitarTuning.self),
        .init(\SongRecord.heardKeyModeValue, Mode.self),
        .init(\SongRecord.stateValue, SongRecord.State.Kind.self),
        .init(\SongSetup.rigSwitchingValue, SectionRigs.RigSwitching.self),
        .init(\StemStrip.placementValue, Placement.self),
        .init(\StemStrip.stemValue, Stem.self),
    ]
}
