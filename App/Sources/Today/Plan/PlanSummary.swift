import Library
import Practice
import SwiftUI

/// Today's plan as suggested for what's chosen and how long, or what's
/// still missing for one (docs/design.md, *Today*). The person sees each
/// step's share of the time, changes it in Edit Plan, and approves it by
/// starting.
struct PlanSummary: View {
    let plan: TodayPlan
    /// What the open steps stand for, to name the scale and the review.
    let targets: PlanTargets
    /// The heading for a plan of so many minutes.
    var title: (Int) -> String = { "Your \(SessionPlan.lengthName(minutes: $0)) plan" }
    /// What the plan says about a long day's sittings, if it is one.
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
        switch plan {
        case .waiting(let why):
            Text(why.sentence)
        case .shown(let draft, _, _):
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
                    // Plain text, at the margin of the line under it.
                    if let sittingNote {
                        Text(sittingNote).fixedSize(horizontal: false, vertical: true)
                    }
                    // Tuning isn't practice: its time is on top of the
                    // minutes chosen, which the heading names.
                    if draft.totalMinutes == 0 {
                        Text("Only tuning is planned, no practice.")
                    } else if draft.steps.contains(where: { !$0.kind.isTimed }) {
                        Text("\(draft.totalMinutes) minutes of practice, after tuning.")
                    }
                    Text("Go over or under; the journal records what happened.")
                }
                PlanTiles(steps: draft.steps, names: StepNames(targets: targets, songs: songs))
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
        plan: model.plan, targets: model.targets(songs: PreviewLibrary.songs),
        title: model.planTitle, sittingNote: model.sittingNote,
        sittings: model.daySittings, chooseSittings: { model.daySittings = $0 },
        songs: PreviewLibrary.songs,
        edit: {}, reset: {}
    )
    .frame(width: 592, alignment: .leading)
    .padding()
}
