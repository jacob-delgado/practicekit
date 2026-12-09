import AppKit
import SwiftUI

/// A tempo that reads as text and becomes a field when clicked, to type a
/// number of beats a minute ("120", "120 bpm"). Return or clicking away
/// sets it. A number outside `range` is refused with a beep and the field
/// stays open, as a Mac number field does, and Escape leaves the tempo as
/// it was. Never a field until clicked, so Space and Return keep working
/// on the page; a page whose keys would take the field's hears how the
/// typing goes through `onEdit`, to set its keys aside and to follow the
/// tempo as it is typed.
struct TempoField: View {
    @Binding var bpm: Double?
    let range: ClosedRange<Double>
    var font: Font = .body
    var look = Look.plain
    var onEdit: (Edit) -> Void = { _ in }
    @State private var isEditing = false
    @State private var text = ""
    @FocusState private var isFocused: Bool

    /// How the tempo looks before it is clicked.
    enum Look {
        /// As text: a large tempo, plainly the thing to change.
        case plain
        /// As a field, where among other rows it would read as a label.
        case field
    }

    /// How the typing goes.
    enum Edit: Equatable {
        /// The field opened.
        case began
        /// The text now reads as this number; nil when it is none.
        case typed(Double?)
        /// Return was pressed on this number, outside the range, or on
        /// something that isn't a number (nil); the field stays open.
        case refused(Double?)
        /// Return set the tempo typed and closed the field: a page whose
        /// Return does something with the tempo (Use) does it then, as an
        /// open field takes Return before the page's default button.
        case submitted
        /// The field closed, the tempo set as typed or chosen another way.
        case ended
        /// The field closed with the tempo as it was before.
        case cancelled
    }

    /// A tempo there always is: `bpm` within `range`.
    init(
        bpm: Binding<Double>, range: ClosedRange<Double>, font: Font = .body,
        look: Look = .plain, onEdit: @escaping (Edit) -> Void = { _ in }
    ) {
        self.init(optional: Binding(bpm), range: range, font: font, look: look, onEdit: onEdit)
    }

    /// A tempo there may not be yet: nil shows "Type BPM".
    init(
        optional bpm: Binding<Double?>, range: ClosedRange<Double>, font: Font = .body,
        look: Look = .plain, onEdit: @escaping (Edit) -> Void = { _ in }
    ) {
        _bpm = bpm
        self.range = range
        self.font = font
        self.look = look
        self.onEdit = onEdit
    }

    var body: some View {
        if isEditing { field } else { button }
    }

    private var field: some View {
        HStack(spacing: 4) {
            TextField("Tempo", text: $text)
                .font(font.monospacedDigit())
                .frame(minWidth: 72)
                .fixedSize()
                .multilineTextAlignment(.trailing)
                .focused($isFocused)
                .onSubmit(commit)
                .onExitCommand { close(.cancelled) }
                .onChange(of: isFocused) { if !isFocused { finish() } }
                .onChange(of: text) { onEdit(.typed(Self.number(in: text))) }
                // Focus once the field is on screen: AppKit won't make a
                // field first responder while it is still being added.
                .task {
                    try? await Task.sleep(for: .milliseconds(50))
                    isFocused = true
                }
                .accessibilityLabel("Tempo in beats a minute")
            Text("BPM").font(font)
        }
        // Chosen some other way while typing (a radio button, − or +): the
        // typing gives way to it.
        .onChange(of: bpm) {
            if bpm != Self.number(in: text)?.rounded() { close(.ended) }
        }
    }

    private var button: some View {
        Button {
            text = bpm.map { "\(Int($0.rounded()))" } ?? ""
            isEditing = true
            onEdit(.began)
        } label: {
            Text(bpm.map { "\(Int($0.rounded())) BPM" } ?? "Type BPM")
                .font(font.monospacedDigit())
                .modifier(FieldLook(isOn: look == .field))
        }
        .buttonStyle(.plain)
        .help("Click to type a tempo")
        .accessibilityLabel("Tempo")
        .accessibilityValue(bpm.map { "\(Int($0.rounded())) BPM" } ?? "None")
        .accessibilityHint("Type a tempo")
    }

    /// Return: sets the tempo typed, or refuses one outside the range.
    private func commit() {
        guard isEditing else { return }
        guard let typed = Self.number(in: text)?.rounded(), range.contains(typed) else {
            NSSound.beep()
            onEdit(.refused(Self.number(in: text)))
            return
        }
        bpm = typed
        close(.submitted)
    }

    /// Clicking away: sets the tempo typed, or leaves it as it was when
    /// what was typed can't be one.
    private func finish() {
        guard isEditing else { return }
        guard let typed = Self.number(in: text)?.rounded(), range.contains(typed) else {
            close(.cancelled)
            return
        }
        bpm = typed
        close(.ended)
    }

    private func close(_ edit: Edit) {
        guard isEditing else { return }
        isEditing = false
        onEdit(edit)
    }

    /// The number in `text`, with or without "BPM" in any case.
    static func number(in text: String) -> Double? {
        Double(text.replacing(/bpm/.ignoresCase(), with: "").trimmingCharacters(in: .whitespaces))
    }
}

/// A field's box around a value that opens one when clicked.
private struct FieldLook: ViewModifier {
    let isOn: Bool

    func body(content: Content) -> some View {
        if isOn {
            content
                .frame(minWidth: 72, alignment: .trailing)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(Color(nsColor: .textBackgroundColor), in: .rect(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.separator))
        } else {
            content
        }
    }
}

#Preview("A tempo to click") {
    @Previewable @State var bpm = 96.0
    TempoField(bpm: $bpm, range: 40...220)
        .padding()
}

#Preview("Among other rows, drawn as a field") {
    @Previewable @State var bpm: Double? = 92
    TempoField(optional: $bpm, range: 40...240, look: .field)
        .padding()
}

#Preview("No tempo yet") {
    @Previewable @State var bpm: Double?
    TempoField(optional: $bpm, range: 40...240, look: .field)
        .padding()
}

#Preview("The metronome's large tempo") {
    @Previewable @State var bpm = 120.0
    TempoField(bpm: $bpm, range: 40...220, font: .system(size: 32, weight: .semibold))
        .frame(minWidth: 140)
        .padding()
}
