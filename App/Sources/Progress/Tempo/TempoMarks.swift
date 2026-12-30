import Charts
import Journal
import Practice
import SwiftUI

/// The tempo chart's marks (docs/design.md, *Progress*): the line charted,
/// the whole song's line in gray behind a section's, each day's cold run
/// told apart by shape, the full speed, the day the song was marked Able
/// to Play, and the day pointed at. A day's fastest clean run alone is
/// said on hover and in the values, not drawn: a faint dot of the line's
/// shape under its own dot, and a fifth name in the legend, said little.
struct TempoMarks: ChartContent {
    /// The line charted.
    let heldEachDay: [DayTempo]
    /// Behind a section's line, its whole song's.
    let wholeSongHeldEachDay: [DayTempo]
    let coldRuns: [ColdRunPoint]
    /// The full speed, and what the dashed line is called.
    let fullSpeed: (bpm: Int, name: String)?
    /// The day the song came into Can play, in the range.
    let ableToPlayDay: Date?
    /// The day pointed at, and what it says.
    let pointedAt: (day: Date, said: String)?

    var body: some ChartContent {
        lines
        coldRunDots
        references
    }

    /// The line charted, and behind a section's its whole song's.
    @ChartContentBuilder private var lines: some ChartContent {
        ForEach(wholeSongHeldEachDay, id: \.day) { point in
            LineMark(x: .value("Day", point.day, unit: .day), y: .value("BPM", point.bpm))
                .foregroundStyle(by: .value("Run", TempoSeries.wholeSong))
            PointMark(x: .value("Day", point.day, unit: .day), y: .value("BPM", point.bpm))
                .foregroundStyle(by: .value("Run", TempoSeries.wholeSong))
                .symbol(by: .value("Run", TempoSeries.wholeSong))
                .symbolSize(30)
        }
        ForEach(heldEachDay, id: \.day) { point in
            LineMark(x: .value("Day", point.day, unit: .day), y: .value("BPM", point.bpm))
                .foregroundStyle(by: .value("Run", TempoSeries.held))
            PointMark(x: .value("Day", point.day, unit: .day), y: .value("BPM", point.bpm))
                .foregroundStyle(by: .value("Run", TempoSeries.held))
                .symbol(by: .value("Run", TempoSeries.held))
        }
    }

    /// Each day's cold run.
    @ChartContentBuilder private var coldRunDots: some ChartContent {
        ForEach(coldRuns, id: \.day) { point in
            PointMark(x: .value("Day", point.day, unit: .day), y: .value("BPM", point.bpm))
                .foregroundStyle(by: .value("Run", ColdRunKind(point).name))
                .symbol(by: .value("Run", ColdRunKind(point).name))
                // Clean, wider than the line's dot with a gap, so a cold run
                // at the day's held tempo shows around it, not under it; a
                // miss smaller.
                .symbolSize(point.isClean ? 240 : 80)
        }
    }

    /// The full speed, the day marked Able to Play, and the day pointed
    /// at.
    @ChartContentBuilder private var references: some ChartContent {
        if let fullSpeed {
            // Gray, a reference, not a third tempo; named in the legend,
            // as its name in the plot sat on a gridline or a point.
            RuleMark(y: .value("Full speed", fullSpeed.bpm))
                .foregroundStyle(Color.gray)
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                .accessibilityLabel(fullSpeed.name)
                .accessibilityValue("\(fullSpeed.bpm) BPM")
        }
        if let ableToPlayDay {
            // When the student first played it alone, so whether the
            // tempo held after it shows. Two points wide: at one, a
            // dotted green line fell short of 3:1 against the plot.
            RuleMark(x: .value("Day", ableToPlayDay, unit: .day))
                .foregroundStyle(Color.success)
                .lineStyle(StrokeStyle(lineWidth: 2, dash: [3, 2]))
                .accessibilityLabel("Marked Able to Play")
                .accessibilityValue(ableToPlayDay.formatted(.dateTime.month().day()))
                .annotation(position: .top, alignment: .trailing) {
                    Text("Able to Play").font(.caption)
                }
        }
        if let pointedAt {
            RuleMark(x: .value("Day", pointedAt.day, unit: .day))
                .foregroundStyle(.secondary.opacity(0.5))
                // A chart mark keeps its label but not a value
                .accessibilityLabel("Pointed at \(pointedAt.said)")
                // Fitted inside the plot: above it, the note sat on the
                // card's words over the chart.
                .annotation(
                    position: .top,
                    overflowResolution: .init(x: .fit(to: .plot), y: .fit(to: .plot))
                ) {
                    HoverNote(text: pointedAt.said)
                }
        }
    }
}

/// The tempo chart's series, by name, with each one's color and shape:
/// all the song's tempo in one color, warm and cold, told apart by shape;
/// a miss gray, never red; the whole song behind a section's line gray, a
/// reference, as the full speed is.
@MainActor
enum TempoSeries {
    /// The song's tempo, warm and cold: the system's blue, never the
    /// accent, which the person picks: a yellow one reads about 1.5:1 on
    /// white, under the 3:1 a mark needs, and a graphite one is the gray
    /// of a miss. Measured in the previews' renders, the blue holds 3.5:1
    /// on the chart's white (#FFFFFF) in light and 5.2:1 on #1E1E1E in
    /// dark, but only 3.0:1 on the window's gray (#ECECEC): moved off the
    /// white, it needs measuring again.
    nonisolated static let tempoColor = Color.blue

    /// The line's name, as the legend says it.
    static var held: String { "\(PracticeRules().cleanToPass) clean runs in a row" }
    /// The whole song's line behind a section's.
    static let wholeSong = "Whole song"

    static var names: [String] { [held, wholeSong] + ColdRunKind.allCases.map(\.name) }
    static var colors: [Color] {
        [tempoColor, Color.gray] + ColdRunKind.allCases.map(\.color)
    }
    static var shapes: [AnyChartSymbolShape] {
        [AnyChartSymbolShape(.circle), AnyChartSymbolShape(.circle)]
            + ColdRunKind.allCases.map(\.shape)
    }
}

/// How a day's cold run is charted: each kind a shape of its own, so color
/// is never all that tells them apart.
enum ColdRunKind: CaseIterable {
    case clean, withTheGuitarOff, missed

    init(_ point: ColdRunPoint) {
        self =
            switch (point.isClean, point.guitar) {
            case (false, _): .missed
            case (true, .silent): .withTheGuitarOff
            case (true, .heard): .clean
            }
    }

    var name: String {
        switch self {
        case .clean: "Clean cold run"
        case .withTheGuitarOff: "Clean cold run, song's guitar off"
        case .missed: "Cold run, not clean"
        }
    }

    var shape: AnyChartSymbolShape {
        switch self {
        case .clean: AnyChartSymbolShape(.circle.strokeBorder(lineWidth: 2))
        case .withTheGuitarOff: AnyChartSymbolShape(.square.strokeBorder(lineWidth: 2))
        case .missed: AnyChartSymbolShape(.cross)
        }
    }

    /// The SF Symbol the legend draws for it.
    var legendSymbol: String {
        switch self {
        case .clean: "circle"
        case .withTheGuitarOff: "square"
        case .missed: "xmark"
        }
    }

    var color: Color { self == .missed ? .gray : TempoSeries.tempoColor }
}
