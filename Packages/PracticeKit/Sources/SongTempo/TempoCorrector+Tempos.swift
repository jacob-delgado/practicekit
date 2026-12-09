import Foundation

extension TempoCorrector {
    /// `bpm`, a run's tempo on the song at `path` played at `date`, as the
    /// journal keeps it now: moved by each change since whose runs it would
    /// have been among, and back exactly by an undo of one that moved it.
    /// For a run kept outside the journal (a session's first run, a rep
    /// whose save is tried again), read when it is needed, so it sees
    /// every change made by then.
    public func tempo(_ bpm: Int?, ofSong path: String?, playedAt date: Date) -> Int? {
        var bpm = bpm
        var beforeChange: [UUID: Int?] = [:]
        for correction in corrections where correction.songPath == path {
            if let undone = correction.undoing, let was = beforeChange[undone] {
                bpm = was
                continue
            }
            if let finishing = correction.finishing, date < finishing.playedBefore {
                bpm = bpm.map(finishing.change.moved)
            }
            if let move = correction.move, date < move.playedBefore {
                beforeChange[correction.id] = bpm
                bpm = bpm.map(move.change.moved)
            }
        }
        return bpm
    }
}
