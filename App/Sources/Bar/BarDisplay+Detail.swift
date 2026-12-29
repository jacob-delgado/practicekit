import AudioEngine
import Practice
import SwiftUI

/// The display's line under the title: in a session the step's clock,
/// else the song's position, or what a song loading or unable to play
/// says; each in fewer whole words where it doesn't fit.
extension BarDisplay {
    /// The line in its caption, never wrapped; outside a session laid
    /// over its shortest forms, which the lines are never narrower than.
    var detailLine: some View {
        Group {
            if session == nil {
                ZStack(alignment: .leading) {
                    Self.shortestDetails
                    detail
                }
            } else {
                detail
            }
        }
        .font(.caption)
        .lineLimit(1)
    }

    /// The line under a song's name in its shortest forms, unseen, under
    /// it: the lines are never narrower than the widest of them
    /// (``FirstLineSetsWidth``), so a short name leaves "Can't play." and
    /// "Loading…" whole. All of them whatever the song's phase, so the bar
    /// holds still as a song loads and plays, or can't.
    private static var shortestDetails: some View {
        ZStack {
            Text("Can't play.")
            Text("Loading…")
            Text(verbatim: "0:00").monospacedDigit()
        }
        .fixedSize()
        .hidden()
        .accessibilityHidden(true)
    }

    /// The step's clock in a session, else the song's position, or what
    /// a song loading or unable to play says.
    @ViewBuilder
    private var detail: some View {
        if let session, let remaining = session.stepRemaining {
            // The step's time alone where the session's doesn't fit, never
            // "Session 0:01… 4:59", which reads as a range.
            let countdown = StepCountdown(
                remaining: remaining, mayRunOver: session.stepMayRunOver)
            // Laid out as past the step's time, "−0:00", whether it is or
            // not, so a step running over widens nothing around it.
            let overTime = "−" + StepsPanel.clock(abs(remaining))
            let steadyCountdown = countdown.fixedSize()
                .laidOut(as: Text(Self.steady(overTime)).monospacedDigit())
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) {
                    let clock = StepsPanel.clock(session.elapsed)
                    Self.ticking(
                        Text("Session \(clock), step"),
                        steadyAs: Text("Session \(Self.steady(clock)), step"))
                    steadyCountdown
                }
                HStack(spacing: 4) {
                    Text("Step")
                    steadyCountdown
                }
                .fixedSize()
            }
        } else if let session {
            notTimed(session)
        } else if let player, player.durationSeconds > 0 {
            SongPosition(place: player.place, durationSeconds: player.durationSeconds)
        } else if let player {
            notPlayable(player)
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

    /// A song open with nothing to play yet, as its page says it: loading,
    /// or unable to play and what to do, in the page's buttons' words. The
    /// bar has a song only from a player on screen, which outside a
    /// session is the song's page, open above it; in a session the line
    /// is the step's clock. In fewer whole words where it doesn't fit,
    /// each shorter form heard as the whole sentence, as the position is.
    @ViewBuilder
    private func notPlayable(_ player: PlayerModel) -> some View {
        switch player.phase {
        case .failed(.tracksUnreadable):
            let whole: LocalizedStringKey = "Can't play: try again, or import it again."
            ViewThatFits(in: .horizontal) {
                Text(whole)
                Text("Can't play: try again.").accessibilityLabel(Text(whole))
                Text("Can't play.").accessibilityLabel(Text(whole))
            }
        case .failed(.soundUnavailable):
            let whole: LocalizedStringKey = "Can't play: check Sound settings."
            ViewThatFits(in: .horizontal) {
                Text(whole)
                Text("Can't play.").accessibilityLabel(Text(whole))
            }
        case .loading, .ready:
            // Ready comes with the song's length, so only a song loading
            // is here.
            let whole: LocalizedStringKey = "Loading the song…"
            ViewThatFits(in: .horizontal) {
                Text(whole)
                Text("Loading…").accessibilityLabel(Text(whole))
            }
        }
    }

    /// Tune, which isn't timed, so the session's time stands still on it:
    /// said, so it never reads as stuck, with the session's time once
    /// practice has begun, leaving "tuning" to the title, which says
    /// Tune; "Not timed" alone where that doesn't fit, and nothing where
    /// neither does, never "Not t…". VoiceOver hears it all.
    private func notTimed(_ session: SessionModel) -> some View {
        let hasBegun = session.elapsed >= 1
        let clock = StepsPanel.clock(session.elapsed)
        let spoken =
            hasBegun
            ? "Session \(StepsPanel.spoken(session.elapsed)), tuning, not timed"
            : "Tuning, not timed"
        return ViewThatFits(in: .horizontal) {
            if hasBegun {
                Self.ticking(
                    Text("Session \(clock) · not timed"),
                    steadyAs: Text("Session \(Self.steady(clock)) · not timed"))
            } else {
                Text("Tuning · not timed")
            }
            Text("Not timed")
            Text(verbatim: "")
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isStaticText)
    }

    /// `live`, which ticks as it runs, laid out as `steady`, the same with
    /// every digit a 0 (``steady(_:)``), as wide in even digits: the bar is
    /// laid out again only when the count of digits changes, not every
    /// second.
    fileprivate static func ticking(_ live: Text, steadyAs steady: Text) -> some View {
        live.monospacedDigit().fixedSize().laidOut(as: steady.monospacedDigit())
    }

    /// `text` with every digit a 0.
    fileprivate static func steady(_ text: String) -> String {
        String(text.map { $0.isNumber ? "0" : $0 })
    }
}

/// The song's position and its length, "0:12 of 1:04", or the position
/// alone where both don't fit, never a length cut mid-number: the strip
/// above shows how far through it is, and VoiceOver, which reads the
/// text shown, still hears the length. Even digits, so the line doesn't
/// shift as they tick. A view of its own, reading the clock's whole
/// seconds, so it is drawn again once a second as the song plays, and
/// the display around it not at all.
private struct SongPosition: View {
    let place: SongPlace
    let durationSeconds: Double

    var body: some View {
        let position = WaveformView.clock(Double(place.wholeSeconds))
        let length = WaveformView.clock(durationSeconds)
        ViewThatFits(in: .horizontal) {
            BarDisplay.ticking(
                Text("\(position) of \(length)"),
                steadyAs: Text("\(BarDisplay.steady(position)) of \(BarDisplay.steady(length))"))
            BarDisplay.ticking(
                Text(position).accessibilityLabel("\(position) of \(length)"),
                steadyAs: Text(BarDisplay.steady(position)))
        }
    }
}

#Preview("The position and the length, then the position alone where narrow") {
    let place = SongPlace()
    place.move(to: 72.4)
    return VStack(alignment: .leading, spacing: 12) {
        SongPosition(place: place, durationSeconds: 204)
        SongPosition(place: place, durationSeconds: 204)
            .frame(width: 40, alignment: .leading)
    }
    .padding()
}
