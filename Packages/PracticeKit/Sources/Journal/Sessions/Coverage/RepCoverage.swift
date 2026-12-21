import Foundation
import PracticeVocabulary
import SwiftData

/// What a rep covered of its song. Only the whole song's reps make its
/// tempo line and its readiness; a section's make that section's line; a
/// plain loop's neither, since a loop is for working out a passage, not
/// measuring it.
public enum RepCoverage: Hashable, Sendable {
    /// The whole song, no loop.
    case wholeSong
    /// The section with identity `id` (its song section's), called
    /// `name`. A rep keeps the section, never its name, so one read back
    /// is called as the section is now.
    case section(id: SectionID, name: String)
    /// A loop over a stretch that isn't a section.
    case loop
    /// The click alone, the song's separated tracks gone: practice of its
    /// part, but not playing it with the song, so no tempo of the song's
    /// and no cold run toward playing it alone.
    case clickAlone

    /// Whether the two cover the same: a section by its identity, whatever
    /// it was called, so a section renamed mid-run is still one run's.
    public static func == (lhs: Self, rhs: Self) -> Bool {
        switch (lhs, rhs) {
        case (.wholeSong, .wholeSong), (.loop, .loop), (.clickAlone, .clickAlone): true
        case (.section(let left, _), .section(let right, _)): left == right
        default: false
        }
    }

    /// Hashes what ``==`` compares.
    public func hash(into hasher: inout Hasher) {
        hasher.combine(kind)
        if case .section(let id, _) = self { hasher.combine(id) }
    }
}

extension RepCoverage {
    /// What kind of coverage it is, as a rep keeps it.
    enum Kind: String, CaseIterable {
        case song, section, loop, click
    }

    /// What kind of coverage it is.
    var kind: Kind {
        switch self {
        case .wholeSong: .song
        case .section: .section
        case .loop: .loop
        case .clickAlone: .click
        }
    }

    /// The coverage kept as `kind`, over `section`: a plain loop for a
    /// section without its section.
    init(kind: Kind, section: SectionRecord?) {
        switch (kind, section) {
        case (.song, _): self = .wholeSong
        case (.section, let section?):
            self = .section(id: section.sectionID, name: section.name)
        case (.click, _): self = .clickAlone
        case (.section, nil), (.loop, _): self = .loop
        }
    }
}

extension RepRecord {
    /// What it covered of its step's song: as recorded with it, even in a
    /// step on one part, where a loop made smaller is a plain one and no
    /// loop is the whole song; for a rep that didn't say, its step's
    /// part, or the whole song.
    var covered: RepCoverage { coverage ?? step.ownCoverage }
}

extension SessionStep {
    /// What it works on of the session's song: its part, or the whole
    /// song.
    var ownCoverage: RepCoverage {
        guard let part = itemSection else { return .wholeSong }
        return .section(id: part.sectionID, name: part.name)
    }

    /// Its reps in stretches played back to back over the same of the
    /// song, in order: a run in a row is one stretch's, so a run over
    /// something else ends it, a plain loop over another passage too.
    var stretches: [Stretch] {
        var stretches: [Stretch] = []
        for rep in orderedReps {
            let coverage = rep.covered
            if let last = stretches.last, last.coverage == coverage,
                coverage != .loop || Self.isSame(last.loop, rep.loop)
            {
                stretches[stretches.count - 1].reps.append(rep)
            } else {
                stretches.append(Stretch(coverage: coverage, loop: rep.loop, reps: [rep]))
            }
        }
        return stretches
    }

    /// Whether a run over `later` goes on from one over `earlier`: the
    /// same passage, or either kept without its loop.
    private static func isSame(_ earlier: RepLoop?, _ later: RepLoop?) -> Bool {
        guard let earlier, let later else { return true }
        return earlier.isSame(as: later.seconds)
    }

    /// Reps played back to back over the same, and the loop the first was
    /// played over.
    struct Stretch {
        let coverage: RepCoverage
        let loop: RepLoop?
        var reps: [RepRecord]
    }
}

extension Journal {
    /// `sessions`' reps session by session and step by step, in stretches
    /// played back to back over the same of the song, in order: a run in
    /// a row is one stretch's. A step that doesn't play its session's song
    /// covers nothing of it (nil), its reps one stretch.
    public func stretches(in sessions: [PracticeSession]) -> [CoveredReps] {
        sessions.flatMap(\.orderedSteps).flatMap { step in
            guard step.playsTheSessionsSong else {
                return [
                    CoveredReps(
                        step: step, coverage: nil, loop: nil, reps: step.orderedReps,
                        isStepsOwn: true)
                ]
            }
            let own = step.ownCoverage
            return step.stretches.map {
                CoveredReps(
                    step: step, coverage: $0.coverage, loop: $0.loop, reps: $0.reps,
                    isStepsOwn: $0.coverage == own || $0.coverage == .wholeSong)
            }
        }
    }

    /// Keeps what `rep` covered, and the loop it was played over: in a
    /// step on the session's song, whatever it was; elsewhere, anything
    /// but the whole song. A section of its song is kept by its record;
    /// one no longer in the journal, removed while nothing named it, was
    /// a loop over that passage, as its loop keeps it.
    func mark(_ rep: RepRecord, covering coverage: RepCoverage, over loop: RepLoop?) throws {
        guard coverage != .wholeSong || rep.step.playsTheSessionsSong else { return }
        if case .section(let id, _) = coverage {
            let section = try sectionRecord(id, of: rep.step.playedSong)
            rep.cover(section == nil ? .loop : .section, section: section)
        } else {
            rep.cover(coverage.kind, section: nil)
        }
        if coverage != .wholeSong { rep.loop = loop }
    }
}

/// Reps of one step played back to back over the same of its song.
public struct CoveredReps {
    /// The step they were played in.
    public let step: SessionStep
    /// What they covered; nil in a step that doesn't play the session's
    /// song.
    public let coverage: RepCoverage?
    /// The loop the first was played over, over a section or a plain loop;
    /// nil for a rep from before loops were kept.
    public let loop: RepLoop?
    /// The reps, in the order played.
    public let reps: [RepRecord]
    /// Whether they were over what passes the step: its song, or its part
    /// or the whole song in a step on a part. Every rep of a step that
    /// doesn't play the session's song is.
    public let isStepsOwn: Bool
}
