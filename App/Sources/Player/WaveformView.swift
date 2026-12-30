import AudioEngine
import SwiftUI

/// The song's shape, with the loop and the play position drawn over it.
/// Click to jump there; drag across a passage to loop it. Hovering shows the
/// time under the pointer, and a drag shows the passage and its times as it
/// is chosen. VoiceOver adjusts it in five-second steps.
struct WaveformView: View {
    let peaks: [Float]
    let durationSeconds: Double
    /// Where the play position is drawn, and what VoiceOver hears of it.
    let playhead: WaveformPlayhead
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
            // The shape, drawn again only as it changes; the playhead
            // over it in a view of its own, which a song playing moves;
            // the pointer over both.
            Canvas { context, size in
                #if DEBUG
                    UITestBodyRuns.count(.peaks)
                #endif
                drawLoop(in: &context, size: size)
                drawPeaks(in: context, size: size)
            }
            .overlay { PlayheadLine(playhead: playhead, shown: shown) }
            .overlay {
                Canvas { context, size in drawPointer(in: &context, size: size) }
                    .allowsHitTesting(false)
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
        // gets the standard role and adjust gestures.
        .accessibilityRepresentation {
            PositionSlider(place: playhead.place, durationSeconds: durationSeconds, seek: seek)
        }
    }

    /// "0:04.5": to the tenth, for loop edges moved a beat at a time.
    static func preciseClock(_ seconds: Double) -> String {
        let tenths = Int((max(seconds, 0) * 10).rounded())
        return Duration.milliseconds(tenths * 100).formatted(
            .time(pattern: .minuteSecond(padMinuteToLength: 1, fractionalSecondsLength: 1)))
    }

    /// "32 seconds", "1 minute, 4.5 seconds": a time to the tenth as
    /// VoiceOver should say it, where it reads "0:04.5" out mark by mark.
    static func spokenTime(_ seconds: Double) -> String {
        let tenths = Int((max(seconds, 0) * 10).rounded())
        return Duration.milliseconds(tenths * 100).formatted(
            .units(
                allowed: [.minutes, .seconds], width: .wide, zeroValueUnits: .hide,
                fractionalPart: tenths.isMultiple(of: 10) ? .hide : .show(length: 1)))
    }

    /// "1:02": the whole seconds played, as a player's clock counts them.
    static func clock(_ seconds: Double) -> String {
        Duration.seconds(Int(max(seconds, 0).rounded(.down))).formatted(
            .time(pattern: .minuteSecond))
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
        Self.x(seconds, in: shown, width: size.width)
    }

    /// Where `seconds` falls across `width` points showing `shown`.
    fileprivate static func x(
        _ seconds: Double, in shown: ClosedRange<Double>, width: CGFloat
    ) -> CGFloat {
        let span = shown.upperBound - shown.lowerBound
        return span > 0 ? CGFloat((seconds - shown.lowerBound) / span) * width : 0
    }

    private func drawLoop(in context: inout GraphicsContext, size: CGSize) {
        guard let loop else { return }
        let rect = CGRect(
            x: x(loop.lowerBound, size), y: 0,
            width: x(loop.upperBound, size) - x(loop.lowerBound, size), height: size.height)
        context.fill(Path(rect), with: .color(.accentColor.opacity(0.18)))
    }

    /// The peaks in the window, folded to about one bar per two points:
    /// each bar's first bucket, and how many buckets a bar folds. A bar
    /// always folds the same buckets, wherever the window starts, so a
    /// zoomed waveform keeps its shape as it scrolls instead of flickering.
    private func bars(width: CGFloat) -> (starts: StrideTo<Int>, group: Int) {
        let span = shown.upperBound - shown.lowerBound
        guard !peaks.isEmpty, durationSeconds > 0, span > 0 else {
            return (stride(from: 0, to: 0, by: 1), 1)
        }
        let bucketsShown = span / durationSeconds * Double(peaks.count)
        let group = max(1, Int((bucketsShown / Double(max(1, Int(width / 2)))).rounded(.up)))
        let first = Int(shown.lowerBound / durationSeconds * Double(peaks.count)) / group * group
        let end = min(
            peaks.count,
            Int((shown.upperBound / durationSeconds * Double(peaks.count)).rounded(.up)))
        return (stride(from: first, to: end, by: group), group)
    }

    private func drawPeaks(in context: GraphicsContext, size: CGSize) {
        let (starts, group) = bars(width: size.width)
        guard !peaks.isEmpty else { return }
        let bucketSeconds = durationSeconds / Double(peaks.count)
        let barWidth = x(Double(group) * bucketSeconds + shown.lowerBound, size)
        // The first bar can start left of the window.
        var inside = context
        inside.clip(to: Path(CGRect(origin: .zero, size: size)))
        var path = Path()
        for start in starts {
            let peak = peaks[start..<min(start + group, peaks.count)].max() ?? 0
            let height = max(1, CGFloat(min(peak, 1)) * size.height)
            path.addRect(
                CGRect(
                    x: x(Double(start) * bucketSeconds, size), y: (size.height - height) / 2,
                    width: max(1, barWidth - 1), height: height))
        }
        inside.fill(path, with: .color(.secondary.opacity(isFaded ? 0.3 : 1)))
    }
}

/// Where a waveform draws the play position, and the whole seconds
/// VoiceOver hears of it.
struct WaveformPlayhead {
    /// The play position, read in the playhead's own body, so a position
    /// read from the model moves the playhead alone.
    let seconds: () -> Double
    /// The whole seconds played, which VoiceOver hears.
    let place: SongPlace

    /// A playhead that stands at `seconds`, for a preview.
    @MainActor static func standing(at seconds: Double) -> WaveformPlayhead {
        let place = SongPlace()
        place.move(to: seconds)
        return WaveformPlayhead(seconds: { seconds }, place: place)
    }
}

/// The playhead alone: a two-point line moved over the shape, not drawn
/// again, so a song playing moves one layer and the window draws nothing
/// new. In the label color, not the accent, which the person picks: a
/// yellow line all but vanished on the window. Rounded to the display's
/// pixels, a line that moves less than a pixel at a time steps a pixel
/// at a time, its edges steady.
private struct PlayheadLine: View {
    let playhead: WaveformPlayhead
    let shown: ClosedRange<Double>
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let seconds = playhead.seconds()
        GeometryReader { geometry in
            let position = WaveformView.x(seconds, in: shown, width: geometry.size.width)
            // On a point of the window's ground either side, so it stands
            // off the bars it crosses as well as the window: on a bar the
            // line was 2.1:1 dark and 3.8:1 light; on its ground it is
            // 12.3:1 dark and 14.9:1 light, the ground 5.9:1 and 4.0:1
            // off the bars (the "Whole song" preview's renders).
            Color.primary
                .frame(width: 2)
                .padding(.horizontal, 1)
                .background(.background)
                .frame(height: geometry.size.height)
                .offset(x: (position * displayScale).rounded() / displayScale - 2)
        }
        .clipped()
        .allowsHitTesting(false)
    }
}

/// The waveform to VoiceOver: a slider over the song's length at the
/// whole seconds played, so it changes once a second, not with every
/// move of the playhead. Its adjust seeks five seconds either way, about
/// two bars at 120 bpm, finer than a section, which ⌥⌘← and ⌥⌘→ jump. An
/// action rather than a `step`: SwiftUI traps when a step exceeds the
/// range, which a short song would hit, and with neither a press moved a
/// tenth of the song, a minute of a ten-minute one.
private struct PositionSlider: View {
    let place: SongPlace
    let durationSeconds: Double
    let seek: (Double) -> Void

    /// What one adjust moves, in seconds.
    private static let step = 5.0

    var body: some View {
        let seconds = Double(place.wholeSeconds)
        Slider(
            value: Binding(get: { seconds }, set: { seek($0) }),
            in: 0...max(durationSeconds, 1)
        ) { Text("Song position") }
        .accessibilityValue(
            "\(WaveformView.clock(seconds)) of \(WaveformView.clock(durationSeconds))"
        )
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: seek(min(seconds + Self.step, max(durationSeconds, 0)))
            case .decrement: seek(max(seconds - Self.step, 0))
            @unknown default: break
            }
        }
    }
}

#Preview("Whole song") {
    WaveformView(
        peaks: PlayerModel.previewStemPeaks[.other] ?? [],
        durationSeconds: PlayerModel.previewSeconds, playhead: .standing(at: 30), loop: nil,
        seek: { _ in }, setLoop: { _ in }
    )
    .frame(width: 720)
    .padding()
}

/// The times along a zoomed waveform, so where in the song it shows reads
/// without hovering: a tick and a time every few seconds, as many as fit.
/// VoiceOver has the position from the waveform's slider.
struct TimeRuler: View {
    let window: ClosedRange<Double>

    var body: some View {
        Canvas { context, size in
            let span = window.upperBound - window.lowerBound
            guard span > 0, size.width > 0 else { return }
            let step = Self.step(span: span, width: size.width)
            var tick = (window.lowerBound / step).rounded(.up) * step
            while tick <= window.upperBound {
                let x = CGFloat((tick - window.lowerBound) / span) * size.width
                context.fill(
                    Path(CGRect(x: x - 0.5, y: size.height - 4, width: 1, height: 4)),
                    with: .color(.secondary))
                let time = context.resolve(
                    Text(WaveformView.clock(tick)).font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary))
                // Over its tick, or slid inside at either end rather than cut.
                let half = time.measure(in: size).width / 2
                let center = min(max(x, half), size.width - half)
                context.draw(time, at: CGPoint(x: center, y: 0), anchor: .top)
                tick += step
            }
        }
        .frame(height: 18)
        .accessibilityHidden(true)
    }

    /// Seconds between times: the fewest that leave each time 60 points.
    static func step(span: Double, width: CGFloat) -> Double {
        let fits = max(Double(width / 60), 1)
        return [1, 2, 5, 10, 15, 30, 60, 120].first { span / $0 <= fits } ?? 300
    }
}

#Preview("A loop, zoomed in 4×, with its times") {
    VStack(spacing: 2) {
        TimeRuler(window: 40...91)
        WaveformView(
            peaks: PlayerModel.previewStemPeaks[.other] ?? [],
            durationSeconds: PlayerModel.previewSeconds, playhead: .standing(at: 52),
            loop: 48...80,
            seek: { _ in }, setLoop: { _ in }, window: 40...91
        )
    }
    .frame(width: 720)
    .padding()
}

#Preview("A loop, zoomed in 4×") {
    WaveformView(
        peaks: PlayerModel.previewStemPeaks[.other] ?? [],
        durationSeconds: PlayerModel.previewSeconds, playhead: .standing(at: 52),
        loop: 48...80,
        seek: { _ in }, setLoop: { _ in }, window: 40...91
    )
    .frame(width: 720)
    .padding()
}

#Preview("A stem not heard") {
    WaveformView(
        peaks: PlayerModel.previewStemPeaks[.vocals] ?? [],
        durationSeconds: PlayerModel.previewSeconds, playhead: .standing(at: 30), loop: nil,
        seek: { _ in }, setLoop: { _ in }, minHeight: 44, isFaded: true
    )
    .frame(width: 720)
    .padding()
}

#Preview("Nothing to draw") {
    WaveformView(
        peaks: [], durationSeconds: 0, playhead: .standing(at: 0), loop: nil, seek: { _ in },
        setLoop: { _ in }
    )
    .frame(width: 720)
    .padding()
}
