import PracticeVocabulary

/// The songs whose tracks an import is replacing now, for the whole app,
/// and the imports waiting their turn to replace them, first come, first
/// served. Each window imports apart, so two can separate one song again
/// at once; a replacement deletes, as the song's old tracks, every folder
/// of tracks the song held as its new ones moved in, so one running
/// beside another would delete the tracks the other moved in, the
/// journal naming them. One at a time, each replacement's old tracks are
/// the ones the journal names, and the song keeps its old tracks or its
/// new, never neither.
actor SongReplacements {
    /// The app's one, which every window's imports share.
    static let shared = SongReplacements()

    /// The imports waiting to replace each song's tracks, in order, by
    /// song: a song listed has its tracks being replaced now.
    private var waiting: [SongID: [CheckedContinuation<Void, Never>]] = [:]

    /// What `replace` returns, run once no other import is replacing
    /// `song`'s tracks. Waiting isn't stopped by a cancelled task, as a
    /// save is never stopped partway, and another's replacement takes
    /// seconds.
    nonisolated func oneAtATime<Result>(
        replacing song: SongID, _ replace: () async throws -> Result
    ) async throws -> Result {
        await take(song)
        do {
            let result = try await replace()
            await pass(song)
            return result
        } catch {
            await pass(song)
            throw error
        }
    }

    /// Returns once `song`'s tracks are this import's to replace: at once
    /// when no other import replaces them, else once those before it have.
    private func take(_ song: SongID) async {
        guard waiting[song] != nil else {
            waiting[song] = []
            return
        }
        await withCheckedContinuation { waiting[song, default: []].append($0) }
    }

    /// The import replacing `song`'s tracks is done: the first waiting
    /// replaces them next, or none does.
    private func pass(_ song: SongID) {
        guard var line = waiting[song], !line.isEmpty else {
            waiting[song] = nil
            return
        }
        let next = line.removeFirst()
        waiting[song] = line
        next.resume()
    }
}
