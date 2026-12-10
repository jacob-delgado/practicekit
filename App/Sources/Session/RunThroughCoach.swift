import Practice
import SwiftUI

/// A review's run through its song: the run asked for, then, for a miss,
/// whether it kept going and where it slipped, answered on the same two
/// keys as Clean and Miss, which is all a pedal sends.
struct RunThroughCoach: View {
    let model: SessionModel
    let runThrough: RunThrough
    @FocusedValue(\.player) private var player

    var body: some View {
        switch runThrough.phase {
        case .awaitingRun:
            Text(model.runThroughPrompt).fixedSize(horizontal: false, vertical: true)
            if let setUp = model.runThroughSetUp {
                Text(setUp).fixedSize(horizontal: false, vertical: true)
            }
            if let player {
                if model.review?.kind == .review {
                    FullSpeedGuitarOff(player: player)
                } else if let bpm = model.runThroughLeftOffBPM {
                    LeftOffTempo(player: player, bpm: bpm)
                }
            }
            // Above the buttons it decides.
            Text(model.practiceStep.cleanMeans).fixedSize(horizontal: false, vertical: true)
            MarkButtons { model.record($0) }
                .disabled(!model.canRecordRep)
        case .askingIfItKeptGoing:
            if let line = model.stepFirstRunLine { Text(line) }
            Text("Did you keep going to the end?").fontWeight(.semibold)
            Text(
                "Kept going: wrong notes or chords, but you stayed with the band. Stopped: you stopped, or lost your place and sat out."
            )
            .fixedSize(horizontal: false, vertical: true)
            MarkButtons(clean: model.markTitle(.clean), miss: model.markTitle(.miss)) {
                model.record($0)
            }
            .disabled(!model.canMark(.clean))
        case .askingWhereItSlipped(_, let parts):
            if let line = model.stepFirstRunLine { Text(line) }
            Text("Where did it slip?").fontWeight(.semibold)
            FlowLayout(spacing: 6) {
                ForEach(parts, id: \.id) { part in
                    Button(Self.name(of: part, among: parts)) { model.runThroughSlipped(in: part) }
                }
            }
            .disabled(!model.canMark(.miss))
            HStack(spacing: 4) {
                Button(model.markTitle(.miss)) { model.runThroughSlipped(in: nil) }
                    .help("Skip (Delete)")
                    .accessibilityHint("Or press Delete.")
                KeyCap(symbol: "⌫", key: "Delete")
            }
            .disabled(!model.canMark(.miss))
        case .rated:
            RunThroughOutcome(model: model)
        }
    }

    /// `part`'s name, with where it starts when another of `parts` has
    /// the same ("Chorus, 1:05"), so each button says which.
    static func name(of part: SongFocus.Part, among parts: [SongFocus.Part]) -> String {
        guard parts.filter({ $0.name == part.name }).count > 1 else { return part.name }
        let seconds = Int(part.seconds.lowerBound)
        return "\(part.name), \(seconds / 60):\(String(format: "%02d", seconds % 60))"
    }
}

/// How a rated run through went, and what comes after it.
struct RunThroughOutcome: View {
    let model: SessionModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let line = model.stepFirstRunLine {
                if model.coach.firstRun == .clean {
                    TintedIconLabel.success(line)
                } else {
                    Text(line).fixedSize(horizontal: false, vertical: true)
                }
            }
            if let outcome = model.runThroughOutcome {
                Text(outcome).fixedSize(horizontal: false, vertical: true)
            }
            if let next = model.runThroughNext {
                Text(next).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

}

#if DEBUG
    /// The parts a preview's review asks about, in place of a player's.
    @MainActor
    private final class PreviewParts: RunsPlayed {
        let songParts = [
            SongFocus.Part(id: "verse", name: "Verse", seconds: 10...40),
            SongFocus.Part(id: "chorus-1", name: "Chorus", seconds: 40...65),
            SongFocus.Part(id: "bridge", name: "Bridge", seconds: 95...120),
            SongFocus.Part(id: "chorus-2", name: "Chorus", seconds: 120...150),
        ]
        func takePlayed() -> PlayedSinceLastRun? { nil }
        func forgetPlayed() {}
        func runMarked() {}
        func endTheRun() {}
    }

    @MainActor private let previewParts = PreviewParts()

    #Preview("Review, its run asked for") {
        coachPreview(on: .review)
    }

    #Preview("Review missed: did it keep going?") {
        coachPreview(on: .review) { session in
            session.record(.miss)
        }
    }

    #Preview("Review missed: where did it slip?") {
        coachPreview(on: .review) { session in
            session.runsPlayed = previewParts
            session.record(.miss)
            session.record(.miss)
        }
    }

    #Preview("Review stopped in the bridge") {
        coachPreview(on: .review) { session in
            session.runsPlayed = previewParts
            session.record(.miss)
            session.record(.miss)
            session.runThroughSlipped(in: previewParts.songParts[2])
        }
    }

    #Preview("Review of a learned song, to set up") {
        // A session on another song reviews the one the library can play.
        coachPreview(on: .review, song: PreviewLibrary.lessFamiliarSong)
            .focusedSceneValue(\.player, PlayerModel.preview())
    }

    #Preview("Review clean") {
        coachPreview(on: .review) { session in
            session.record(.clean)
        }
    }
#endif
