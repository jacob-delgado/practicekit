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
    var title: (Int) -> String = { "Your \($0)-minute plan" }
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
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title(draft.totalMinutes)).font(.headline)
                            .monospacedDigit()
                        Text("Go over or under; the journal records what happened.")
                    }
                    Spacer()
                    if draft.isEdited {
                        Button("Reset to Suggested", action: reset)
                    }
                    Button("Edit Plan…", action: edit)
                }
                PlanTiles(steps: draft.steps, detail: detail)
                if let sittingNote {
                    Label(sittingNote, systemImage: "clock")
                        .fixedSize(horizontal: false, vertical: true)
                } else if draft.totalMinutes > SessionPlan.longest {
                    Label(
                        "Over \(SessionPlan.longest) minutes is better as two sittings, with at least 90 minutes off the guitar between them.",
                        systemImage: "clock"
                    )
                    .fixedSize(horizontal: false, vertical: true)
                }
                // Segments, not a button whose title flips: the chosen way
                // shows.
                if let sittings {
                    Picker(
                        "Plan the day as",
                        selection: Binding(get: { sittings }, set: chooseSittings)
                    ) {
                        ForEach(DaySittings.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .fixedSize()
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
    return PlanSummary(
        state: planTunedAtLaunch(for: model),
        targets: model.targets(songs: PreviewLibrary.songs), songs: PreviewLibrary.songs,
        edit: {}, reset: {}
    )
    .frame(width: 592, alignment: .leading)
    .padding()
}

/// `model`'s plan as suggested after tuning with the launch tuner today,
/// built here rather than through the model, whose record of the launch
/// tuning every window shares.
@MainActor
private func planTunedAtLaunch(for model: TodayModel) -> TodayModel.PlanState {
    do {
        let steps = try SessionPlan.suggest(
            minutes: model.minutes ?? SessionPlan.shortest, focus: model.focus,
            tuningToday: .tunedAtLaunch)
        return .ready(PlanDraft(suggested: steps))
    } catch {
        // The preview chose a song and a length; still, say what's missing.
        return .waiting("Choose what to work on and how long.")
    }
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
