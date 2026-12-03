import SwiftUI

/// The song's shape, with the loop and the play position drawn over it.
/// Click to jump there; drag across a passage to loop it. VoiceOver adjusts it
/// in five-second steps.
struct WaveformView: View {
    let peaks: [Float]
    let durationSeconds: Double
    let positionSeconds: Double
    let loop: ClosedRange<Double>?
    let seek: (Double) -> Void
    let setLoop: (ClosedRange<Double>) -> Void

    var body: some View {
        GeometryReader { geometry in
            Canvas { context, size in
                drawLoop(in: &context, size: size)
                drawPeaks(in: &context, size: size)
                drawPlayhead(in: &context, size: size)
            }
            .contentShape(Rectangle())
            .gesture(drag(width: geometry.size.width))
        }
        .frame(minHeight: 120)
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

    static func clock(_ seconds: Double) -> String {
        let whole = Int(seconds.rounded(.down))
        return "\(whole / 60):" + String(format: "%02d", whole % 60)
    }

    private func seconds(atX x: CGFloat, width: CGFloat) -> Double {
        guard width > 0 else { return 0 }
        return min(max(0, Double(x / width)), 1) * durationSeconds
    }

    private func drag(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onEnded { value in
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
        durationSeconds > 0 ? CGFloat(seconds / durationSeconds) * size.width : 0
    }

    private func drawLoop(in context: inout GraphicsContext, size: CGSize) {
        guard let loop else { return }
        let rect = CGRect(
            x: x(loop.lowerBound, size), y: 0,
            width: x(loop.upperBound, size) - x(loop.lowerBound, size), height: size.height)
        context.fill(Path(rect), with: .color(.accentColor.opacity(0.18)))
    }

    private func drawPeaks(in context: inout GraphicsContext, size: CGSize) {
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
        context.fill(path, with: .color(.secondary))
    }

    private func drawPlayhead(in context: inout GraphicsContext, size: CGSize) {
        let position = x(positionSeconds, size)
        context.fill(
            Path(CGRect(x: position - 1, y: 0, width: 2, height: size.height)),
            with: .color(.accentColor))
    }
}
