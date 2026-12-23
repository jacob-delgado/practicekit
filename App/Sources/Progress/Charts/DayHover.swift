import Charts
import SwiftUI

/// Pointing at a chart with days along it picks the nearest day, for the
/// chart to mark and say its values (docs/design.md, *Progress*: hover for
/// values). Leaving the chart clears it. The values are also listed under
/// each chart, so nothing depends on a pointer.
struct DayHover: ViewModifier {
    let days: [Date]
    @Binding var selected: Date?

    func body(content: Content) -> some View {
        content.chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let location):
                            selected = nearest(to: location, in: proxy, geometry: geometry)
                        case .ended:
                            selected = nil
                        }
                    }
                    .accessibilityHidden(true)
            }
        }
    }

    private func nearest(
        to location: CGPoint, in proxy: ChartProxy, geometry: GeometryProxy
    ) -> Date? {
        guard let plot = proxy.plotFrame else { return nil }
        let x = location.x - geometry[plot].origin.x
        guard let date: Date = proxy.value(atX: x) else { return nil }
        return days.min {
            abs($0.timeIntervalSince(date)) < abs($1.timeIntervalSince(date))
        }
    }
}

extension View {
    /// Picks the day nearest the pointer into `selected`.
    func dayHover(_ days: [Date], selected: Binding<Date?>) -> some View {
        modifier(DayHover(days: days, selected: selected))
    }
}

/// The note a hovered day shows, at the top of the chart's plot.
struct HoverNote: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 4))
    }
}

#Preview("A day's tempo") {
    HoverNote(text: "Dec 3: 92 BPM")
        .padding()
}

#Preview("A day's minutes") {
    HoverNote(text: "Dec 3: 12 of 15 min planned")
        .padding()
}
