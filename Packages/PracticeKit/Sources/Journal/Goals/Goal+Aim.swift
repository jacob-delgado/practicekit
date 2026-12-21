import PracticeVocabulary

extension Goal {
    /// What a goal aims at, and so what checks it off.
    public enum Aim: Hashable, Sendable {
        /// Words, ticked off by hand: the person's or a teacher's.
        case words(String)
        /// The method's clean runs in a row on `item`, at `target` or
        /// faster: a song's or a section's speed, a scale's or a chord
        /// change's metronome BPM.
        case tempo(TempoTarget, on: PracticeItem)
        /// `count` clean runs in a row on `item`.
        case streak(count: Int, on: PracticeItem)
        /// `minutes` of practice.
        case minutes(Int)

        /// The kind of goal it is kept as.
        public var kind: Kind {
            switch self {
            case .words: .text
            case .tempo: .tempo
            case .streak: .streak
            case .minutes: .time
            }
        }

        /// The item whose reps count toward it; nil for words or minutes.
        public var item: PracticeItem? {
            switch self {
            case .tempo(_, let item), .streak(_, let item): item
            case .words, .minutes: nil
            }
        }

        /// How it reads: its words, or what it measures with its item's
        /// name, as `name` gives it, and the method's `cleanInARow` for a
        /// tempo, a song's speed read as a BPM at the tempo `tempo` gives
        /// its item's song, or as a share of full speed while that has
        /// none. Every measured aim reads one way, wherever it came from.
        public func said(
            cleanInARow: Int, naming name: (PracticeItem) -> String,
            tempo: (PracticeItem) -> SongTempo?
        ) -> String {
            switch self {
            case .words(let words): words
            case .tempo(let target, let item):
                "\(name(item)): \(cleanInARow) clean in a row at "
                    + Self.said(target, on: tempo(item))
            case .streak(let count, let item): "\(name(item)): \(count) clean in a row"
            case .minutes(let minutes): "\(minutes) minutes of practice"
            }
        }

        /// "80 BPM", or "75% of full speed" on a song with no tempo.
        private static func said(_ target: TempoTarget, on tempo: SongTempo?) -> String {
            switch target {
            case .bpm(let bpm): return "\(bpm) BPM"
            case .speed(let speed):
                guard let bpm = tempo?.bpm(atSpeed: speed) else {
                    return "\(Int((speed * 100).rounded()))% of full speed"
                }
                return "\(bpm) BPM"
            }
        }

        /// The aim of `kind` kept as `words`, `target` and `item`; nil when
        /// they don't make one, as a row the journal didn't write.
        init?(kind: Kind, words: String?, target: KeptTarget?, item: PracticeItem?) {
            switch (kind, words, target, item) {
            case (.text, let words?, nil, nil): self = .words(words)
            case (.tempo, nil, .tempo(let target)?, let item?): self = .tempo(target, on: item)
            case (.streak, nil, .count(let count)?, let item?):
                self = .streak(count: count, on: item)
            case (.time, nil, .minutes(let minutes)?, nil): self = .minutes(minutes)
            default: return nil
            }
        }

        /// Its tempo, count or minutes; nil for words.
        var target: KeptTarget? {
            switch self {
            case .words: nil
            case .tempo(let target, _): .tempo(target)
            case .streak(let count, _): .count(count)
            case .minutes(let minutes): .minutes(minutes)
            }
        }

        /// Its words; nil for a measured aim, which keeps none.
        var words: String? {
            if case .words(let words) = self { words } else { nil }
        }

        /// Whether its tempo is of the kind its item plays: a speed on a
        /// song or section, a metronome's BPM on a scale or chord change.
        var tempoFitsItsItem: Bool {
            guard case .tempo(let target, let item) = self else { return true }
            switch (target, item) {
            case (.speed, .song), (.speed, .section), (.bpm, .scale), (.bpm, .change): return true
            default: return false
            }
        }
    }

    /// A goal's number as its columns keep it, one of them set.
    enum KeptTarget: Equatable {
        /// A tempo.
        case tempo(TempoTarget)
        /// Clean runs in a row.
        case count(Int)
        /// Minutes of practice.
        case minutes(Int)

        /// The one of `kept`, the columns' numbers, that is set; nil with
        /// none or more than one.
        init?(kept: [KeptTarget?]) {
            let set = kept.compactMap { $0 }
            guard set.count == 1, let target = set.first else { return nil }
            self = target
        }
    }
}
