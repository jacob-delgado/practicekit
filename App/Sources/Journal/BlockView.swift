import Journal
import Library
import Practice
import PracticeVocabulary
import SwiftUI

/// The practice block at a glance (docs/design.md, *Journal*): each week's
/// full and short days, and the days still to come, the parts of its test passed of the scale it
/// worked on, the tempo held for clean runs in a row of the song it
/// practiced most (or, when the whole song held none, of its best section
/// played alone), the song's name under the week it began, and a ring on
/// the weeks with the practice days the method asks for. Each row of
/// weeks names its lines once, at its left.
struct BlockView: View {
    let weeks: [BlockWeek]
    /// The days still to come in each week, by week number.
    let daysToCome: [Int: Int]
    /// The scale each week worked on, by week number.
    let scales: [Int: GateProgress]
    /// The week in progress, from 1.
    let current: Int?
    /// The practice days that earn a week its ring.
    let goalDays: Int
    /// The clean runs in a row a song's tempo is held for.
    let inARow: Int
    /// What each song is called, listed or gone from the library.
    let names: SongNames
    /// The person practicing's preferences; a preview without them shows
    /// the key folded.
    @Environment(PreferencesModel.self) private var preferences: PreferencesModel?
    /// Folded until opened, then kept open, as the person practicing left
    /// it: read once, it's in the way.
    private var showsKey: Binding<Bool> {
        Binding(
            get: { preferences?.showsBlockKey ?? false },
            set: { preferences?.set(\.showsBlockKey, to: $0) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // All the weeks in a row when they fit, else in two or three
            // rows, each named at its left.
            ViewThatFits(in: .horizontal) {
                weekRows(across: weeks.count)
                weekRows(across: (weeks.count + 1) / 2)
                weekRows(across: (weeks.count + 2) / 3)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Block")
            VStack(alignment: .leading, spacing: 4) {
                FigureNames(kind: .scale, runs: scaleRuns)
                FigureNames(kind: .song, runs: songRuns)
            }
            .font(.caption)
            .fixedSize(horizontal: false, vertical: true)
            Disclosure("What the bars and numbers mean", isExpanded: showsKey) {
                BlockLegend(weeks: weeks.count, goalDays: goalDays, inARow: inARow)
                    .padding(.top, 4)
            }
        }
    }

    /// The weeks, `count` to a row, each row's lines named once at its
    /// left: a name in every week was too small to read and said the
    /// same twelve times.
    private func weekRows(across count: Int) -> some View {
        let perRow = max(count, 1)
        let songStarts = songStarts
        return VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(stride(from: 0, to: weeks.count, by: perRow)), id: \.self) { first in
                HStack(alignment: .top, spacing: 4) {
                    RowNames()
                    ForEach(weeks[first..<min(first + perRow, weeks.count)], id: \.number) {
                        cell($0, songStart: songStarts[$0.number])
                    }
                }
            }
        }
    }

    /// `week`'s cell, `songStart` the name of the song it began, if any.
    private func cell(_ week: BlockWeek, songStart: String?) -> some View {
        let song = week.mostPracticedSong
        let section = week.sectionAlone
        return WeekCell(
            week: week, daysToCome: daysToCome[week.number] ?? 0, scale: scales[week.number],
            song: song, section: section,
            songName: (song?.song ?? section?.tempo.song).map(name(of:)), songStart: songStart,
            isCurrent: week.number == current, goalDays: goalDays, inARow: inARow)
    }

    /// The name of each week's song in the week it began, by week: a
    /// figure that drops reads as ground lost unless a new song is marked.
    private var songStarts: [Int: String] {
        songRuns.reduce(into: [:]) { $0[$1.first] = $1.name }
    }

    /// The scales the weeks worked on, each over its weeks, and the week
    /// it passed its gate.
    private var scaleRuns: [FigureRun] {
        FigureRun.runs(
            weeks.compactMap { week in
                scales[week.number].map { scale in
                    let name = scale.step.title
                    return FigureRun.Week(
                        number: week.number, subject: name, name: name,
                        reachedMark: scale.partsPassed == scale.parts)
                }
            }, reached: "passed")
    }

    /// The songs the weeks practiced longest, each over its weeks, and the
    /// week it first held full speed. A week whose song has no figure
    /// still names it, so another song's weeks either side aren't joined
    /// across it.
    private var songRuns: [FigureRun] {
        FigureRun.runs(
            weeks.compactMap { week in
                week.songWorkedOnLongest.map { song in
                    FigureRun.Week(
                        number: week.number, subject: song.folderName, name: name(of: song),
                        reachedMark: week.mostPracticedSong?.fullSpeedShare == .full)
                }
            }, reached: "full speed")
    }

    private func name(of song: SongID) -> String {
        names[song]
    }
}

/// One scale or song over the weeks it was worked on, weeks without
/// either between them included, and the first week it reached its mark.
private struct FigureRun {
    let subject: String
    let name: String
    let first: Int, last: Int
    let reachedWeek: Int?
    /// What reaching the mark is called: "passed", "full speed".
    let reached: String

    /// "A minor pentatonic, box 1: weeks 1–5, passed in week 5".
    var text: String {
        let weeks = first == last ? "week \(first)" : "weeks \(first)–\(last)"
        return "\(name): \(weeks)" + (reachedWeek.map { ", \(reached) in week \($0)" } ?? "")
    }

    /// A week's scale or song: which (a song by its ID, as two can share a
    /// name), what it's called, and whether it reached the mark.
    struct Week {
        let number: Int
        let subject: String
        let name: String
        let reachedMark: Bool
    }

    /// The runs of the same subject in `weeks`, in week order.
    static func runs(_ weeks: [Week], reached: String) -> [Self] {
        weeks.reduce(into: []) { runs, week in
            let reachedNow = week.reachedMark ? week.number : nil
            if let run = runs.last, run.subject == week.subject {
                runs[runs.count - 1] = Self(
                    subject: run.subject, name: week.name, first: run.first, last: week.number,
                    reachedWeek: run.reachedWeek ?? reachedNow, reached: reached)
            } else {
                runs.append(
                    Self(
                        subject: week.subject, name: week.name, first: week.number,
                        last: week.number, reachedWeek: reachedNow, reached: reached))
            }
        }
    }
}

/// Which scale or song a kind of figure is about, by its weeks: a figure
/// alone can't say a new scale began, which reads as ground lost.
private struct FigureNames: View {
    let kind: FigureKind
    let runs: [FigureRun]

    var body: some View {
        if !runs.isEmpty {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(kind.name).fontWeight(.semibold)
                Text(runs.map(\.text).joined(separator: "; "))
            }
            .accessibilityElement(children: .combine)
        }
    }
}

/// What the figures under each week mean, each drawn as it is.
private struct BlockLegend: View {
    let weeks: Int
    let goalDays: Int
    let inARow: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("A block is \(weeks) weeks of practice. Under each week:")
            // Each mark said as VoiceOver hears it in the weeks, where
            // every cell reads its figures out in words.
            HStack(spacing: 16) {
                BarKey(full: 1, short: 0, meaning: "A full day", spoken: "A tall bar")
                BarKey(full: 0, short: 1, meaning: "A short day", spoken: "A short bar")
                BarKey(full: 0, short: 0, meaning: "No practice", spoken: "A low gray bar")
            }
            HStack(spacing: 4) {
                Circle().strokeBorder(.primary, lineWidth: 2).frame(width: 16, height: 16)
                Text("\(goalDays) or more practice days")
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("A ringed week number: \(goalDays) or more practice days")
            Text(
                "A full day is 10 minutes or more, or a lesson. A short day, under 10 minutes, "
                    + "still counts as a practice day."
            )
            Text("Scale: how many parts of its test were passed by the week's end")
            Text(
                "Song: the one practiced longest, and its best tempo for \(inARow) clean in a row of the whole song, as a share of its full speed. It shows 99% at most until it reaches full speed, then Full. Its name is under the week it began."
            )
            Text(
                "In parentheses, as (78%): the whole song never played \(inARow) clean in a row that week, so this is its best section, played on its own."
            )
            // One cause a line, where one sentence of three clauses hid them.
            Text("No figure, when:")
            VStack(alignment: .leading, spacing: 2) {
                Text("• no scale was practiced that week;")
                Text(
                    "• neither the song nor a section was played \(inARow) clean in a row "
                        + "(a loop on its own doesn't count);")
                Text("• or the song's tempo isn't known.")
            }
            .padding(.leading, 8)
        }
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct WeekCell: View {
    let week: BlockWeek
    /// Its days after today: all seven in a week ahead.
    let daysToCome: Int
    /// The scale the week worked on.
    let scale: GateProgress?
    /// The song the week practiced most.
    let song: HeldTempo?
    /// Its best section played alone, when the whole song has no figure.
    let section: SectionTempo?
    let songName: String?
    /// The song's name, in the week it began.
    let songStart: String?
    let isCurrent: Bool
    let goalDays: Int
    let inARow: Int

    var body: some View {
        VStack(spacing: 4) {
            Text("\(week.number)")
                .font(.caption.weight(isCurrent ? .bold : .regular))
                .monospacedDigit()
                .frame(width: 24, height: 24)
                // Ringed in the label color, never the accent alone, which
                // the person picks: a yellow ring all but vanished. It
                // measures 14.3:1 light and 9.5:1 dark on the current
                // week's band, its faintest ground, in yellow.
                .overlay {
                    Circle().strokeBorder(.primary, lineWidth: 2)
                        .opacity(week.metGoal ? 1 : 0)
                }
            DaysBar(full: week.fullDays, short: week.shortDays, toCome: daysToCome)
            VStack(spacing: 1) {
                FigureLine(figure: scale.map { "\($0.partsPassed) of \($0.parts)" })
                FigureLine(figure: songFigure)
                SongStart(name: songStart)
            }
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity)
        .background(
            isCurrent ? AnyShapeStyle(.tint.opacity(0.12)) : AnyShapeStyle(.clear),
            in: RoundedRectangle(cornerRadius: 6)
        )
        .help(spoken)
        // Read as text: "Week 1, this week: 0 full days, 1 short day".
        .accessibilityRepresentation {
            Text("Week \(week.number)\(isCurrent ? ", this week" : ""): \(spoken)")
        }
    }

    private var spoken: String {
        if daysToCome >= 7 { return "to come" }
        var parts = [days(week.fullDays, "full"), days(week.shortDays, "short")]
        if daysToCome > 0 { parts.append(days(daysToCome, nil) + " to come") }
        if let scale {
            parts.append(
                "scale \(scale.step.scale.name) in \(scale.step.placeName): \(scale.partsPassed) of \(scale.parts) parts of its test passed"
            )
        }
        let new = songStart == nil ? "" : ", new this week"
        if let song, let songName {
            parts.append("song \(songName)\(new): \(inARow) clean in a row at \(song.said)")
        } else if let section, let songName {
            parts.append(
                "song \(songName)\(new): \(section.name) alone \(inARow) clean in a row at \(section.tempo.said), the whole song not yet"
            )
        } else if let songStart {
            parts.append("song \(songStart)\(new)")
        }
        if week.metGoal { parts.append("\(goalDays) or more practice days") }
        return parts.joined(separator: ", ")
    }

    /// The whole song's share of full speed, or its best section's in
    /// parentheses, set apart as the legend says: "78%", "Full".
    private var songFigure: String? {
        if let song { return song.fullSpeedShare?.figure }
        return section?.tempo.fullSpeedShare.map { "(\($0.figure))" }
    }

    /// "1 full day", "3 days".
    private func days(_ count: Int, _ kind: String?) -> String {
        let counted = [String(count), kind].compactMap { $0 }.joined(separator: " ")
        return count == 1 ? "\(counted) day" : "\(counted) days"
    }
}

/// What a week's figure measures, named as its row is.
private enum FigureKind {
    case scale, song

    var name: String { self == .scale ? "Scale" : "Song" }
}

/// The names of a row of weeks' lines, once at its left, each level with
/// its line in the weeks. Hidden from VoiceOver, which hears each week's
/// figures named in words.
private struct RowNames: View {
    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            Text("Week").frame(height: 24)
            Text("Days").frame(height: 16)
            VStack(alignment: .trailing, spacing: 1) {
                Text(FigureKind.scale.name)
                Text(FigureKind.song.name)
                SongStart(name: nil)
            }
        }
        .font(.caption)
        .padding(.vertical, 4)
        .accessibilityHidden(true)
    }
}

/// A week's figure on its row's line; a blank line in a week without one,
/// so the weeks' figures line up.
private struct FigureLine: View {
    let figure: String?

    var body: some View {
        Text(figure ?? " ").font(.caption).monospacedDigit()
    }
}

/// A song's name under the week it began, cut to the week's width (the
/// whole name is in the week's help and the names below the weeks); a
/// blank line in the other weeks, so the weeks line up.
private struct SongStart: View {
    let name: String?

    var body: some View {
        Text(name ?? " ")
            .font(.caption2)
            .lineLimit(1)
            .truncationMode(.tail)
            // As wide as a week's bar of days, so a long name can't widen
            // the week.
            .frame(maxWidth: 44)
    }
}

/// The legend's line for a bar of a day: the bar as the weeks draw it,
/// and what it means.
private struct BarKey: View {
    let full: Int
    let short: Int
    let meaning: String
    /// The bar described, for VoiceOver: "A gray bar".
    let spoken: String

    var body: some View {
        HStack(spacing: 4) {
            DaysBar(full: full, short: short, days: 1)
            Text(meaning)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(spoken): \(meaning.prefix(1).lowercased() + meaning.dropFirst())")
    }
}

/// A segment a day, standing on one baseline: full days full height,
/// short days half, days without practice a low gray mark, and days to
/// come left empty, as nothing has happened on them; an outline there
/// drew nine weeks ahead louder than the weeks practiced. A practice
/// day is the app's green, as Today's week and the Journal calendar
/// mark one, never the accent, which the person picks: a yellow bar all
/// but vanished. The gray is the system's secondary, at least 3:1
/// against the window as a mark that means something must be; a
/// fainter one disappeared.
private struct DaysBar: View {
    let full: Int
    let short: Int
    var toCome = 0
    var days = 7

    var body: some View {
        HStack(alignment: .bottom, spacing: 1.5) {
            ForEach(0..<days, id: \.self) { index in
                segment(index)
            }
        }
        .frame(height: 16, alignment: .bottom)
    }

    @ViewBuilder
    private func segment(_ index: Int) -> some View {
        let shape = RoundedRectangle(cornerRadius: 1)
        if index < full + short {
            shape.fill(.success).frame(width: 5, height: index < full ? 16 : 8)
        } else if index >= days - toCome {
            Color.clear.frame(width: 5, height: 16)
        } else {
            shape.fill(Color.secondary).frame(width: 5, height: 3)
        }
    }
}

#Preview("Week 3 of 12") {
    BlockView(
        weeks: previewWeeks(practiced: 3), daysToCome: previewDaysToCome(current: 3),
        scales: previewScales(practiced: 3), current: 3,
        goalDays: previewGoalDays, inARow: 5,
        names: PreviewLibrary.names
    )
    .frame(width: 632)
    .padding()
}

#Preview("Week 3 of 12, a yellow accent") {
    BlockView(
        weeks: previewWeeks(practiced: 3), daysToCome: previewDaysToCome(current: 3),
        scales: previewScales(practiced: 3), current: 3,
        goalDays: previewGoalDays, inARow: 5,
        names: PreviewLibrary.names
    )
    .frame(width: 632)
    .padding()
    .tint(.yellow)
}

#Preview("A whole block") {
    BlockView(
        weeks: previewWeeks(practiced: 12), daysToCome: previewDaysToCome(current: 12),
        scales: previewScales(practiced: 12), current: 12,
        goalDays: previewGoalDays, inARow: 5,
        names: PreviewLibrary.names
    )
    .frame(width: 632)
    .padding()
}

#Preview("A whole block, in a narrow window") {
    BlockView(
        weeks: previewWeeks(practiced: 12), daysToCome: previewDaysToCome(current: 12),
        scales: previewScales(practiced: 12), current: 12,
        goalDays: previewGoalDays, inARow: 5,
        names: PreviewLibrary.names
    )
    .frame(width: 512)
    .padding()
}

#Preview("What the bars and numbers mean, opened") {
    BlockLegend(weeks: 12, goalDays: previewGoalDays, inARow: 5)
        .frame(width: 632)
        .padding()
}

/// Up to three days to come in the `current` week, as many as its
/// practice leaves, and every day of the weeks after it.
@MainActor
private func previewDaysToCome(current: Int) -> [Int: Int] {
    previewWeeks(practiced: current).filter { $0.number >= current }.reduce(into: [:]) {
        $0[$1.number] = $1.number == current ? min(3, 7 - $1.fullDays - $1.shortDays) : 7
    }
}

/// The days a week the sample person means to practice.
private let previewGoalDays = 5

/// A 12-week block whose first `practiced` weeks have practice, the
/// others ahead; a week meets the goal on five days, as
/// ``Journal/blockWeeks(for:at:blockWeeks:goalDays:inARow:calendar:)`` judges.
@MainActor
private func previewWeeks(practiced: Int) -> [BlockWeek] {
    let start = Calendar.current.date(byAdding: .weekOfYear, value: 1 - practiced, to: .now) ?? .now
    return (1...12).map { number in
        let week =
            Calendar.current.date(byAdding: .weekOfYear, value: number - 1, to: start) ?? start
        guard number <= practiced else {
            return BlockWeek(
                number: number, start: week, fullDays: 0, shortDays: 0, practicedScales: false,
                songs: [:], metGoal: false)
        }
        let (fullDays, shortDays) = (2 + number % 4, number % 2)
        return BlockWeek(
            number: number, start: week, fullDays: fullDays, shortDays: shortDays,
            // Every third week without a scale, to show its blank.
            practicedScales: number % 3 != 0,
            // The song being learned, in week 6 only its chorus alone, an
            // older one played faster, and in week 4 one never timed
            // practiced longest, to show its blank.
            songs: [
                PreviewLibrary.typicalSong.id: SongWeek(
                    seconds: 3_600, heldBPM: number == 6 ? nil : 60 + number * 3,
                    bestSection: HeldSection(name: "Chorus", bpm: 70 + number * 3),
                    fullSpeedBPM: PreviewLibrary.typicalSong.tempo.fullSpeedBPM),
                PreviewLibrary.lessFamiliarSong.id: SongWeek(
                    seconds: 900, heldBPM: 140,
                    fullSpeedBPM: PreviewLibrary.lessFamiliarSong.tempo.fullSpeedBPM),
                PreviewLibrary.stemsDeletedSong.id: SongWeek(
                    seconds: number == 4 ? 5_400 : 300, heldBPM: 200),
            ],
            metGoal: fullDays + shortDays >= previewGoalDays)
    }
}

/// The scale each practiced week worked on: the path's first scale, its
/// gate passed in week 5, then the second; every third week none.
private func previewScales(practiced: Int) -> [Int: GateProgress] {
    let passed = [1: 0, 2: 1, 4: 2, 5: 3, 7: 0, 8: 1, 10: 2, 11: 2]
    return passed.filter { $0.key <= practiced }.reduce(into: [:]) { scales, week in
        scales[week.key] = GateProgress(
            step: ScalePath.beginner[week.key <= 5 ? 0 : 1], partsPassed: week.value)
    }
}
