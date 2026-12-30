import Charts
import Practice
import PracticeVocabulary
import Quiz
import SwiftUI

/// Each topic's rating over time, one small line chart a topic, with faint
/// lines where the ranks begin, named, and the rating's raw numbers left
/// off, as 800 to 1,300 means nothing to a novice; today's change is said
/// against the ranks too, not in points. Every topic's chart
/// draws on one scale (`QuizRating.chartDomain`), so equal slopes are
/// equal changes. A topic with a day's rating or none shows its rank
/// alone, and the view around it says why once
/// (`QuizScoring.Shortfall.sentence`). Shown after each quiz and in
/// Progress.
struct QuizRatingCharts: View {
    let points: [RatingPoint]
    let standings: [QuizTopic: QuizStanding]
    /// The days shown, along each chart's bottom.
    let axis: DayAxis
    /// Today's change in each topic, shown after a quiz.
    var changes: [QuizTopic: RatingChange] = [:]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 16)], spacing: 16) {
            ForEach(QuizTopic.allCases, id: \.self) { topic in
                TopicRatingChart(
                    topic: topic, points: points.filter { $0.topic == topic },
                    standing: standings[topic] ?? .start, change: changes[topic],
                    domain: domain, axis: axis)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Rating in each topic")
    }

    /// Every topic's ratings, charted and now, on one scale.
    private var domain: ClosedRange<Double> {
        QuizRating.chartDomain(
            points.map(\.rating)
                + QuizTopic.allCases.map { (standings[$0] ?? .start).rating })
    }
}

private struct TopicRatingChart: View {
    let topic: QuizTopic
    let points: [RatingPoint]
    let standing: QuizStanding
    let change: RatingChange?
    /// The scale every topic's chart shares.
    let domain: ClosedRange<Double>
    /// The days along the bottom, which every topic's chart shares.
    let axis: DayAxis

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // The rank and today's change on a line of their own under the
            // title: beside it, in a column this narrow, they wrapped the
            // title and pushed its chart down, and a rank read as the next
            // column's.
            VStack(alignment: .leading, spacing: 2) {
                Text(topic.title).font(.headline).accessibilityAddTraits(.isHeader)
                HStack(spacing: 10) {
                    Text(standing.rank.title)
                    if let said = change?.said, let direction = change?.direction {
                        changeToday(said, direction)
                    }
                }
                // The rank above the band the line is in, said why.
                if let kept = standing.keptRankSaid {
                    Text(kept).font(.caption).fixedSize(horizontal: false, vertical: true)
                }
            }
            if points.count >= 2 {
                chart
            }
        }
    }

    /// "↑ Up today, nearer Advanced": the words in the text color, which
    /// green and gray at this size fall short of; the arrow carries the
    /// color. "Up" says what the arrow means to a reader new to ratings,
    /// "today" that the change isn't the whole line's, and the rank where
    /// it leaves them, which points did not.
    private func changeToday(
        _ said: String, _ direction: RatingChange.Direction
    ) -> some View {
        Label {
            Text(said).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: direction == .up ? "arrow.up" : "arrow.down")
                .foregroundStyle(direction == .up ? Color.success : Color.secondary)
        }
        .labelStyle(.titleAndIcon)
        .accessibilityLabel(said)
    }

    private var chart: some View {
        Chart {
            ForEach(points) { point in
                LineMark(
                    x: .value("Day", point.day, unit: .day), y: .value("Rating", point.rating)
                )
                .lineStyle(StrokeStyle(lineWidth: 2))
                .interpolationMethod(.monotone)
                .foregroundStyle(.chartSeries)
                PointMark(
                    x: .value("Day", point.day, unit: .day), y: .value("Rating", point.rating)
                )
                .symbolSize(30)
                .foregroundStyle(.chartSeries)
            }
        }
        .chartYScale(domain: domain)
        .chartYAxis {
            // Where each rank begins, named beside the plot rather than
            // in it, where a name ran into the title or under the line;
            // no raw rating numbers.
            AxisMarks(position: .leading, values: rankMarks.map(\.rating)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                AxisValueLabel { Text(rankName(at: value)) }
            }
        }
        // Whole days, as dates: two days alone were otherwise marked in
        // clock hours. Two marks, as three dates of a month ran into each
        // other in a column this narrow and were cut to "Nov…".
        .chartXScale(domain: axis.domain)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 2)) { _ in
                AxisGridLine()
                AxisTick()
                AxisValueLabel(format: .dateTime.month(.abbreviated).day())
            }
        }
        .frame(height: 130)
        // One element with the rating in words: Swift Charts' data
        // points have no role the accessibility audit knows, and on a
        // 1x screen it flagged them here.
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("Chart: \(topic.title) rating")
        .accessibilityLabel("\(topic.title) rating over time")
        .accessibilityValue(summary)
    }

    /// Every rank with a band on the chart, Beginner at its foot.
    private var rankMarks: [RankMark] {
        QuizRating.rankMarks(in: domain)
    }

    /// The rank that begins at the axis mark `value`.
    private func rankName(at value: AxisValue) -> String {
        let rating = value.as(Double.self)
        return rankMarks.first { $0.rating == rating }?.rank.title ?? ""
    }

    /// The rank, today's change and why a rank is kept, in words: no
    /// rating numbers, as on screen.
    private var summary: String {
        [standing.rank.title, change?.said, standing.keptRankSaid].compactMap(\.self)
            .joined(separator: ". ")
    }
}

extension QuizScoring.Shortfall {
    /// Said once under a heading in place of its charts' lines, of the
    /// days `range` shows ("in the last 30 days").
    func sentence(_ range: String) -> String {
        switch self {
        case .notEnoughYet: "Not enough yet: the charts start with your second day of quizzes."
        case .fewInRange(days: 0): "No quizzes \(range) to chart."
        case .fewInRange: "Only one day of quizzes \(range): a chart needs two."
        }
    }
}

#Preview("No answers yet") {
    QuizRatingCharts(
        points: [], standings: [:], axis: DayAxis(lastDays: 30, dataDays: [], today: .now)
    )
    .frame(width: 712)
    .padding()
}

#Preview("One day of ratings") {
    let today = Calendar.current.startOfDay(for: .now)
    let ratings = QuizTopic.allCases.map { RatingPoint(day: today, topic: $0, rating: 824) }
    return QuizRatingCharts(
        points: ratings, standings: [:], axis: DayAxis(lastDays: 30, dataDays: [], today: .now)
    )
    .frame(width: 712)
    .padding()
}

#Preview("Two weeks of ratings, today's change") {
    let model = QuizModel.preview(pastDays: 14).model
    model.start()
    model.previewFinish()
    return QuizRatingCharts(
        points: model.summary.ratingPoints, standings: model.standings,
        axis: DayAxis(lastDays: 30, dataDays: [], today: .now),
        changes: Dictionary(
            uniqueKeysWithValues: QuizTopic.allCases.map { ($0, model.change(in: $0)) })
    )
    .frame(width: 712)
    .padding()
}

#Preview("A rank kept above its rating, down today") {
    // Fretboard reached Advanced, then slipped into Developing's band
    let today = Calendar.current.startOfDay(for: .now)
    let ratings: [RatingPoint] = (0..<10).compactMap { offset in
        Calendar.current.date(byAdding: .day, value: offset - 9, to: today).map {
            RatingPoint(day: $0, topic: .fretboard, rating: 1_320 - Double(offset * 30))
        }
    }
    let kept = QuizStanding(rating: 1_050, answered: 60, best: .advanced)
    return QuizRatingCharts(
        points: ratings, standings: [.fretboard: kept],
        axis: DayAxis(lastDays: 30, dataDays: [], today: .now),
        changes: [
            .fretboard: RatingChange(
                from: QuizStanding(rating: 1_080, answered: 59, best: .advanced), to: kept)
        ]
    )
    .frame(width: 712)
    .padding()
}
