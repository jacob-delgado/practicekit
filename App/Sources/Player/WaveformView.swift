import SwiftUI

/// The song's shape, with the loop and the play position drawn over it.
/// Click to jump there; drag across a passage to loop it. Hovering shows the
/// time under the pointer, and a drag shows the passage and its times as it
/// is chosen. VoiceOver adjusts it in five-second steps.
struct WaveformView: View {
    let peaks: [Float]
    let durationSeconds: Double
    let positionSeconds: Double
    let loop: ClosedRange<Double>?
    let seek: (Double) -> Void
    let setLoop: (ClosedRange<Double>) -> Void
    /// The seconds shown when zoomed in; nil for the whole song.
    var window: ClosedRange<Double>?
    /// The lane's height at least.
    var minHeight: CGFloat = 120
    /// Drawn faint: a stem that isn't heard.
    var isFaded = false
    @State private var hoverX: CGFloat?
    @State private var dragging: ClosedRange<Double>?

    var body: some View {
        GeometryReader { geometry in
            Canvas { context, size in
                drawLoop(in: &context, size: size)
                drawPeaks(in: &context, size: size)
                drawPlayhead(in: &context, size: size)
                drawPointer(in: &context, size: size)
            }
            .contentShape(Rectangle())
            .gesture(drag(width: geometry.size.width))
            .onContinuousHover { phase in
                switch phase {
                case .active(let point): hoverX = point.x
                case .ended: hoverX = nil
                }
            }
            .overlay(alignment: .topLeading) {
                pointerLabel(width: geometry.size.width)
            }
        }
        .frame(minHeight: minHeight)
        // To VoiceOver the waveform is a slider over the song's length, so it
        // gets the standard role and adjust gestures. No `step`: SwiftUI traps
        // when a step exceeds the range, which a short song would hit.
        .accessibilityRepresentation {
            Slider(
                value: Binding(get: { positionSeconds }, set: { seek($0) }),
                in: 0...max(durationSeconds, 1)
            ) { Text("Song position") }
            .accessibilityValue("\(Self.clock(positionSeconds)) of \(Self.clock(durationSeconds))")
        }
    }

    /// "0:04.5": to the tenth, for loop edges moved a beat at a time.
    static func preciseClock(_ seconds: Double) -> String {
        let tenths = Int((seconds * 10).rounded())
        return "\(tenths / 600):" + String(format: "%02d.%d", tenths / 10 % 60, tenths % 10)
    }

    static func clock(_ seconds: Double) -> String {
        let whole = Int(seconds.rounded(.down))
        return "\(whole / 60):" + String(format: "%02d", whole % 60)
    }

    /// The seconds shown: the zoom window, or the whole song.
    private var shown: ClosedRange<Double> { window ?? 0...max(durationSeconds, 0) }

    private func seconds(atX x: CGFloat, width: CGFloat) -> Double {
        guard width > 0 else { return 0 }
        let span = shown.upperBound - shown.lowerBound
        return shown.lowerBound + min(max(0, Double(x / width)), 1) * span
    }

    /// The time under the pointer, or the passage being dragged across.
    @ViewBuilder
    private func pointerLabel(width: CGFloat) -> some View {
        let text: String? =
            if let dragging {
                "\(Self.clock(dragging.lowerBound))–\(Self.clock(dragging.upperBound))"
            } else {
                hoverX.map { Self.clock(seconds(atX: $0, width: width)) }
            }
        if let text,
            let anchor = dragging.map({ x($0.lowerBound, CGSize(width: width, height: 0)) })
                ?? hoverX
        {
            Text(text)
                .font(.caption.monospacedDigit())
                .padding(.horizontal, 4)
                .background(.background.opacity(0.85), in: .rect(cornerRadius: 4))
                .offset(x: min(max(anchor + 4, 0), max(width - 90, 0)), y: 2)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private func drawPointer(in context: inout GraphicsContext, size: CGSize) {
        if let dragging {
            let rect = CGRect(
                x: x(dragging.lowerBound, size), y: 0,
                width: x(dragging.upperBound, size) - x(dragging.lowerBound, size),
                height: size.height)
            context.fill(Path(rect), with: .color(.accentColor.opacity(0.3)))
        } else if let hoverX {
            var line = Path()
            line.move(to: CGPoint(x: hoverX, y: 0))
            line.addLine(to: CGPoint(x: hoverX, y: size.height))
            context.stroke(line, with: .color(.secondary), lineWidth: 1)
        }
    }

    private func drag(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard abs(value.translation.width) >= 4 else { return }
                let start = seconds(atX: value.startLocation.x, width: width)
                let end = seconds(atX: value.location.x, width: width)
                dragging = min(start, end)...max(start, end)
            }
            .onEnded { value in
                dragging = nil
                let start = seconds(atX: value.startLocation.x, width: width)
                let end = seconds(atX: value.location.x, width: width)
                if abs(value.translation.width) < 4 {
                    seek(end)
                } else {
                    setLoop(min(start, end)...max(start, end))
                    seek(min(start, end))
                }
            }
    }

    private func x(_ seconds: Double, _ size: CGSize) -> CGFloat {
        let span = shown.upperBound - shown.lowerBound
        return span > 0 ? CGFloat((seconds - shown.lowerBound) / span) * size.width : 0
    }

    private func drawLoop(in context: inout GraphicsContext, size: CGSize) {
        guard let loop else { return }
        let rect = CGRect(
            x: x(loop.lowerBound, size), y: 0,
            width: x(loop.upperBound, size) - x(loop.lowerBound, size), height: size.height)
        context.fill(Path(rect), with: .color(.accentColor.opacity(0.18)))
    }

    /// The peaks in the window, folded to about one bar per two points.
    private func visiblePeaks(width: CGFloat) -> [Float] {
        guard !peaks.isEmpty, durationSeconds > 0 else { return [] }
        let first = Int(shown.lowerBound / durationSeconds * Double(peaks.count))
        let last = Int((shown.upperBound / durationSeconds * Double(peaks.count)).rounded(.up))
        let slice = Array(peaks[max(0, first)..<min(peaks.count, max(last, first + 1))])
        let bars = max(1, Int(width / 2))
        guard slice.count > bars else { return slice }
        return (0..<bars).map { bar in
            let from = bar * slice.count / bars
            let to = max(from + 1, (bar + 1) * slice.count / bars)
            return slice[from..<min(to, slice.count)].max() ?? 0
        }
    }

    private func drawPeaks(in context: inout GraphicsContext, size: CGSize) {
        let peaks = visiblePeaks(width: size.width)
        guard !peaks.isEmpty else { return }
        let barWidth = size.width / CGFloat(peaks.count)
        var path = Path()
        for (index, peak) in peaks.enumerated() {
            let height = max(1, CGFloat(min(peak, 1)) * size.height)
            path.addRect(
                CGRect(
                    x: CGFloat(index) * barWidth, y: (size.height - height) / 2,
                    width: max(1, barWidth - 1), height: height))
        }
        context.fill(path, with: .color(.secondary.opacity(isFaded ? 0.3 : 1)))
    }

    private func drawPlayhead(in context: inout GraphicsContext, size: CGSize) {
        let position = x(positionSeconds, size)
        context.fill(
            Path(CGRect(x: position - 1, y: 0, width: 2, height: size.height)),
            with: .color(.accentColor))
    }
}
