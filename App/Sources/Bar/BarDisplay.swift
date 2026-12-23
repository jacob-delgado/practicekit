import Library
import Practice
import SwiftUI

/// The display, like a music player's: what is on, how far along, and the
/// numbers a guitarist glances at.
struct BarDisplay: View {
    let player: PlayerModel?
    let session: SessionModel?

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                // Shorter whole words where the full title doesn't fit,
                // not "Step 1 of 1: So…"; VoiceOver hears it all.
                ViewThatFits(in: .horizontal) {
                    Text(title)
                    Text(shortTitle)
                }
                .font(.callout.weight(.semibold)).lineLimit(1)
                .accessibilityLabel(title)
                Strip(segments: segments)
                    .frame(height: 5)
                    .accessibilityHidden(true)
                detail
                    .font(.caption)
                    .lineLimit(1)
            }
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            Figure(value: tempo, unit: "BPM")
            Figure(value: key, unit: "key")
            if let session {
                count(session)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 8))
        .accessibilityElement(children: .combine)
    }

    /// The step's count of clean in a row: "0 clean" after a clean cold
    /// run read as the Clean not taken, so it says "0 of 5" over "in a
    /// row", which VoiceOver hears as the dots say it. Before the day's
    /// cold run is marked, the cold run in its place, as wide, as "0 of
    /// 5" read as the cold run one of the five.
    @ViewBuilder
    private func count(_ session: SessionModel) -> some View {
        let inARow = Figure(
            value: "\(session.streak) of \(session.coach.target)", unit: "in a row",
            spoken: GateCoach.count(clean: session.streak, of: session.coach.target))
        if session.coachStage == .firstRun(.cold) {
            ZStack {
                inARow.hidden().accessibilityHidden(true)
                Figure(value: "Cold", unit: "run", spoken: "Cold run")
            }
        } else {
            inARow
        }
    }

    private var title: String {
        if let session {
            return
                "Step \(session.index + 1) of \(session.kinds.count): \(session.stepTitle)"
        }
        return player?.song.name ?? "Nothing playing"
    }

    /// The title in fewer whole words: in a session, the step's alone.
    private var shortTitle: String { session?.stepTitle ?? title }

    @ViewBuilder
    private var detail: some View {
        if let session {
            // The step's time alone where both don't fit, not "Session
            // 0:01… 4:59", which reads as a range.
            let step = StepCountdown(
                remaining: session.stepRemaining, mayRunOver: session.stepMayRunOver)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) {
                    Text("Session \(StepsPanel.clock(session.elapsed)), step")
                    step
                }
                HStack(spacing: 4) {
                    Text("Step")
                    step
                }
            }
        } else if let player, player.durationSeconds > 0 {
            let position = WaveformView.clock(player.positionSeconds)
            let length = WaveformView.clock(player.durationSeconds)
            // The position alone where both don't fit, never a length cut
            // mid-number: the strip above shows how far through it is, and
            // VoiceOver, which reads the text shown, still hears the length.
            // Even digits, so the line doesn't shift as they tick.
            ViewThatFits(in: .horizontal) {
                Text("\(position) of \(length)")
                Text(position).accessibilityLabel("\(position) of \(length)")
            }
            .monospacedDigit()
        } else {
            // Fewer whole words where it doesn't fit, not "Choose a song in
            // the sidebar to…".
            ViewThatFits(in: .horizontal) {
                Text("Choose a song in the sidebar to play it here.")
                Text("Choose a song in the sidebar.")
                Text("Choose a song.")
            }
        }
    }

    /// Session steps done, on and to come; or how far the song has played.
    private var segments: [Strip.Segment] {
        if let session {
            return session.kinds.indices.map { index in
                index < session.index ? .done : index == session.index ? .current : .later
            }
        }
        guard let player, player.durationSeconds > 0 else { return [.later] }
        return [.fraction(player.positionSeconds / player.durationSeconds)]
    }

    private var tempo: String {
        guard let bpm = player?.playingTempoBPM else { return "–" }
        return "\(bpm)"
    }

    private var key: String {
        guard let player else { return "–" }
        return player.heardKey.short
    }
}

/// A number with its unit under it.
private struct Figure: View {
    let value: String
    let unit: String
    /// What VoiceOver hears, where the value and unit read otherwise.
    var spoken: String?

    var body: some View {
        let figure = VStack(spacing: 0) {
            Text(value).font(.callout.weight(.bold)).monospacedDigit()
            Text(unit).font(.caption2)
        }
        .frame(minWidth: 34)
        .accessibilityElement(children: .combine)
        if let spoken {
            figure.accessibilityLabel(spoken)
        } else {
            figure
        }
    }
}

/// A row of segments: done, current and later steps, or one bar filling.
private struct Strip: View {
    enum Segment: Equatable {
        case done, current, later
        case fraction(Double)
    }

    let segments: [Segment]

    var body: some View {
        GeometryReader { geometry in
            HStack(spacing: 2) {
                ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                    switch segment {
                    case .done: Capsule().fill(.tint)
                    case .current: Capsule().fill(.tint.opacity(0.5))
                    case .later: Capsule().fill(.quaternary)
                    case .fraction(let value):
                        ZStack(alignment: .leading) {
                            Capsule().fill(.quaternary)
                            Capsule().fill(.tint)
                                .frame(width: geometry.size.width * min(max(value, 0), 1))
                        }
                    }
                }
            }
        }
    }
}

#Preview("A song open") {
    BarDisplay(player: .preview(), session: nil)
        .frame(width: 400)
        .padding()
}

#Preview("A session's step") {
    let flow = SessionFlow.preview(PreviewLibrary.practiced(), song: PreviewLibrary.typicalSong)
    return BarDisplay(player: .preview(), session: flow.session)
        .frame(width: 400)
        .padding()
}
