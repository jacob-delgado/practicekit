import Foundation

/// The stretch of the path the scale step shows beside a scale being
/// learned (docs/design.md, *Guided step views*): the scale before it,
/// it, and the three after, so the person sees where it sits and what
/// comes next.
extension ScalePath {
    /// One scale on the stretch, and where the person is with it.
    public struct Row: Equatable, Sendable {
        /// Where the person is with a scale on the stretch.
        public enum Status: Equatable, Sendable {
            /// Passed, on that day.
            case passed(Date)
            /// The scale being learned.
            case now
            /// The next to learn after it.
            case next
            /// Not passed, and not the next: further on, or skipped.
            case notYet
        }

        /// The scale.
        public let step: ScaleStep
        /// Where the person is with it.
        public let status: Status

        /// `step`, where the person is with it.
        public init(step: ScaleStep, status: Status) {
            self.step = step
            self.status = status
        }
    }

    /// `step`'s stretch of `path`, as `histories` have the person on it:
    /// the scale before it, it, and the three after; none for a scale off
    /// the path.
    public static func stretch(
        around step: ScaleStep, histories: [ScaleHistory], path: [ScaleStep] = beginner
    ) -> [Row] {
        guard let index = path.firstIndex(of: step) else { return [] }
        let passed = Dictionary(
            histories.compactMap { history in history.passedAt.map { (history.scaleID, $0) } },
            uniquingKeysWith: max)
        let shown = path[max(index - 1, 0)...min(index + 3, path.count - 1)]
        let next = path[(index + 1)...].first { passed[$0.id] == nil }
        return shown.map { scale in
            let status: Row.Status =
                if let date = passed[scale.id] {
                    .passed(date)
                } else if scale == step {
                    .now
                } else {
                    scale == next ? .next : .notYet
                }
            return Row(step: scale, status: status)
        }
    }
}
