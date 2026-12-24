import Foundation
import PracticeVocabulary
import SwiftData

/// One try at an item: clean or not, whether it was the cold run, and how
/// it was played: at what tempo, with the song's guitar part heard or
/// not, in which key, over what of the song, and whether it was a run
/// once more after a review's run through. A rep of a song keeps the
/// share of its full speed it was played at, so a correction of the
/// song's tempo changes no rep, and each reads its BPM anew.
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
    /// The share of its song's full speed it was played at, in a step
    /// that plays a song, a run to the click alone on it included; nil
    /// in any other step, or when not measured.
    var songSpeed: Double?
    /// The metronome's tempo it was played to, in a step that plays no
    /// song: a scale, a chord change, the warm-up; nil when not measured.
    var metronomeBPM: Int?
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
    /// The section it covered, one way: named by its name now, and still
    /// once retired.
    var coveredSection: SectionRecord?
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
    /// Read as ``keptRunThrough``.
    @Relationship(deleteRule: .cascade, inverse: \RunThroughRecord.rep)
    var runThrough: RunThroughRecord?

    /// The run through it was, as rated and kept: none for a rating a
    /// write rolled back (``PersistentModel/isRolledBackInsert``).
    var keptRunThrough: RunThroughRecord? {
        runThrough.flatMap { $0.isRolledBackInsert ? nil : $0 }
    }

    /// A rep in `step` at `playedAt`, clean or not, the cold run or not,
    /// at `tempo`.
    init(step: SessionStep, isClean: Bool, isColdRun: Bool, tempo: RepTempo, playedAt: Date) {
        self.step = step
        self.isClean = isClean
        self.isColdRun = isColdRun
        self.playedAt = playedAt
        switch tempo {
        case .song(let speed): songSpeed = speed
        case .metronome(let bpm): metronomeBPM = bpm
        case .unmeasured: break
        }
    }

    /// The tempo it was played at.
    public var tempo: RepTempo {
        if let songSpeed { return .song(speed: songSpeed) }
        if let metronomeBPM { return .metronome(bpm: metronomeBPM) }
        return .unmeasured
    }

    /// The tempo of the song it played, as it stands now, which its speed
    /// reads against; nil for a rep that played no song.
    public var songTempo: SongTempo? { step.playedSong?.tempo }

    /// The tempo it reads as, in BPM: its song's speed against the song's
    /// full speed now (``SongTempo/bpm(atSpeed:)``), or the metronome's.
    /// Nil when not measured, or on a song with no tempo yet, which it
    /// reads as once the song has one.
    public var tempoBPM: Int? {
        switch tempo {
        case .song(let speed): songTempo?.bpm(atSpeed: speed)
        case .metronome(let bpm): bpm
        case .unmeasured: nil
        }
    }

    /// What it covered of its song, when it said: a section by its name
    /// now.
    public var coverage: RepCoverage? {
        coverageValue.flatMap(RepCoverage.Kind.init(rawValue:)).map {
            RepCoverage(kind: $0, section: coveredSection)
        }
    }

    /// Keeps that it covered `kind`, over `section` for a section.
    func cover(_ kind: RepCoverage.Kind, section: SectionRecord?) {
        coverageValue = kind.rawValue
        coveredSection = kind == .section ? section : nil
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

extension MethodStep {
    /// Whether a rep of a step of it can be kept at `tempo`.
    func keeps(_ tempo: RepTempo) -> Bool {
        switch tempo {
        case .song: kind.playsSong
        case .metronome: !kind.playsSong
        case .unmeasured: true
        }
    }
}

extension PersistentModel {
    /// Whether the row is an insert a write rolled back: in no context,
    /// and never saved. On macOS 27.0.x's SwiftData the rollback leaves it
    /// in the links of the rows it was linked to, a rep in its step's reps
    /// and a rating on its run, where 27.3 takes it out (the Journal
    /// guide, *Writes and reads*).
    var isRolledBackInsert: Bool {
        modelContext == nil && persistentModelID.storeIdentifier == nil
    }
}
