import Foundation
import PracticeVocabulary
import SwiftData

/// The rules of a goal's aim, kept in a goal's columns or a suggested
/// goal's alike (``Goal/Aim``): words for a goal in words alone, and for
/// any other one number, in the column named for what it counts.
extension Journal {
    /// A goal in words has its words, and no number and no item; any
    /// other has its one number and no words; a tempo is a speed on a song
    /// or section and a BPM on a scale or chord change; a tempo or streak
    /// has its item, and minutes none.
    static var goalAimBroken: [Predicate<Goal>] {
        goalWordsBroken + goalTempoBroken + goalCountBroken
    }

    private static var goalWordsBroken: [Predicate<Goal>] {
        let text = Goal.Kind.text.rawValue
        return [
            #Predicate { $0.kindValue == text && $0.words == nil },
            #Predicate { $0.kindValue == text && ($0.targetSpeed != nil || $0.targetBPM != nil) },
            #Predicate {
                $0.kindValue == text && ($0.targetCount != nil || $0.targetMinutes != nil)
            },
            #Predicate { $0.kindValue == text && $0.itemKindValue != nil },
            #Predicate { $0.kindValue != text && $0.words != nil },
        ]
    }

    private static var goalTempoBroken: [Predicate<Goal>] {
        let tempo = Goal.Kind.tempo.rawValue
        let (song, section) = (PracticeItemKind.song.rawValue, PracticeItemKind.section.rawValue)
        let (scale, change) = (PracticeItemKind.scale.rawValue, PracticeItemKind.change.rawValue)
        let speedOffASong = #Predicate<Goal> {
            $0.targetSpeed != nil
                && ($0.itemKindValue == nil
                    || ($0.itemKindValue != song && $0.itemKindValue != section))
        }
        let bpmOffADrill = #Predicate<Goal> {
            $0.targetBPM != nil
                && ($0.itemKindValue == nil
                    || ($0.itemKindValue != scale && $0.itemKindValue != change))
        }
        return [
            #Predicate { $0.kindValue == tempo && $0.targetSpeed == nil && $0.targetBPM == nil },
            #Predicate { $0.targetSpeed != nil && $0.targetBPM != nil },
            #Predicate { $0.targetSpeed != nil && $0.kindValue != tempo },
            #Predicate { $0.targetBPM != nil && $0.kindValue != tempo },
            speedOffASong, bpmOffADrill,
        ]
    }

    private static var goalCountBroken: [Predicate<Goal>] {
        let tempo = Goal.Kind.tempo.rawValue
        let streak = Goal.Kind.streak.rawValue
        let time = Goal.Kind.time.rawValue
        return [
            #Predicate { $0.kindValue == streak && $0.targetCount == nil },
            #Predicate { $0.targetCount != nil && $0.kindValue != streak },
            #Predicate { $0.kindValue == time && $0.targetMinutes == nil },
            #Predicate { $0.targetMinutes != nil && $0.kindValue != time },
            #Predicate {
                ($0.kindValue == tempo || $0.kindValue == streak) && $0.itemKindValue == nil
            },
            #Predicate { $0.kindValue == time && $0.itemKindValue != nil },
        ]
    }

    /// A suggested goal's aim kept as a goal's, its tempo a speed alone.
    static var suggestedAimBroken: [Predicate<ReportSuggestion>] {
        suggestedWordsBroken + suggestedCountBroken
    }

    private static var suggestedWordsBroken: [Predicate<ReportSuggestion>] {
        let text = Goal.Kind.text.rawValue
        return [
            #Predicate { $0.goalKindValue == text && $0.words == nil },
            #Predicate {
                $0.goalKindValue == text && ($0.goalTargetSpeed != nil || $0.goalTargetCount != nil)
            },
            #Predicate {
                $0.goalKindValue == text && ($0.goalTargetMinutes != nil || $0.itemKindValue != nil)
            },
            #Predicate { $0.goalKindValue != nil && $0.goalKindValue != text && $0.words != nil },
        ]
    }

    private static var suggestedCountBroken: [Predicate<ReportSuggestion>] {
        let tempo = Goal.Kind.tempo.rawValue
        let streak = Goal.Kind.streak.rawValue
        let time = Goal.Kind.time.rawValue
        let (song, section) = (PracticeItemKind.song.rawValue, PracticeItemKind.section.rawValue)
        let speedOffASong = #Predicate<ReportSuggestion> {
            $0.goalTargetSpeed != nil
                && ($0.itemKindValue == nil
                    || ($0.itemKindValue != song && $0.itemKindValue != section))
        }
        return [
            #Predicate { $0.goalKindValue == tempo && $0.goalTargetSpeed == nil },
            #Predicate { $0.goalTargetSpeed != nil && $0.goalKindValue != tempo },
            speedOffASong,
            #Predicate { $0.goalKindValue == streak && $0.goalTargetCount == nil },
            #Predicate { $0.goalTargetCount != nil && $0.goalKindValue != streak },
            #Predicate { $0.goalKindValue == time && $0.goalTargetMinutes == nil },
            #Predicate { $0.goalTargetMinutes != nil && $0.goalKindValue != time },
            #Predicate {
                ($0.goalKindValue == tempo || $0.goalKindValue == streak)
                    && $0.itemKindValue == nil
            },
            #Predicate { $0.goalKindValue == time && $0.itemKindValue != nil },
        ]
    }
}
