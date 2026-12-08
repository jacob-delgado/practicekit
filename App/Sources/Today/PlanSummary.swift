import Library
import Practice
import SwiftUI

/// Today's plan as suggested for what's chosen and how long, or what's
/// still missing for one (docs/design.md, *Today*). The person sees each
/// step's share of the time, changes it in Edit Plan, and approves it by
/// starting.
struct PlanSummary: View {
    let state: TodayModel.PlanState
    /// What the open steps stand for, to name the scale and the review.
    let targets: PlanTargets
    /// The minutes of each sitting, of which the plan is the first.
    var sittings: [Int] = []
    let songs: [Song]
    let edit: () -> Void
    let reset: () -> Void

    var body: some View {
        switch state {
        case .waiting(let sentence):
            Text(sentence).foregroundStyle(.secondary)
        case .ready(let draft):
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Your \(draft.totalMinutes)-minute plan").font(.headline)
                            .monospacedDigit()
                        Text("Go over or under; the journal records what happened.")
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if draft.isEdited {
                        Button("Reset to Suggested", action: reset)
                    }
                    Button("Edit Plan…", action: edit)
                }
                PlanTiles(steps: draft.steps, detail: detail)
                if sittings.count == 2 {
                    Label(
                        "Over \(SessionPlan.longest) minutes is better as two sittings. This plan is the first \(sittings[0]) minutes; then take at least 90 minutes off the guitar, and plan the other \(sittings[1]).",
                        systemImage: "clock"
                    )
                    .fixedSize(horizontal: false, vertical: true)
                } else if draft.totalMinutes > SessionPlan.longest {
                    Label(
                        "Practice past an hour and a half is better split: the method takes a long break after 60 to 90 minutes.",
                        systemImage: "clock"
                    )
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Plan")
        }
    }

    private func detail(_ step: PracticeStep) -> String? {
        step.detail(targets: targets, on: .now, songs: songs)
    }
}

#Preview("Waiting for a choice") {
    planSummaryPreview(TodayModel.preview(PreviewLibrary.empty()))
}

#Preview("A 30-minute plan") {
    planSummaryPreview(
        TodayModel.preview(
            PreviewLibrary.practiced(), length: .preset(30),
            song: PreviewLibrary.typicalSong, drills: [.warmUp, .scale, .changes]))
}

#Preview("Two hours, past an hour and a half") {
    planSummaryPreview(
        TodayModel.preview(
            PreviewLibrary.practiced(), length: .other(120),
            song: PreviewLibrary.longTitleSong, drills: [.warmUp, .scale, .changes]))
}

/// The summary of `model`'s plan, as wide as Today's column.
@MainActor
private func planSummaryPreview(_ model: TodayModel) -> some View {
    PlanSummary(
        state: model.planState, targets: model.targets(songs: PreviewLibrary.songs),
        songs: PreviewLibrary.songs,
        edit: {}, reset: {}
    )
    .frame(width: 592, alignment: .leading)
    .padding()
}
