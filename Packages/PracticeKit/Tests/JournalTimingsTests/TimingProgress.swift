import Coaching
import Foundation
import Journal
import Practice
import PracticeVocabulary

/// Progress over a range (App/Sources/Progress/ProgressModel.swift,
/// `readFigures(for:over:now:)`), in its turns of the main actor: the
/// sessions' long read a slice a turn, the practice days' and the tempo
/// chart's the same; the song places, scales and card boxes; the card
/// answers, the quiz's days and the changes a span of days a turn; then
/// the week's best times, a turn of their own, the measures of getting
/// better, each span's sessions and card answers a slice a turn, and what
/// we noticed. The app's own sums of what these read (the quiz's rating
/// points, the steps' paces) are the app's, out of the harness's reach.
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
        // A slice read yields after each slice it hands, so a turn ends
        // with each.
        func endTurn() {
            turns.each.append(JournalTimings.milliseconds(clock.now - turnBegan))
            turnBegan = clock.now
        }
        func between() async {
            endTurn()
            await Task.yield()
            turnBegan = clock.now
        }
        var rangeFigures = RangeFigures(span: span, calendar: calendar)
        try await journal.readSliceBySlice(
            of: person, in: span, calendar: calendar,
            each: { [journal] sessions in
                rangeFigures.add(sessions, from: journal)
                endTurn()
            }, sessionsRead: { _ in })
        _ = try journal.countedPlaySeconds(for: person, in: span, calendar: calendar)
        _ = try await journal.everyPracticeDay(of: person, between: between)
        let lessonDays = try journal.lessonDays(for: person, in: span, calendar: calendar)
        _ = try journal.songPlaces(for: person)
        _ = try await journal.tempoChartRead(
            of: person, from: start, canPlay: [:], asOf: now,
            coldRunDaysToPass: PracticeRules().coldRunDaysToPass, calendar: calendar,
            between: between)
        await between()
        try await figures(
            in: span, between: between, endingSlicesWith: endTurn,
            after: (rangeFigures, lessonDays.map { DayNumber($0, in: calendar) }))
        endTurn()
        return turns
    }

    /// Everything after the long reads, in the order the app reads it,
    /// `after` the range's sessions as read and its lesson days.
    private func figures(
        in span: DateInterval, between: () async -> Void, endingSlicesWith endTurn: () -> Void,
        after read: (sessions: RangeFigures, lessonDays: [DayNumber])
    ) async throws {
        try scaleFacts()
        let boxes = try journal.cardBoxes(for: person)
        _ = try journal.cardAnswerCount(for: person, ofCards: Set(boxes.keys))
        await between()
        _ = try await rightFirstTime(in: span, between: between)
        await between()
        _ = try await journal.quizRatings(
            of: person, from: DayNumber(span.start, in: calendar), between: between)
        await between()
        _ = try await journal.changeHistoryAtLength(for: person, in: span, between: between)
        _ = try journal.hasDrilledAChange(for: person, before: now)
        await between()
        _ = BestTimes.cleanest(in: BestTimes.grid(read.sessions.itemReps, calendar: calendar))
        await between()
        try await measuresOfGettingBetter(between: between, endingSlicesWith: endTurn)
        try noticed(read.sessions.reps, lessonDays: read.lessonDays, in: span)
    }

    /// The last 7 days against the 30 before them
    /// (`ProgressModel+GettingBetter.swift`): each span's sessions, then
    /// both spans' changes in one turn, then each span's cards.
    private func measuresOfGettingBetter(
        between: () async -> Void, endingSlicesWith endTurn: () -> Void
    ) async throws {
        guard let spans = GettingBetterSpans(endingOn: now, calendar: calendar) else { return }
        for span in [spans.recent, spans.before] {
            var facts = GettingBetterSessions()
            try await journal.readSliceBySlice(
                of: person, in: span, calendar: calendar,
                each: { [journal] sessions in
                    facts.add(sessions, from: journal)
                    endTurn()
                }, sessionsRead: { _ in })
        }
        for span in [spans.recent, spans.before] {
            _ = try journal.changeHistory(for: person, in: span)
        }
        for span in [spans.recent, spans.before] {
            _ = try await rightFirstTime(in: span, between: between)
        }
    }

    /// Each day's share of the person's flash cards right the first time
    /// in `span`, its answers read a slice at a time.
    private func rightFirstTime(
        in span: DateInterval, between: () async -> Void
    ) async throws -> [Double] {
        let answers = try await journal.cardAnswers(for: person, in: span, between: between).map {
            GettingBetter.Answer(cardID: $0.cardID, at: $0.answeredAt, wasRight: $0.wasRight)
        }
        return GettingBetter.rightFirstTime(answers, calendar: calendar)
    }

    /// What we noticed of the range's `reps` and `lessonDays`, and the
    /// slow-downs taken in `span` (`ProgressModel+Noticed.swift`).
    private func noticed(
        _ reps: [Noticed.Rep], lessonDays: [DayNumber], in span: DateInterval
    ) throws {
        let slowDowns = try journal.helpTaken(for: person, in: span)
            .filter(\.suggestion.isSlowingDown).map(\.at)
        _ = [
            Noticed.lateNights(reps, calendar: calendar),
            Noticed.breaks(reps),
            Noticed.lessons(reps, lessonDays: lessonDays),
            Noticed.slowingDown(reps, slowDowns: slowDowns),
        ]
    }
}
