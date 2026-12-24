import Journal
import PracticeVocabulary
import SwiftUI

/// A step's page when the step can't show what it needs: why, in a
/// sentence that ends on the ways on, and a button for each: putting
/// the song back from the Trash, importing it again, playing it with the
/// click, then the step's own, skipping it (Tune going on with one's own
/// tuner, as the tuner says it), or on the last step finishing the
/// session.
struct StepUnavailable: View {
    /// Why the step can't show what it needs, with what can put it right.
    enum Why {
        /// The step's song is in the Trash.
        case inTrash(TrashedSong)
        /// The step's song, `songName`, lost its separated tracks; it can
        /// be played with the click from `clickAt` when that is said: on a
        /// step that counts runs, of a song whose tempo is known.
        case tracksMissing(songName: String, clickAt: (bpm: Int, fullSpeed: Int)?)
        /// The step's song, `songName` when known, is no longer in the
        /// library.
        case songGone(songName: String?)
        /// The song the step's chord changes come from is no longer in
        /// the library.
        case chordChangesSongGone
        /// The step's chord changes have no one practicing to record
        /// them for.
        case chordChangesWithNoOne
        /// The tuner couldn't start.
        case tunerUnavailable
        /// The person's scale progress couldn't be read.
        case scaleProgressUnread
    }

    let model: SessionModel
    let why: Why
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
                waysToPutItRight
                if model.isOnLastStep {
                    Button("Finish and Save", action: finish)
                        // As the bar's Finish takes it (`SessionControls`).
                        .accessibilityAction { model.finish() }
                } else if case .tunerUnavailable = why {
                    // Tuning with one's own tuner is the step, not a skip
                    // of it: the tuner's own words for going on.
                    Button("I'll Use My Own Tuner", action: model.next)
                } else {
                    Button("Skip This Step", action: model.next)
                }
            }
        }
        .padding()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(model.stepTitle)
    }

    /// Why, then the ways on, the step's own last: what its button beside
    /// Put Back, Import Again… or Play It with the Click does.
    private var sentence: String {
        let own = model.isOnLastStep ? "finish the session" : "skip this step"
        let ownAlone = model.isOnLastStep ? "Finish the session." : "Skip this step."
        switch why {
        case .inTrash(let song):
            return "\(song.title) is in the Trash. Put it back to practice it, or \(own)."
        case .tracksMissing(let name, let clickAt):
            let ways =
                clickAt == nil
                ? "Import it again," : "Import it again, play it with the click instead,"
            return "\(name) can't play: its separated tracks are missing. \(ways) or \(own)."
        case .songGone(let name):
            return "\(name ?? "The song") isn't in the library anymore. \(ownAlone)"
        case .chordChangesSongGone:
            return "The song for these chord changes isn't in the library. \(ownAlone)"
        case .chordChangesWithNoOne:
            return "These chord changes can't be recorded without someone practicing. \(ownAlone)"
        case .tunerUnavailable:
            let then = model.isOnLastStep ? ", then finish the session" : " instead"
            return "The tuner isn't available right now. Tune with your own tuner\(then)."
        case .scaleProgressUnread:
            return "Your scale progress couldn't be read. \(ownAlone)"
        }
    }

    /// Put Back, Import Again… and Play It with the Click, where `why`
    /// offers them.
    @ViewBuilder
    private var waysToPutItRight: some View {
        switch why {
        case .inTrash(let song):
            Button("Put Back") { putBack(song) }
        case .tracksMissing(let name, let clickAt):
            Button("Import Again…") { importAgain(name) }
            if let clickAt {
                Button("Play It with the Click") {
                    model.playWithClick(at: clickAt.bpm, fullSpeedBPM: clickAt.fullSpeed)
                }
            }
        case .songGone, .chordChangesSongGone, .chordChangesWithNoOne, .tunerUnavailable,
            .scaleProgressUnread:
            EmptyView()
        }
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
    unavailablePreview(why: .tracksMissing(songName: PreviewLibrary.typicalSong.name, clickAt: nil))
}

#Preview("The last step's song can't play: Finish and Save") {
    unavailablePreview(
        onLastStep: true,
        why: .tracksMissing(songName: PreviewLibrary.typicalSong.name, clickAt: nil))
}

#Preview("Tune without the tuner: I'll Use My Own Tuner") {
    unavailablePreview(on: .tune, why: .tunerUnavailable)
}

/// The page of a 15-minute session's first `kind` step, or of its last
/// step, as it shows for `why`, in a window's main area.
@MainActor
private func unavailablePreview(
    on kind: StepKind = .song, onLastStep: Bool = false, why: StepUnavailable.Why
) -> some View {
    let flow = SessionFlow.preview(PreviewLibrary.practiced(), song: PreviewLibrary.typicalSong)
    if let session = flow.session {
        let last = session.kinds.count - 1
        session.go(to: onLastStep ? last : session.kinds.firstIndex(of: kind) ?? last)
    }
    return Group {
        if let session = flow.session {
            StepUnavailable(model: session, why: why, putBack: { _ in }, importAgain: { _ in })
        } else {
            Text(flow.problem ?? "The session didn't start.")
        }
    }
    .frame(width: 700, height: 400)
}
