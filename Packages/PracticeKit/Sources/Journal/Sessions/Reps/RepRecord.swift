import Foundation
import SwiftData

/// One try at an item: clean or not, whether it was the cold run, and how
/// it was played: at what tempo, with the song's guitar part heard or
/// not, in which key, over what of the song, and whether it was a run
/// once more after a review's run through.
@Model
public final class RepRecord {
    /// The identity.
    public internal(set) var id = UUID()
    /// The step it was played in.
    public internal(set) var step: SessionStep
    /// Whether it was clean.
    public internal(set) var isClean = false
    /// Whether it was the first, unwarmed try.
    public internal(set) var isColdRun = false
    /// The tempo it was played at, if known.
    public internal(set) var tempoBPM: Int?
    /// When it was played.
    public internal(set) var playedAt = Date.now
    /// Whether it was played with the song's guitar part left out and the
    /// band heard, so the person played the part themselves.
    public internal(set) var isGuitarOff = false
    /// How far Key moved the song from the key it was recorded in, in
    /// semitones, up when positive: a run a half step up isn't the song
    /// in the band's key.
    public internal(set) var keyShiftSemitones = 0
    /// What it covered of its song, as ``RepCoverage/Kind`` raw value;
    /// nil for a rep that didn't say, in a step that plays no song or
    /// another than its session's, which covered no loop.
    var coverageValue: String?
    /// The section it covered, by identity.
    public internal(set) var coveredSectionID: String?
    /// That section's name when the rep was played: "Bridge".
    public internal(set) var coveredSectionName: String?
    /// Where the loop it was played over started, in seconds of the song:
    /// set for a rep over a section or a plain loop, with its end and
    /// leeway.
    public internal(set) var loopStartSeconds: Double?
    /// Where the loop ended.
    public internal(set) var loopEndSeconds: Double?
    /// Seconds an edge could move and still be the same loop.
    public internal(set) var loopLeewaySeconds: Double?
    /// Whether it was a run once more, as its step's run through was
    /// played, after the part it slipped in held.
    public internal(set) var isOnceMore = false
    /// The run through it was, as rated: only a review step's first rep.
    @Relationship(deleteRule: .cascade, inverse: \RunThroughRecord.rep)
    var runThrough: RunThroughRecord?

    /// A rep in `step` at `playedAt`, clean or not, the cold run or not,
    /// at `tempoBPM`.
    init(step: SessionStep, isClean: Bool, isColdRun: Bool, tempoBPM: Int?, playedAt: Date) {
        self.step = step
        self.isClean = isClean
        self.isColdRun = isColdRun
        self.tempoBPM = tempoBPM
        self.playedAt = playedAt
    }

    /// What it covered of its song, when it said.
    public internal(set) var coverage: RepCoverage? {
        get {
            coverageValue.flatMap(RepCoverage.Kind.init(rawValue:)).map {
                RepCoverage(kind: $0, sectionID: coveredSectionID, sectionName: coveredSectionName)
            }
        }
        set {
            coverageValue = newValue?.kind.rawValue
            if case .section(let id, let name) = newValue {
                coveredSectionID = id
                coveredSectionName = name
            } else {
                coveredSectionID = nil
                coveredSectionName = nil
            }
        }
    }

    /// The loop it was played over, when kept.
    public internal(set) var loop: RepLoop? {
        get {
            guard let start = loopStartSeconds, let end = loopEndSeconds else { return nil }
            return RepLoop(seconds: start...max(end, start), leeway: loopLeewaySeconds ?? 0)
        }
        set {
            loopStartSeconds = newValue?.seconds.lowerBound
            loopEndSeconds = newValue?.seconds.upperBound
            loopLeewaySeconds = newValue?.leeway
        }
    }

    /// The song's guitar part as it was heard.
    public var guitar: GuitarPart { isGuitarOff ? .silent : .heard }
}
