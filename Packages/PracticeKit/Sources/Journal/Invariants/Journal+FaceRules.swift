import Foundation
import PracticeVocabulary
import SwiftData

/// The rules of the columns that mean one thing together: each a list of
/// the ways a row breaks its face, each counted with one `fetchCount`.
extension Journal {
    static var sessionFaceRules: [InvariantRule] {
        [
            .face(
                "ending", of: PracticeSession.self,
                [
                    #Predicate { $0.endedAt == nil && $0.endingValue != nil },
                    #Predicate { $0.endedAt != nil && $0.endingValue == nil },
                ]),
            .face(
                "section", of: SessionStep.self,
                [
                    #Predicate { $0.itemSectionID == nil && $0.itemSectionName != nil },
                    #Predicate { $0.itemSectionID != nil && $0.itemSectionName == nil },
                ]),
            .face("item", of: SessionStep.self, stepItemBroken),
            .face(
                "actualSeconds", of: SessionStep.self,
                [#Predicate { $0.actualSeconds != nil && $0.session.endedAt == nil }]),
            .face("coverage", of: RepRecord.self, repCoverageBroken),
            .face(
                "loop", of: RepRecord.self,
                [
                    #Predicate {
                        $0.loopStartSeconds == nil
                            && ($0.loopEndSeconds != nil || $0.loopLeewaySeconds != nil)
                    },
                    #Predicate {
                        $0.loopStartSeconds != nil
                            && ($0.loopEndSeconds == nil || $0.loopLeewaySeconds == nil)
                    },
                ]),
            .face(
                "part", of: RunThroughRecord.self,
                [
                    #Predicate { $0.partID == nil && $0.partName != nil },
                    #Predicate { $0.partID != nil && $0.partName == nil },
                    #Predicate { $0.slippedPartID == nil && $0.slippedPartName != nil },
                    #Predicate { $0.slippedPartID != nil && $0.slippedPartName == nil },
                ]),
            .face("rep", of: RunThroughRecord.self, runThroughStepBroken),
            .face("slowDownBPM", of: HelpTaken.self, slowDownBroken),
            .face(
                "ending", of: QuizDay.self, [#Predicate { $0.endedEarly && $0.endedAt == nil }]),
        ]
    }

    /// A step's item columns hold what its step works on: a review's
    /// song, a part of the song for a step that plays it or hears it, a
    /// scale, a change or a warm-up's exercise by its identity.
    private static var stepItemBroken: [Predicate<SessionStep>] {
        let review = MethodStep.review.rawValue
        let onAPart = MethodStep.allCases.filter {
            [.song, .hearIt, .eyesClosed].contains($0.kind)
        }
        .map(\.rawValue)
        let onACatalogItem = MethodStep.allCases.filter {
            [.warmUp, .scale, .chordChanges].contains($0.kind)
        }
        .map(\.rawValue)
        let reviewedSong = #Predicate<SessionStep> {
            $0.reviewedSong != nil && $0.stepValue != review
        }
        let part = #Predicate<SessionStep> {
            $0.itemSectionID != nil && !onAPart.contains($0.stepValue)
        }
        let catalogItem = #Predicate<SessionStep> {
            $0.itemID != nil && !onACatalogItem.contains($0.stepValue)
        }
        return [reviewedSong, part, catalogItem]
    }

    private static var repCoverageBroken: [Predicate<RepRecord>] {
        let section = RepCoverage.Kind.section.rawValue
        return [
            #Predicate {
                $0.coverageValue == section
                    && ($0.coveredSectionID == nil || $0.coveredSectionName == nil)
            },
            #Predicate {
                ($0.coverageValue == nil || $0.coverageValue != section)
                    && ($0.coveredSectionID != nil || $0.coveredSectionName != nil)
            },
        ]
    }

    /// A run through is a review's, played for a review or a play-through.
    private static var runThroughStepBroken: [Predicate<RunThroughRecord>] {
        let review = MethodStep.review.rawValue
        return [#Predicate { $0.rep.step.stepValue != review }]
    }

    private static var slowDownBroken: [Predicate<HelpTaken>] {
        let slowDownBy = CoachSuggestion.slowDownBy.rawValue
        return [#Predicate { $0.slowDownBPM != nil && $0.suggestionValue != slowDownBy }]
    }

    static var itemFaceRules: [InvariantRule] {
        [
            .face("aim", of: Goal.self, goalAimBroken),
            .face("days", of: Goal.self, [#Predicate { $0.lastDayValue < $0.dayValue }]),
            .face("item", of: Goal.self, goalItemBroken),
            .face("proposal", of: ReportSuggestion.self, suggestionBroken),
        ]
    }

    /// A goal in words has its words, and no number and no item; any
    /// other has its number and no words; a tempo or streak has its item,
    /// and minutes none.
    private static var goalAimBroken: [Predicate<Goal>] {
        let text = Goal.Kind.text.rawValue
        let tempo = Goal.Kind.tempo.rawValue
        let streak = Goal.Kind.streak.rawValue
        let time = Goal.Kind.time.rawValue
        return [
            #Predicate {
                $0.kindValue == text
                    && ($0.words == nil || $0.target != nil || $0.itemKindValue != nil)
            },
            #Predicate { $0.kindValue != text && ($0.target == nil || $0.words != nil) },
            #Predicate {
                ($0.kindValue == tempo || $0.kindValue == streak) && $0.itemKindValue == nil
            },
            #Predicate { $0.kindValue == time && $0.itemKindValue != nil },
        ]
    }

    /// A goal's item columns hold one item, or none: each column set only
    /// for its kind, and each kind with its column set.
    private static var goalItemBroken: [Predicate<Goal>] {
        let song = PracticeItemKind.song.rawValue
        let section = PracticeItemKind.section.rawValue
        let scale = PracticeItemKind.scale.rawValue
        let change = PracticeItemKind.change.rawValue
        let songOfAnother = #Predicate<Goal> {
            $0.itemSong != nil && ($0.itemKindValue == nil || $0.itemKindValue != song)
        }
        let sectionOfAnother = #Predicate<Goal> {
            $0.itemSectionID != nil && ($0.itemKindValue == nil || $0.itemKindValue != section)
        }
        let idOfAnother = #Predicate<Goal> {
            $0.itemID != nil
                && ($0.itemKindValue == nil
                    || ($0.itemKindValue != scale && $0.itemKindValue != change))
        }
        let songMissing = #Predicate<Goal> { $0.itemKindValue == song && $0.itemSong == nil }
        let sectionMissing = #Predicate<Goal> {
            $0.itemKindValue == section && $0.itemSectionID == nil
        }
        let idMissing = #Predicate<Goal> {
            ($0.itemKindValue == scale || $0.itemKindValue == change) && $0.itemID == nil
        }
        return [
            songOfAnother, sectionOfAnother, idOfAnother, songMissing, sectionMissing, idMissing,
        ]
    }

    /// A suggestion's item columns hold one item, or none, as a goal's do;
    /// a suggested goal holds a goal's columns, and a suggested status a
    /// status and its song alone.
    private static var suggestionBroken: [Predicate<ReportSuggestion>] {
        suggestedItemBroken + suggestedKindBroken + suggestedAimBroken
    }

    /// A suggested goal's aim kept as a goal's: words for a goal in words
    /// alone, a number for any other, an item for a tempo or streak alone.
    private static var suggestedAimBroken: [Predicate<ReportSuggestion>] {
        let text = Goal.Kind.text.rawValue
        let tempo = Goal.Kind.tempo.rawValue
        let streak = Goal.Kind.streak.rawValue
        let time = Goal.Kind.time.rawValue
        let wordsUnkept = #Predicate<ReportSuggestion> {
            $0.goalKindValue == text && $0.words == nil
        }
        let wordsMeasured = #Predicate<ReportSuggestion> {
            $0.goalKindValue == text && ($0.target != nil || $0.itemKindValue != nil)
        }
        let numberUnkept = #Predicate<ReportSuggestion> {
            $0.goalKindValue != text && $0.goalKindValue != nil && $0.target == nil
        }
        let numberInWords = #Predicate<ReportSuggestion> {
            $0.goalKindValue != text && $0.words != nil
        }
        let itemUnkept = #Predicate<ReportSuggestion> {
            ($0.goalKindValue == tempo || $0.goalKindValue == streak) && $0.itemKindValue == nil
        }
        let minutesOnAnItem = #Predicate<ReportSuggestion> {
            $0.goalKindValue == time && $0.itemKindValue != nil
        }
        return [
            wordsUnkept, wordsMeasured, numberUnkept, numberInWords, itemUnkept, minutesOnAnItem,
        ]
    }

    private static var suggestedItemBroken: [Predicate<ReportSuggestion>] {
        let song = PracticeItemKind.song.rawValue
        let section = PracticeItemKind.section.rawValue
        let scale = PracticeItemKind.scale.rawValue
        let change = PracticeItemKind.change.rawValue
        let songOfAnother = #Predicate<ReportSuggestion> {
            $0.itemSong != nil && ($0.itemKindValue == nil || $0.itemKindValue != song)
        }
        let sectionOfAnother = #Predicate<ReportSuggestion> {
            $0.itemSectionID != nil && ($0.itemKindValue == nil || $0.itemKindValue != section)
        }
        let idOfAnother = #Predicate<ReportSuggestion> {
            $0.itemID != nil
                && ($0.itemKindValue == nil
                    || ($0.itemKindValue != scale && $0.itemKindValue != change))
        }
        let songMissing = #Predicate<ReportSuggestion> {
            $0.itemKindValue == song && $0.itemSong == nil
        }
        let sectionMissing = #Predicate<ReportSuggestion> {
            $0.itemKindValue == section && $0.itemSectionID == nil
        }
        let idMissing = #Predicate<ReportSuggestion> {
            ($0.itemKindValue == scale || $0.itemKindValue == change) && $0.itemID == nil
        }
        return [
            songOfAnother, sectionOfAnother, idOfAnother, songMissing, sectionMissing, idMissing,
        ]
    }

    private static var suggestedKindBroken: [Predicate<ReportSuggestion>] {
        let goal = ReportSuggestion.Kind.goal.rawValue
        let status = ReportSuggestion.Kind.status.rawValue
        let goalUnsaid = #Predicate<ReportSuggestion> {
            $0.kindValue == goal && ($0.goalKindValue == nil || $0.dayValue == nil)
        }
        let goalWithStatus = #Predicate<ReportSuggestion> {
            $0.kindValue == goal && $0.statusValue != nil
        }
        let statusUnsaid = #Predicate<ReportSuggestion> {
            $0.kindValue == status && ($0.statusValue == nil || $0.itemSong == nil)
        }
        let statusWithGoal = #Predicate<ReportSuggestion> {
            $0.kindValue == status
                && ($0.goalKindValue != nil || $0.dayValue != nil || $0.words != nil)
        }
        let statusWithTarget = #Predicate<ReportSuggestion> {
            $0.kindValue == status && $0.target != nil
        }
        return [goalUnsaid, goalWithStatus, statusUnsaid, statusWithGoal, statusWithTarget]
    }

    static var replyFaceRules: [InvariantRule] {
        [.face("subject", of: ReportComment.self, commentSubjectBroken)]
    }

    /// A comment is about one session, one day or one period, or none of
    /// them: the report's days.
    private static var commentSubjectBroken: [Predicate<ReportComment>] {
        [
            #Predicate { $0.periodStart == nil && $0.periodEnd != nil },
            #Predicate { $0.periodStart != nil && $0.periodEnd == nil },
            #Predicate {
                $0.aboutSessionID != nil && ($0.dayValue != nil || $0.periodStart != nil)
            },
            #Predicate { $0.dayValue != nil && $0.periodStart != nil },
        ]
    }
}
