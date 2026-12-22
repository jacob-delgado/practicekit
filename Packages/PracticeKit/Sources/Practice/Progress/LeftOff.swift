import Foundation
import PracticeVocabulary

extension PracticeProgress {
    /// Where a song was left off (docs/design.md, *Song steps*): the
    /// tempo it last held for clean runs in a row in the
    /// ``PracticeVocabulary/PracticeMethod/recentDays`` before `today`,
    /// if it held one; else `lastPlayedBPM`, the tempo it was last played
    /// at, however long ago. A tempo held longer ago isn't where the song
    /// is now. `held` is each day it held a tempo, at any time in that
    /// day, in any order; `calendar` counts the days.
    public static func leftOffBPM(
        held: [(day: Date, bpm: Int)], lastPlayedBPM: Int?, today: Date,
        calendar: Calendar = .current
    ) -> Int? {
        let todayStart = calendar.startOfDay(for: today)
        guard
            let since = calendar.date(
                byAdding: .day, value: -PracticeMethod.recentDays, to: todayStart)
        else { return lastPlayedBPM }
        let latest = held.filter { $0.day >= since }.max { $0.day < $1.day }
        return latest?.bpm ?? lastPlayedBPM
    }
}
