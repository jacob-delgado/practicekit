import Foundation
import Journal
import Library
import Observation

/// The current person's place with each song: its group, and their time
/// on it. Shared with the player through the environment.
@MainActor
@Observable
final class SongStatusModel {
    private(set) var statuses: [String: SongProgress.Status] = [:]
    private(set) var person: Person?
    private let journal: Journal?

    init(journal: Journal?) {
        self.journal = journal
    }

    func refresh(for person: Person?) {
        self.person = person
        guard let journal, let person else {
            statuses = [:]
            return
        }
        statuses = (try? journal.statuses(for: person)) ?? [:]
    }

    func status(of song: Song) -> SongProgress.Status? {
        statuses[song.relativePath]
    }

    func set(_ status: SongProgress.Status, for song: Song) {
        guard let journal, let person else { return }
        try? journal.setStatus(status, of: song.relativePath, for: person)
        refresh(for: person)
    }

    func time(on song: Song) -> SongTime? {
        guard let journal, let person else { return nil }
        return try? journal.time(on: song.relativePath, for: person)
    }

    /// Records time just playing `song` outside a session.
    func recordPlay(of song: Song, from start: Date, seconds: Double) {
        guard let journal, let person else { return }
        try? journal.recordPlay(of: song.relativePath, for: person, from: start, seconds: seconds)
    }

    /// The sidebar's groups in order, each with its songs; empty groups are
    /// left out, and songs not placed yet come last.
    func groups(of songs: [Song]) -> [(title: String, songs: [Song])] {
        let order: [(String, (SongProgress.Status?) -> Bool)] = [
            ("Working On", { $0 == .workingOn }),
            ("Can Play", { $0?.canPlay == true }),
            ("Want to Learn", { $0 == .wantToLearn }),
            ("Songs", { $0 == nil }),
        ]
        return order.compactMap { title, belongs in
            let members = songs.filter { belongs(status(of: $0)) }
            return members.isEmpty ? nil : (title, members)
        }
    }

    static func title(_ status: SongProgress.Status) -> String {
        switch status {
        case .wantToLearn: "Want to Learn"
        case .workingOn: "Working On"
        case .ableToPlay: "Able to Play"
        case .fullyLearned: "Mastered"
        }
    }
}
