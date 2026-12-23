import SwiftUI

/// A step's time left. Past its plan it keeps counting, below zero and in
/// red ("−0:05"); the minus sign and VoiceOver's "over" say so without
/// relying on the color. A step the coach asks to finish past its time
/// (`mayRunOver`) isn't red: running over is what it asks. Tune, which
/// isn't timed, has none (`remaining` nil), so says "Not timed" in its
/// place.
struct StepCountdown: View {
    let remaining: Double?
    var mayRunOver = false

    var body: some View {
        if let remaining {
            countdown(remaining)
        } else {
            // Tune: no countdown to stand blank, in the countdown's
            // place, at body size however large the countdown is.
            Text("Not timed").font(.body)
        }
    }

    private func countdown(_ remaining: Double) -> some View {
        let isOver = remaining < 0
        return Text(Self.text(remaining))
            .monospacedDigit()
            .foregroundStyle(
                isOver && !mayRunOver ? AnyShapeStyle(.red) : AnyShapeStyle(.primary)
            )
            .accessibilityLabel(
                isOver
                    ? "\(StepsPanel.spoken(-remaining)) over"
                    : "\(StepsPanel.spoken(remaining)) left")
    }

    /// The time left as shown: "4:59", or past the plan "−0:05".
    static func text(_ remaining: Double) -> String {
        (remaining < 0 ? "−" : "") + StepsPanel.clock(abs(remaining))
    }
}

#Preview("Tune, not timed, where a countdown would be") {
    StepCountdown(remaining: nil)
        .font(.system(size: 64, weight: .light))
        .padding()
}

#Preview("A step over its time") {
    StepCountdown(remaining: -35)
        .font(.system(size: 64, weight: .light))
        .padding()
}

#Preview("A step over its time, as its coach asks") {
    StepCountdown(remaining: -35, mayRunOver: true)
        .font(.system(size: 64, weight: .light))
        .padding()
}
