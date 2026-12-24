import Journal
import SwiftUI

/// A step's page when the step can't show what it needs: why, in a
/// sentence, and the ways on: putting back the song `puttingBack` names
/// from the Trash, importing the song `importing` names again, playing
/// it with the click from a tempo when `clickAt` says one, else skipping
/// the step, or on the last step finishing the session.
struct StepUnavailable: View {
    let model: SessionModel
    let sentence: String
    var puttingBack: TrashedSong?
    var importing: String?
    var clickAt: (bpm: Int, fullSpeed: Int)?
    /// Puts the song back from the Trash.
    let putBack: (TrashedSong) -> Void
    /// Opens the files to import, asking for the one the song named came
    /// from.
    let importAgain: (_ songName: String) -> Void
    /// Finish and Save, kept from the second click of a double-click on
    /// Skip This Step.
    @State private var secondClick = SecondClickGuard()

    var body: some View {
        VStack(spacing: 12) {
            Text(model.stepTitle).pageTitleStyle()
            Image(systemName: "exclamationmark.triangle")
                .font(.title)
                .accessibilityHidden(true)
            Text(sentence)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            HStack {
                if let puttingBack {
                    Button("Put Back") { putBack(puttingBack) }
                }
                if let importing {
                    Button("Import Again…") { importAgain(importing) }
                }
                if let clickAt {
                    Button("Play It with the Click") {
                        model.playWithClick(at: clickAt.bpm, fullSpeedBPM: clickAt.fullSpeed)
                    }
                }
                if model.isOnLastStep {
                    Button("Finish and Save", action: finish)
                } else {
                    Button("Skip This Step", action: model.next)
                }
            }
        }
        .padding()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(model.stepTitle)
    }

    /// Finishes, unless this is the second click of a double-click on
    /// Skip This Step, whose place Finish and Save takes under the
    /// pointer (``SecondClickGuard``).
    private func finish() {
        guard !secondClick.ignoresThisPress() else { return }
        model.finish()
    }
}

#Preview("A song step whose song can't play: Skip This Step") {
    unavailablePreview(onLastStep: false)
}

#Preview("The last step's song can't play: Finish and Save") {
    unavailablePreview(onLastStep: true)
}

/// The page of a 15-minute session's song step, or of its last step, as
/// it shows with the song's separated tracks gone, in a window's main
/// area.
@MainActor
private func unavailablePreview(onLastStep: Bool) -> some View {
    let song = PreviewLibrary.typicalSong
    let flow = SessionFlow.preview(PreviewLibrary.practiced(), song: song)
    if let session = flow.session {
        let last = session.kinds.count - 1
        session.go(to: onLastStep ? last : session.kinds.firstIndex(of: .song) ?? last)
    }
    return Group {
        if let session = flow.session {
            StepUnavailable(
                model: session,
                sentence: "\(song.name) can't play: its separated tracks are missing. "
                    + "Import it again, or skip this step.",
                importing: song.name, putBack: { _ in }, importAgain: { _ in })
        } else {
            Text(flow.problem ?? "The session didn't start.")
        }
    }
    .frame(width: 700, height: 400)
}
