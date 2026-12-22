import Foundation
import PracticeVocabulary
import SwiftData

extension Journal {
    /// How many of a song's sessions one part of
    /// ``tempoMoves(ofSong:between:)`` counts the runs of: about 20 ms a
    /// part on a decade's history.
    static let tempoMovesPart = 300

    /// What a correction of `song` changes as it reads, anyone's: its runs
    /// with a speed, in the steps that play a session's song and in
    /// reviews of it, and the tempo goals kept as a speed on it or one of
    /// its parts, retired ones too; and the best clean run's share of
    /// full speed, nil with none. Read as ids and counts a part at a time,
    /// `between` awaited before each part, so no part reads the song's
    /// whole history: its sessions and review steps as ids, then their
    /// runs a few hundred sessions a part, then the reviews' and the
    /// goals.
    public func tempoMoves(
        ofSong song: SongID, between: () async throws -> Void
    ) async throws -> (bestCleanSpeed: Double?, moved: Int) {
        guard let recordID = try existingRecord(of: song)?.persistentModelID else {
            return (nil, 0)
        }
        let sessions = try context.fetchIdentifiers(
            FetchDescriptor<PracticeSession>(
                predicate: #Predicate { $0.song?.persistentModelID == recordID }))
        let reviews = try context.fetchIdentifiers(
            FetchDescriptor<SessionStep>(
                predicate: #Predicate { $0.reviewedSong?.persistentModelID == recordID }))
        var moves = RunsMoved()
        for start in stride(from: 0, to: sessions.count, by: Self.tempoMovesPart) {
            try await between()
            let part = Array(sessions[start..<min(start + Self.tempoMovesPart, sessions.count)])
            moves.take(try runs(inSongStepsOf: part))
        }
        try await between()
        moves.take(try runs(inSteps: reviews))
        moves.take(RunsMoved(count: try tempoGoalCount(on: recordID)))
        return (moves.best, moves.count)
    }

    /// The runs with a speed in `sessions`' steps that play their song,
    /// counted, and the fastest clean one.
    private func runs(inSongStepsOf sessions: [PersistentIdentifier]) throws -> RunsMoved {
        let playing = MethodStep.allCases.filter { $0.kind == .song || $0.kind == .eyesClosed }
            .map(\.rawValue)
        var fastest = FetchDescriptor<RepRecord>(
            predicate: #Predicate {
                $0.isClean && $0.songSpeed != nil
                    && sessions.contains($0.step.session.persistentModelID)
                    && playing.contains($0.step.stepValue)
            },
            sortBy: [SortDescriptor(\.songSpeed, order: .reverse)])
        fastest.fetchLimit = 1
        return RunsMoved(
            count: try context.fetchCount(
                FetchDescriptor<RepRecord>(
                    predicate: #Predicate {
                        $0.songSpeed != nil
                            && sessions.contains($0.step.session.persistentModelID)
                            && playing.contains($0.step.stepValue)
                    })),
            best: try context.fetch(fastest).first?.songSpeed)
    }

    /// The runs with a speed in `steps`, counted, and the fastest clean
    /// one.
    private func runs(inSteps steps: [PersistentIdentifier]) throws -> RunsMoved {
        var fastest = FetchDescriptor<RepRecord>(
            predicate: #Predicate {
                $0.isClean && $0.songSpeed != nil && steps.contains($0.step.persistentModelID)
            },
            sortBy: [SortDescriptor(\.songSpeed, order: .reverse)])
        fastest.fetchLimit = 1
        return RunsMoved(
            count: try context.fetchCount(
                FetchDescriptor<RepRecord>(
                    predicate: #Predicate {
                        $0.songSpeed != nil && steps.contains($0.step.persistentModelID)
                    })),
            best: try context.fetch(fastest).first?.songSpeed)
    }

    /// How many of anyone's tempo goals are kept as a speed on the song
    /// of `recordID` or one of its parts, retired parts included: counted
    /// through each goal's own item links, so only the song's goals are
    /// read.
    private func tempoGoalCount(on recordID: PersistentIdentifier) throws -> Int {
        let sections = try context.fetchIdentifiers(
            FetchDescriptor<SectionRecord>(
                predicate: #Predicate { $0.song.persistentModelID == recordID }))
        return try context.fetchCount(
            FetchDescriptor<Goal>(
                predicate: #Predicate {
                    $0.targetSpeed != nil
                        && ($0.itemSong?.persistentModelID == recordID
                            || $0.itemSection.flatMap { sections.contains($0.persistentModelID) }
                                == true)
                }))
    }
}

/// What a correction changes, counted part by part: the runs and goals,
/// and the fastest clean run.
private struct RunsMoved {
    var count = 0
    var best: Double?

    /// Adds `other`'s count, and its best if faster.
    mutating func take(_ other: RunsMoved) {
        count += other.count
        if let faster = other.best, faster > best ?? -.infinity { best = faster }
    }
}
