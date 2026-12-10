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

    /// The stretch shown: its rows, and where the scale being learned is
    /// on the path, "scale 2 of 16".
    public struct Stretch: Equatable, Sendable {
        /// The scale before the one learned, it, and the three after.
        public let rows: [Row]
        /// The scale learned's place on the path, from 1.
        public let number: Int
        /// How many scales the path has.
        public let count: Int

        /// `rows`, around scale `number` of `count`.
        public init(rows: [Row], number: Int, count: Int) {
            self.rows = rows
            self.number = number
            self.count = count
        }
    }

    /// `step`'s stretch of `path`, as `histories` have the person on it:
    /// the scale before it, it, and the three after; nil for a scale off
    /// the path.
    public static func stretch(
        around step: ScaleStep, histories: [ScaleHistory], path: [ScaleStep] = beginner
    ) -> Stretch? {
        guard let index = path.firstIndex(of: step) else { return nil }
        let passed = ScaleHistory.passedDays(in: histories)
        let shown = path[max(index - 1, 0)...min(index + 3, path.count - 1)]
        let next = path[(index + 1)...].first { passed[$0.id] == nil }
        let rows = shown.map { scale in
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
        return Stretch(rows: rows, number: index + 1, count: path.count)
    }
}
