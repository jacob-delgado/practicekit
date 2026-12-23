import SwiftUI

/// A step's time left. Past its plan it keeps counting, below zero and in
/// red ("−0:05"); the minus sign and VoiceOver's "over" say so without
/// relying on the color. A step the coach asks to finish past its time
/// (`mayRunOver`) isn't red: running over is what it asks.
struct StepCountdown: View {
    let remaining: Double
    var mayRunOver = false

    var body: some View {
        let isOver = remaining < 0
        Text(text)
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
    var text: String {
        (remaining < 0 ? "−" : "") + StepsPanel.clock(abs(remaining))
    }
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
