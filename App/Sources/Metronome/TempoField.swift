import SwiftUI

/// A tempo that reads as text and becomes a field when clicked, to type a
/// number of beats a minute. Return or clicking away sets it (kept within
/// `range`); Escape leaves it as it was. Never a field until clicked, so
/// Space and Return keep working on the page; a page whose keys would
/// take the field's (a sheet's Return and Escape) hears when it is one
/// through `onEditingChanged`, to set them aside.
struct TempoField: View {
    @Binding var bpm: Double
    let range: ClosedRange<Double>
    var font: Font = .body
    var onEditingChanged: (Bool) -> Void = { _ in }
    @State private var isEditing = false
    @State private var text = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        if isEditing {
            HStack(spacing: 4) {
                TextField("Tempo", text: $text)
                    .font(font.monospacedDigit())
                    .frame(minWidth: 72)
                    .fixedSize()
                    .multilineTextAlignment(.trailing)
                    .focused($isFocused)
                    .onSubmit(commit)
                    .onExitCommand { setEditing(false) }
                    .onChange(of: isFocused) { if !isFocused { commit() } }
                    // Focus once the field is on screen: AppKit won't make a
                    // field first responder while it is still being added.
                    .task {
                        try? await Task.sleep(for: .milliseconds(50))
                        isFocused = true
                    }
                    .accessibilityLabel("Tempo in beats a minute")
                Text("BPM").font(font)
            }
        } else {
            Button {
                text = "\(Int(bpm.rounded()))"
                setEditing(true)
            } label: {
                Text("\(Int(bpm.rounded())) BPM").font(font.monospacedDigit())
            }
            .buttonStyle(.plain)
            .help("Click to type a tempo")
            .accessibilityLabel("Tempo")
            .accessibilityValue("\(Int(bpm.rounded())) BPM")
            .accessibilityHint("Type a tempo")
        }
    }

    /// Sets the typed tempo, if it is a number, within the range.
    private func commit() {
        guard isEditing else { return }
        let digits = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(
            of: "BPM", with: "")
        if let typed = Double(digits.trimmingCharacters(in: .whitespaces)) {
            bpm = min(max(typed.rounded(), range.lowerBound), range.upperBound)
        }
        setEditing(false)
    }

    private func setEditing(_ editing: Bool) {
        isEditing = editing
        onEditingChanged(editing)
    }
}

#Preview("A tempo to click") {
    @Previewable @State var bpm = 96.0
    TempoField(bpm: $bpm, range: 40...220)
        .padding()
}

#Preview("The metronome's large tempo") {
    @Previewable @State var bpm = 120.0
    TempoField(bpm: $bpm, range: 40...220, font: .system(size: 32, weight: .semibold))
        .frame(minWidth: 140)
        .padding()
}
