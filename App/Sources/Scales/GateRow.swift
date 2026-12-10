import Practice
import SwiftUI

/// One part of the gate: what to play, and how far the coach has counted.
struct GateRow: View {
    enum State: Equatable {
        /// Passed, on that day if the journal kept it.
        case passed(on: Date?)
        /// Being played: `clean` in a row of the `of` that pass it.
        case now(clean: Int, of: Int)
        case next
    }

    let title: String
    let state: State

    var body: some View {
        HStack {
            Image(systemName: isPassed ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(isPassed ? .green : .secondary)
                .accessibilityHidden(true)
            Text(title)
            Spacer()
            switch state {
            case .passed(let day): Text(Self.passed(on: day))
            case .now(let clean, let target):
                Text(GateCoach.count(clean: clean, of: target)).monospacedDigit()
            case .next: EmptyView()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        // A row whose children are ignored has no role of its own, which
        // the audit refuses; it reads as the text it is.
        .accessibilityAddTraits(.isStaticText)
    }

    private var label: String {
        switch state {
        case .passed(let day): "\(Self.passed(on: day)): \(title)."
        case .now(let clean, let target):
            "Now: \(title). \(GateCoach.count(clean: clean, of: target))."
        case .next: "Next: \(title)."
        }
    }

    private var isPassed: Bool {
        if case .passed = state { true } else { false }
    }

    /// "Passed today", "Passed Dec 1", or "Passed" before the journal kept when.
    private static func passed(on day: Date?) -> String {
        day.map { "Passed \(ScalePathCard.day($0))" } ?? "Passed"
    }
}

#Preview("A gate part by part") {
    VStack(alignment: .leading, spacing: 8) {
        GateRow(title: "Up and down, one note per click at 80 BPM", state: .passed(on: .now))
        GateRow(
            title: "Up and down, two notes per click at 60 BPM", state: .now(clean: 3, of: 5))
        GateRow(title: "Last run with your eyes closed, relaxed and even", state: .next)
    }
    .padding()
    .frame(width: 652)
}
