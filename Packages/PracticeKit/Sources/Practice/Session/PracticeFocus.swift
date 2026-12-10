/// A song to work on: the whole of it, or one part.
public enum SongFocus: Hashable, Sendable {
    /// A part of a song: its name and where it is.
    public struct Part: Hashable, Sendable {
        /// The part's identity, its section's.
        public let id: String
        /// Its name: "Chorus".
        public let name: String
        /// Where it starts and ends in the song, in seconds.
        public let seconds: ClosedRange<Double>

        /// The part `name`, `seconds` into the song.
        public init(id: String, name: String, seconds: ClosedRange<Double>) {
            self.id = id
            self.name = name
            self.seconds = seconds
        }

        /// `parts`, in the song's order, with those of the same name
        /// numbered in that order ("Chorus 1", "Chorus 2"), so each says
        /// which it is wherever it is named.
        public static func numbered(_ parts: [Part]) -> [Part] {
            var seen: [String: Int] = [:]
            return parts.map { part in
                guard parts.count(where: { $0.name == part.name }) > 1 else { return part }
                let number = seen[part.name, default: 0] + 1
                seen[part.name] = number
                return Part(id: part.id, name: "\(part.name) \(number)", seconds: part.seconds)
            }
        }
    }

    /// The whole song at `path` in the library.
    case whole(path: String)
    /// One part of the song at `path`.
    case part(path: String, Part)

    /// The song's path in the library.
    public var path: String {
        switch self {
        case .whole(let path), .part(let path, _): path
        }
    }

    /// The part, if only one is worked on.
    public var part: Part? {
        if case .part(_, let part) = self { part } else { nil }
    }
}

/// A drill: practice on its own, with or without a song.
public enum Drill: Hashable, Sendable {
    /// Which scale.
    public enum ScaleChoice: Hashable, Sendable {
        /// The next on the person's scale path.
        case nextOnPath
        /// One they chose: "F major, position 3".
        case chosen(ScaleStep)
    }

    /// Which chord change.
    public enum ChangeChoice: Hashable, Sendable {
        /// The song's own changes, chosen in the step.
        case fromSong
        /// Two chords the person chose.
        case pair(ChordChange)
    }

    /// The kinds of drill: at most one of each in a session.
    public enum Slot: Int, Hashable, Sendable, CaseIterable, Comparable {
        case warmUp, scale, changes

        /// In the order the method plays them: warm-up, scale, changes.
        public static func < (lhs: Slot, rhs: Slot) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    /// The day's finger warm-up.
    case warmUp
    /// A scale.
    case scale(ScaleChoice)
    /// One-minute chord changes.
    case changes(ChangeChoice)

    /// Its kind.
    public var slot: Slot {
        switch self {
        case .warmUp: .warmUp
        case .scale: .scale
        case .changes: .changes
        }
    }

    /// Whether it needs a song: the song's own changes do.
    public var needsSong: Bool { self == .changes(.fromSong) }
}

/// What the person wants to work on: a song (or a part of one), drills, or
/// both. Choosing another song replaces the part with it; a drill that
/// needs the song goes when the song does.
public struct PracticeFocus: Equatable, Sendable {
    /// Why a choice couldn't be made.
    public enum Failure: Error, Equatable {
        /// The drill needs a song to work on, and there is none.
        case needsSong
    }

    /// The song, if one is chosen.
    public private(set) var song: SongFocus?
    /// The drills chosen, in their usual order: warm-up, scale, changes.
    public private(set) var drills: [Drill] = []

    /// Nothing chosen yet.
    public init() {}

    /// Whether anything is chosen.
    public var isChosen: Bool { song != nil || !drills.isEmpty }

    /// The drill in `slot`, if one is chosen.
    public func drill(_ slot: Drill.Slot) -> Drill? {
        drills.first { $0.slot == slot }
    }

    /// Works on `song`, replacing any other (and its part).
    public mutating func choose(_ song: SongFocus) {
        self.song = song
    }

    /// Works on no song; a drill that needs one goes too.
    public mutating func clearSong() {
        song = nil
        drills.removeAll(where: \.needsSong)
    }

    /// Adds `drill`, replacing any of its kind.
    public mutating func choose(_ drill: Drill) throws(Failure) {
        if drill.needsSong, song == nil { throw .needsSong }
        drills.removeAll { $0.slot == drill.slot }
        drills.append(drill)
        drills.sort { $0.slot < $1.slot }
    }

    /// Removes the drill in `slot`.
    public mutating func remove(_ slot: Drill.Slot) {
        drills.removeAll { $0.slot == slot }
    }
}
