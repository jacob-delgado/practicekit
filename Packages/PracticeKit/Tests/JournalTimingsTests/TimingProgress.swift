import Coaching
import Foundation
import Journal
import Practice
import PracticeVocabulary

/// Progress over a range (App/Sources/Progress/ProgressModel.swift,
/// `readFigures(for:over:now:)`): the sessions' long read a slice at a
/// time, each slice a turn of the main actor, the tempo chart's the
/// same, then the rest in one turn.
extension TimingScreens {
    func progress(lastDays: Int?) async throws -> Turns {
        let start =
            lastDays.flatMap {
                calendar.date(byAdding: .day, value: 1 - $0, to: calendar.startOfDay(for: now))
            } ?? .distantPast
        let span = DateInterval(start: start, end: now)
        let clock = ContinuousClock()
        var turns = Turns()
        var turnBegan = clock.now
        var rangeFigures = RangeFigures(span: span, calendar: calendar)
        try await journal.readSliceBySlice(
            of: person, in: span, calendar: calendar,
            each: { [journal] sessions in
                rangeFigures.add(sessions, from: journal)
                turns.each.append(JournalTimings.milliseconds(clock.now - turnBegan))
                turnBegan = clock.now
            },
            sessionsRead: { _ in })
        _ = try await journal.everyPracticeDay(of: person) {
            turns.each.append(JournalTimings.milliseconds(clock.now - turnBegan))
            await Task.yield()
            turnBegan = clock.now
        }
        _ = try await journal.tempoChartRead(
            of: person, from: start, canPlay: [:], asOf: now,
            coldRunDaysToPass: PracticeRules().coldRunDaysToPass, calendar: calendar,
            between: {
                turns.each.append(JournalTimings.milliseconds(clock.now - turnBegan))
                await Task.yield()
                turnBegan = clock.now
            })
        try figures(in: span)
        turns.each.append(JournalTimings.milliseconds(clock.now - turnBegan))
        return turns
    }

    /// Everything after the long read, in the order the app reads it.
    private func figures(in span: DateInterval) throws {
        _ = try journal.countedPlaySeconds(for: person, in: span, calendar: calendar)
        _ = try journal.lessonDays(for: person, in: span, calendar: calendar)
        _ = try journal.songPlaces(for: person)
        try scaleFacts()
        let boxes = try journal.cardBoxes(for: person)
        _ = try journal.cardAnswerCount(for: person, ofCards: Set(boxes.keys))
        _ = try journal.cardAnswers(for: person, in: span)
        let everything = DateInterval(start: .distantPast, end: .distantFuture)
        _ = try journal.quizAnswers(for: person, in: everything, calendar: calendar)
        _ = try journal.changeHistory(for: person, in: span)
        _ = try journal.hasDrilledAChange(for: person, before: now)
        try measuresOfGettingBetter()
        _ = try journal.helpTaken(for: person, in: span)
    }

    /// The last 7 days against the 30 before them
    /// (`ProgressModel+GettingBetter.swift`).
    private func measuresOfGettingBetter() throws {
        let weekAgo = calendar.date(byAdding: .day, value: -7, to: now) ?? now
        let monthBefore = calendar.date(byAdding: .day, value: -37, to: now) ?? now
        for span in [
            DateInterval(start: weekAgo, end: now), DateInterval(start: monthBefore, end: weekAgo),
        ] {
            for session in try journal.sessions(for: person, in: span) {
                for stretch in journal.stretches(in: [session]) {
                    _ = Journal.heldTempoEachDay(of: stretch.reps, inARow: Self.inARow)
                }
            }
            _ = try journal.changeHistory(for: person, in: span)
            _ = try journal.cardAnswers(for: person, in: span)
        }
    }
}
