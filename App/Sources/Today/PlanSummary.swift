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
    /// The heading for a plan of so many minutes.
    var title: (Int) -> String = { "Your \(SessionPlan.lengthName(minutes: $0)) plan" }
    /// What the plan says about a long day's two sittings, if it is one.
    var sittingNote: String?
    /// How a long day is planned, as two sittings or one, if it is one,
    /// and planning it the other way.
    var sittings: DaySittings?
    // Main-actor, so Sendable, as the picker's binding needs.
    var chooseSittings: @MainActor (DaySittings) -> Void = { _ in }
    let songs: [Song]
    let edit: () -> Void
    let reset: () -> Void

    var body: some View {
        switch state {
        case .waiting(let sentence):
            Text(sentence)
        case .ready(let draft):
            VStack(alignment: .leading, spacing: 10) {
                // The way a long day is planned beside Edit Plan…, or on
                // the line under the heading when the row can't hold it.
                ViewThatFits(in: .horizontal) {
                    heading(draft) { sittingsPicker }
                    VStack(alignment: .leading, spacing: 8) {
                        heading(draft) { EmptyView() }
                        sittingsPicker
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    if let note = note(draft) {
                        Label(note, systemImage: "clock")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("Go over or under; the journal records what happened.")
                }
                PlanTiles(steps: draft.steps, detail: detail)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Plan")
        }
    }

    /// The plan's title, and its buttons with `beforeEdit` just before
    /// Edit Plan….
    private func heading(
        _ draft: PlanDraft, @ViewBuilder beforeEdit: () -> some View
    ) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title(draft.totalMinutes)).font(.headline)
                .monospacedDigit()
                .fixedSize()
            Spacer()
            if draft.isEdited {
                Button("Reset to Suggested", action: reset).fixedSize()
            }
            beforeEdit()
            Button("Edit Plan…", action: edit).fixedSize()
        }
    }

    /// The heading's subtitle: what the plan says of a long day's two
    /// sittings, or, edited past an hour and a half, the break the method
    /// advises.
    private func note(_ draft: PlanDraft) -> String? {
        if let sittingNote { return sittingNote }
        guard draft.totalMinutes > SessionPlan.longest else { return nil }
        return
            "Over \(SessionPlan.longest) minutes is better as two sittings, with at least 90 minutes off the guitar between them."
    }

    // Segments, not a button whose title flips: the chosen way shows.
    @ViewBuilder
    private var sittingsPicker: some View {
        if let sittings {
            Picker(
                "Plan the day as",
                selection: Binding(get: { sittings }, set: chooseSittings)
            ) {
                ForEach(DaySittings.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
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

#Preview("Two hours, the second sitting") {
    let model = TodayModel.preview(
        PreviewLibrary.practiced(), length: .other(120),
        song: PreviewLibrary.typicalSong, drills: [.warmUp, .scale, .changes])
    model.sittingStarted()
    return planSummaryPreview(model)
}

#Preview("Two hours in one sitting") {
    let model = TodayModel.preview(
        PreviewLibrary.practiced(), length: .other(120),
        song: PreviewLibrary.typicalSong, drills: [.warmUp, .scale, .changes])
    model.daySittings = .one
    return planSummaryPreview(model)
}

#Preview("A 30-minute plan, tuned at launch") {
    let model = TodayModel.preview(
        PreviewLibrary.practiced(), length: .preset(30),
        song: PreviewLibrary.typicalSong, drills: [.warmUp, .scale, .changes])
    model.launchTunedAt = .now
    return planSummaryPreview(model)
}

/// The summary of `model`'s plan, as wide as Today's column.
@MainActor
private func planSummaryPreview(_ model: TodayModel) -> some View {
    PlanSummary(
        state: model.planState, targets: model.targets(songs: PreviewLibrary.songs),
        title: model.planTitle, sittingNote: model.sittingNote,
        sittings: model.daySittings, chooseSittings: { model.daySittings = $0 },
        songs: PreviewLibrary.songs,
        edit: {}, reset: {}
    )
    .frame(width: 592, alignment: .leading)
    .padding()
}
