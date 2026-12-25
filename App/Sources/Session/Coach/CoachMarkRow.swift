import Practice
import SwiftUI

/// The step's marks, pinned under the steps rather than at the foot of
/// the coach, so no line above them (Record armed, a loop's warning, Key's
/// move) pushes them out of view as the person reaches for them: Clean and
/// Miss, or a question's answers on the same keys, with what counts as
/// clean right above, or, while the step's song can't play and Clean and
/// Miss take no run, why they are dimmed. Only that one line is pinned with
/// them: the more the row holds, the less of the steps shows above it,
/// and at the window's first size the cold run's Record went under it.
/// Nothing where the step takes no marks, or a part is chosen by its
/// name.
struct CoachMarkRow: View {
    let model: SessionModel

    var body: some View {
        let stage = model.coachStage
        switch stage.keys {
        case .markARun, .answerKeptGoing:
            VStack(alignment: .leading, spacing: 8) {
                if !model.asksForRuns, stage.keys == .markARun {
                    Text("No runs count while \(model.stepSongName ?? "the song") can't play.")
                        .fixedSize(horizontal: false, vertical: true)
                } else if let cleanMeans = stage.cleanMeans(of: model.practiceStep) {
                    Text(cleanMeans).fixedSize(horizontal: false, vertical: true)
                }
                MarkButtons(clean: model.markTitle(.clean), miss: model.markTitle(.miss)) {
                    model.record($0)
                }
                .disabled(!model.canMark(.clean))
            }
        case .skipSayingWhere, .nothingLeft:
            EmptyView()
        }
    }
}

#Preview("The cold run's marks") {
    markRowPreview()
}

#Preview("Counting, after the cold run") {
    markRowPreview { $0.record(.clean) }
}

#Preview("Its song's tracks gone") {
    markRowPreview { $0.libraryChanged(playable: []) }
}

/// The marks on a session's song step, after `act`, as wide as the steps'
/// panel.
@MainActor
private func markRowPreview(_ act: (SessionModel) -> Void = { _ in }) -> some View {
    let flow = SessionFlow.preview(
        PreviewLibrary.practiced(), minutes: 15, song: PreviewLibrary.typicalSong,
        drills: [.warmUp])
    if let session = flow.session {
        session.go(to: session.kinds.firstIndex(of: .song) ?? 0)
        act(session)
    }
    return Group {
        if let session = flow.session {
            CoachMarkRow(model: session)
        } else {
            Text(flow.problem ?? "The session didn't start.")
        }
    }
    .frame(width: 268, alignment: .leading)
    .padding()
}
