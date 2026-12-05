import Library
import Practice
import SwiftUI

/// Today's plan as suggested for what's chosen and how long, or what's
/// still missing for one.
struct PlanSummary: View {
    let state: TodayModel.PlanState
    /// The next scale on the person's path, to name the scale step.
    let pathScale: ScaleStep?
    let songs: [Song]

    var body: some View {
        switch state {
        case .waiting(let sentence):
            Text(sentence).foregroundStyle(.secondary)
        case .ready(let draft):
            VStack(alignment: .leading, spacing: 6) {
                Text("Your \(draft.totalMinutes)-minute plan").font(.headline)
                ForEach(draft.steps) { step in
                    HStack {
                        Text(step.kind.title)
                        if let detail = step.step.detail(
                            pathScale: pathScale, on: .now, songs: songs)
                        {
                            Text(detail).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(step.minutes) min").monospacedDigit()
                    }
                }
                Text("The plan is an intention: going over or under is fine.")
                    .foregroundStyle(.secondary)
                if draft.totalMinutes > SessionPlan.longest {
                    Label(
                        "Practice past an hour and a half is better split: the method takes a long break after 60 to 90 minutes.",
                        systemImage: "clock"
                    )
                    .foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Plan")
        }
    }
}
