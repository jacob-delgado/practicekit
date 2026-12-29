import Journal
import SwiftUI

/// A knob from 0 (fully left, off) to 10, as on an amp (docs/design.md,
/// *Play*). Turn it by dragging around it (the angle is absolute), by
/// scrolling, or from the keyboard once Tab reaches it, which with Full
/// Keyboard Access it does, as a system slider: arrows ±0.5, Page Up and
/// Down ±2, Home and End. Its value shows under its name, as a number a teacher can
/// read out ("Drive on 6"). To VoiceOver it is a slider. With Sliders
/// chosen it is drawn as one.
struct Knob: View {
    let label: String
    @Binding var value: Double
    var size: CGFloat = 44
    /// The person practicing's preferences; a preview without them shows
    /// the defaults.
    @Environment(PreferencesModel.self) private var preferences: PreferencesModel?
    /// Drawn as a slider, as the person practicing chose on Play.
    private var asSlider: Bool { preferences?.rigControlsAsSliders ?? false }
    @FocusState private var isFocused: Bool

    var body: some View {
        if asSlider {
            VStack(spacing: 2) {
                Slider(value: $value, in: 0...10, step: 0.5) { Text(label) }
                    .labelsHidden()
                    .frame(width: size * 1.6)
                Text(label).font(.caption2)
                reading.accessibilityHidden(true)
            }
            .accessibilityElement(children: .contain)
        } else {
            VStack(spacing: 3) {
                dial
                Text(label).font(.caption2.weight(.medium))
                reading
            }
            .accessibilityRepresentation {
                Slider(value: $value, in: 0...10, step: 0.5) { Text(label) }
            }
        }
    }

    /// "6" or "6.5": the slider says it to VoiceOver.
    private var reading: some View {
        Text(value, format: .number.precision(.fractionLength(0...1)))
            .font(.caption2.monospacedDigit())
    }

    private var dial: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color(white: 0.32), Color(white: 0.12)], center: .topLeading,
                        startRadius: 2,
                        endRadius: size)
                )
                .shadow(color: .black.opacity(0.4), radius: 2, y: 1)
            Capsule()
                .fill(.white)
                .frame(width: 2.5, height: size * 0.32)
                .offset(y: -size * 0.24)
                .rotationEffect(.degrees(-135 + value * 27))
            if isFocused {
                Circle().strokeBorder(Color.accentColor, lineWidth: 2)
            }
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0).onChanged { drag in
                let center = CGPoint(x: size / 2, y: size / 2)
                var degrees =
                    atan2(drag.location.x - center.x, center.y - drag.location.y) * 180 / .pi
                degrees = min(max(degrees, -135), 135)
                value = ((degrees + 135) / 27 * 2).rounded() / 2
            }
        )
        .onScrollWheel { delta in set(value + delta * 0.1) }
        // As the Mac's own sliders: focused by Tab only with Full Keyboard
        // Access on, so none takes focus as Play opens.
        .focusable(interactions: .activate)
        .focused($isFocused)
        .onKeyPress(keys: Self.keys, action: turn)
    }

    private static let keys: Set<KeyEquivalent> = [
        .upArrow, .rightArrow, .downArrow, .leftArrow, .pageUp, .pageDown, .home, .end,
    ]

    /// Arrows ±0.5, Page Up and Down ±2, Home to 0, End to 10.
    private func turn(_ press: KeyPress) -> KeyPress.Result {
        switch press.key {
        case .upArrow, .rightArrow: set(value + 0.5)
        case .downArrow, .leftArrow: set(value - 0.5)
        case .pageUp: set(value + 2)
        case .pageDown: set(value - 2)
        case .home: set(0)
        default: set(10)
        }
        return .handled
    }

    private func set(_ new: Double) {
        value = min(max((new * 2).rounded() / 2, 0), 10)
    }
}

extension View {
    /// Calls `action` with each scroll's vertical movement, in points.
    fileprivate func onScrollWheel(_ action: @escaping (Double) -> Void) -> some View {
        onContinuousHover { _ in }  // keeps the view hit-testable for scrolling
            .background(ScrollWheelCatcher(action: action))
    }
}

/// Catches scroll-wheel events over a SwiftUI view.
private struct ScrollWheelCatcher: NSViewRepresentable {
    let action: (Double) -> Void

    func makeNSView(context: Context) -> NSView { CatcherView(action: action) }
    func updateNSView(_ view: NSView, context: Context) { (view as? CatcherView)?.action = action }

    private final class CatcherView: NSView {
        var action: (Double) -> Void
        init(action: @escaping (Double) -> Void) {
            self.action = action
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        override func scrollWheel(with event: NSEvent) {
            action(Double(event.scrollingDeltaY))
        }
    }
}

#Preview("An amp knob at 6.5") {
    @Previewable @State var value = 6.5
    Knob(label: "Gain", value: $value)
        .padding()
}

#Preview("Off, fully left") {
    @Previewable @State var value = 0.0
    Knob(label: "Treble", value: $value)
        .padding()
}

#Preview("A pedal's small knob, turned up full") {
    @Previewable @State var value = 10.0
    Knob(label: "Guitar Volume", value: $value, size: 34)
        .padding()
}
