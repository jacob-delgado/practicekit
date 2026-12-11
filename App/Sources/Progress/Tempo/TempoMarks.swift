import Charts
import Journal
import SwiftUI

/// The tempo chart's marks (docs/design.md, *Progress*): the line charted,
/// a day's fastest clean run alone as a faint dot beside it, the whole
/// song's line in gray behind a section's, each day's cold run told apart
/// by shape, the full speed, the day the song was marked Able to Play,
/// and the day pointed at.
struct TempoMarks: ChartContent {
    /// The line charted.
    let held: [DayTempo]
    /// Its days' fastest clean runs alone, those faster than the line.
    let fastest: [DayTempo]
    /// Behind a section's line, its whole song's.
    let wholeSong: [DayTempo]
    let coldRuns: [ColdRunPoint]
    /// The full speed, and what the dashed line is called.
    let fullSpeed: (bpm: Int, name: String)?
    /// The day the song came into Can play, in the range.
    let ableToPlayDay: Date?
    /// The day pointed at, and what it says.
    let pointedAt: (day: Date, said: String)?

    var body: some ChartContent {
        lines
        dots
        references
    }

    /// The line charted, and behind a section's its whole song's.
    @ChartContentBuilder private var lines: some ChartContent {
        ForEach(wholeSong, id: \.day) { point in
            LineMark(x: .value("Day", point.day, unit: .day), y: .value("BPM", point.bpm))
                .foregroundStyle(by: .value("Run", TempoSeries.wholeSong))
            PointMark(x: .value("Day", point.day, unit: .day), y: .value("BPM", point.bpm))
                .foregroundStyle(by: .value("Run", TempoSeries.wholeSong))
                .symbol(by: .value("Run", TempoSeries.wholeSong))
                .symbolSize(30)
        }
        ForEach(held, id: \.day) { point in
            LineMark(x: .value("Day", point.day, unit: .day), y: .value("BPM", point.bpm))
                .foregroundStyle(by: .value("Run", TempoSeries.held))
            PointMark(x: .value("Day", point.day, unit: .day), y: .value("BPM", point.bpm))
                .foregroundStyle(by: .value("Run", TempoSeries.held))
                .symbol(by: .value("Run", TempoSeries.held))
        }
    }

    /// Each day's fastest clean run alone, small and faint, and its cold
    /// run.
    @ChartContentBuilder private var dots: some ChartContent {
        ForEach(fastest, id: \.day) { point in
            PointMark(x: .value("Day", point.day, unit: .day), y: .value("BPM", point.bpm))
                .foregroundStyle(by: .value("Run", TempoSeries.fastest))
                .symbol(by: .value("Run", TempoSeries.fastest))
                .symbolSize(30)
        }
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
            // Gray, a reference, not a third tempo.
            RuleMark(y: .value("Full speed", fullSpeed.bpm))
                .foregroundStyle(Color.gray)
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                .annotation(position: .top, alignment: .leading) {
                    Text("\(fullSpeed.name), \(fullSpeed.bpm) BPM").font(.caption)
                }
        }
        if let ableToPlayDay {
            // When the student first played it alone, so whether the
            // tempo held after it shows.
            RuleMark(x: .value("Day", ableToPlayDay, unit: .day))
                .foregroundStyle(Color.green)
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 2]))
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
                .annotation(position: .top, overflowResolution: .init(x: .fit, y: .disabled)) {
                    HoverNote(text: pointedAt.said)
                }
        }
    }
}

/// The tempo chart's series, by name, with each one's color and shape:
/// all the song's tempo in one color, warm and cold, told apart by shape;
/// a miss gray, never red; the whole song behind a section's line gray, a
/// reference, as the full speed is.
enum TempoSeries {
    /// The line's name, as the legend says it.
    static var held: String { "\(AppSettings.rules.cleanToPass) clean runs in a row" }
    /// A day's fastest clean run alone.
    static let fastest = "Fastest clean run"
    /// The whole song's line behind a section's.
    static let wholeSong = "Whole song"
    /// Faint, as one run says less than the line.
    static let fastestColor = Color.accentColor.opacity(0.4)

    static var names: [String] { [held, fastest, wholeSong] + ColdRunKind.allCases.map(\.name) }
    static var colors: [Color] {
        [Color.accentColor, fastestColor, Color.gray] + ColdRunKind.allCases.map(\.color)
    }
    static var shapes: [AnyChartSymbolShape] {
        [AnyChartSymbolShape(.circle), AnyChartSymbolShape(.circle), AnyChartSymbolShape(.circle)]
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

    var color: Color { self == .missed ? .gray : .accentColor }
}
