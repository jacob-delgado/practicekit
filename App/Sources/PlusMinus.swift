import SwiftUI
import Theory

/// A number changed a step at a time: − and + buttons either side of what
/// it is now, as Key and the capos are. Plainer for a beginner than a
/// Stepper, whose small gray arrows also fail the contrast audit; every
/// stepped number in the app uses it, so they all look and work alike.
struct PlusMinus<Value: Strideable, Shown: View>: View {
    /// What the buttons say they do: "Lower Key", "Raise Key".
    let names: Names
    @Binding var value: Value
    let range: ClosedRange<Value>
    var step: Value.Stride = 1
    /// What it is now in words, which each button says as its value, so
    /// VoiceOver, on the button, hears it change as it's pressed ("85
    /// BPM"); nil where the value between them is enough.
    var valueSaid: String?
    /// What it is now, between the buttons.
    @ViewBuilder let shown: Shown

    /// The buttons' names, fewer first, and what their help says, where
    /// the name alone doesn't say by how much ("Click 5 BPM slower").
    struct Names {
        let fewer: String
        let more: String
        var fewerHelp: String?
        var moreHelp: String?
    }

    var body: some View {
        HStack(spacing: 8) {
            said(
                Button(names.fewer, systemImage: "minus") { change(by: -step) }
                    .labelStyle(.evenIcon)
                    .help(names.fewerHelp ?? "")
                    .disabled(value <= range.lowerBound))
            // LabeledContent grays its value, which beside − and + reads
            // as disabled.
            shown.foregroundStyle(.primary)
            said(
                Button(names.more, systemImage: "plus") { change(by: step) }
                    .labelStyle(.evenIcon)
                    .help(names.moreHelp ?? "")
                    .disabled(value >= range.upperBound))
        }
    }

    /// `button` saying the value as its own, where it is said.
    @ViewBuilder
    private func said(_ button: some View) -> some View {
        if let valueSaid {
            button.accessibilityValue(valueSaid)
        } else {
            button
        }
    }

    private func change(by stride: Value.Stride) {
        value = min(max(value.advanced(by: stride), range.lowerBound), range.upperBound)
    }
}

extension PlusMinus where Shown == SteppedValue {
    /// `value` within `range`, shown as `text` at least `minWidth` wide
    /// and read to VoiceOver as `title`, `spoken`; the buttons named by
    /// `names`.
    init(
        _ title: String, value: Binding<Value>, in range: ClosedRange<Value>,
        step: Value.Stride = 1, names: Names, text: String, spoken: String? = nil,
        minWidth: CGFloat = 0
    ) {
        self.names = names
        _value = value
        self.range = range
        self.step = step
        shown = SteppedValue(
            title: title, text: text, spoken: spoken ?? text, minWidth: minWidth)
    }
}

/// A stepped number as it reads between its − and +, named for VoiceOver.
struct SteppedValue: View {
    let title: String
    let text: String
    let spoken: String
    /// Room enough for its longest wording, so the + button doesn't move.
    var minWidth: CGFloat = 0

    var body: some View {
        Text(text)
            .monospacedDigit()
            .frame(minWidth: minWidth)
            .accessibilityLabel(title)
            .accessibilityValue(spoken)
    }
}

#Preview("A count, a capo at none, and a tempo field") {
    @Previewable @State var count = 3
    @Previewable @State var capo = 0
    @Previewable @State var bpm = 90.0
    Form {
        LabeledContent("Clean runs in a row") {
            PlusMinus(
                "Clean runs in a row", value: $count, in: 1...10,
                names: .init(fewer: "Fewer Clean Runs", more: "More Clean Runs"), text: "\(count)")
        }
        LabeledContent("Capo") {
            PlusMinus(
                "Capo", value: $capo, in: GuitarSetup.capoFrets,
                names: .init(fewer: "Lower Capo", more: "Raise Capo"),
                text: capo == 0 ? "None" : "Fret \(capo)", minWidth: 56)
        }
        LabeledContent("Tempo") {
            PlusMinus(
                names: .init(fewer: "Slower", more: "Faster"), value: $bpm,
                range: PlayAlongModel.bpmRange
            ) {
                TempoField(bpm: $bpm, range: PlayAlongModel.bpmRange)
            }
        }
    }
    .formStyle(.grouped)
    .frame(width: 480)
}
