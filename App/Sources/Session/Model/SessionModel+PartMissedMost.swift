import Foundation
import Journal
import Practice

/// What a long day's middle step on the part missed most works on, found
/// as it starts.
enum PartFound: Equatable {
    /// The song has no sections to work on one of.
    case noParts
    /// No part of it has misses today since it last passed.
    case noneMissed
    /// Today's misses couldn't be read; the library's notice says so.
    case unread
    /// The part missed most today, of those of the name missed most.
    case missedMost(SongFocus.Part.MostMissed)
    /// What the person chose in the step instead.
    case chosen(SongFocus)
}

extension SessionModel {
    /// The steps, with what each works on: a long day's step on the part
    /// missed most, on the part once found.
    var steps: [PracticeStep] { run.steps.map(\.step) }

    /// The player showing the step's song, newly handed over from
    /// `earlier`: it forgets what it played before, a long day's step on
    /// the part missed most finds its part, as the player can say the
    /// song's parts, and a cold run that can count is set up.
    func handedOver(from earlier: (any RunsPlayed)?) {
        if stepPlayer !== earlier { stepPlayer?.forgetPlayed() }
        findThePartMissedMostIfDue()
        setUpTheColdRunIfDue()
    }

    /// What the step on now found to work on, when it is a long day's
    /// step on the part missed most.
    var partFound: PartFound? { partsFound[run.index] }

    /// Finds the part of the song missed most today, as a long day's step
    /// on it starts, once the player showing the song can say its parts:
    /// the step works on it, or, none missed, on the whole song. Once a
    /// step.
    func findThePartMissedMostIfDue() {
        guard case .partMissedMost(.whole(let path)) = run.step.step else { return }
        switch partsFound[run.index] {
        case nil:
            findThePartMissedMost(inSong: path)
        case .missedMost(let most):
            // Found by Try Again while on another step, or while Stop was
            // asked.
            work(on: most.part, inSong: path)
        case .noParts, .noneMissed, .unread, .chosen:
            break
        }
    }

    /// Reads today's misses in the song at `path`, part by part, and works
    /// on the part missed most; until one is found, on the whole song. The
    /// player handed over must show the song: a step before can leave
    /// another's.
    private func findThePartMissedMost(inSong path: String) {
        guard let player = stepPlayer, player.songPath == path, let person = record.person
        else { return }
        let parts = player.songParts
        let index = run.index
        workOn(.whole(path: path))
        guard !parts.isEmpty else {
            partsFound[index] = .noParts
            return
        }
        partsFound[index] = .unread
        readMisses(in: path, parts: parts, forStep: index, by: person) { [self] misses in
            // Read again by Try Again, perhaps on another step by then.
            guard partsFound[index] == .unread else { return }
            guard let most = SongFocus.Part.missedMost(of: parts, misses: misses) else {
                partsFound[index] = .noneMissed
                return
            }
            partsFound[index] = .missedMost(most)
            if index == run.index { work(on: most.part, inSong: path) }
        }
    }

    /// Reads today's misses in each of `parts` of the song at `path`,
    /// keeps them for step `index`, and hands them to `read`; when they
    /// can't be read, the library's notice says so, with Try Again.
    private func readMisses(
        in path: String, parts: [SongFocus.Part], forStep index: Int, by person: Person,
        then read: @escaping ([String: Int]) -> Void
    ) {
        // Each step's own, so a failed read on one doesn't replace another's.
        let what = "today's misses in \(songName ?? "the song"), for step \(index + 1)"
        let song = PartsOfSong(
            songPath: path, sections: parts.map { .init(id: $0.id, seconds: $0.seconds) },
            cleanToPass: rules.cleanToPass)
        problems.attempt(.notRead(what)) { [self, journal, record, now] in
            let misses = try journal.missesByPart(song, for: person, onDayOf: now, alsoIn: record)
            missesFound[index] = misses
            read(misses)
        }
    }

    /// Works on `part` of the song at `path`, looped from a bar before it
    /// to a bar after on the player showing the song, so its runs are the
    /// part's from the first; once only, so a loop moved since stays.
    private func work(on part: SongFocus.Part, inSong path: String) {
        guard partWorkedOn != part, workOn(.part(path: path, part)) else { return }
        if let player = stepPlayer, player.songPath == path {
            player.loop(part)
            forgetPlayed(on: player)
        }
    }

    /// What the step on the part missed most says it works on: "Work on
    /// the Bridge: 3 misses there today, more than any other part." A run
    /// isn't "missed": a miss is what it is.
    var partFoundLine: String? {
        switch partFound {
        case .missedMost(let most):
            return Self.line(workingOn: most)
        case .noneMissed:
            // Misses over the whole song say no part, and a part passed
            // since has none left, so there may have been some.
            return "No part has misses to work on today: "
                + "play the whole song, or choose a part to work on."
        case .noParts where partsToChoose.isEmpty:
            return "This song has no parts marked yet, so play it whole. "
                + "To mark one, loop it in the player and choose Save Loop as Section."
        case .noParts:
            // Marked in the step: none has misses yet.
            return "Choose a part to work on, or play the whole song."
        case .chosen(.part(_, let part)):
            return "Work on the \(part.name), as you chose."
        case .chosen(.whole):
            return "Play the whole song, as you chose."
        case .unread, nil:
            return nil
        }
    }

    /// The line for working on `most`: its misses, and whether another
    /// part had as many.
    private static func line(workingOn most: SongFocus.Part.MostMissed) -> String {
        let work = "Work on the \(most.name):"
        let misses = most.misses == 1 ? "1 miss" : "\(most.misses) misses"
        let than = most.isTied ? "as many as any other part" : "more than any other part"
        return "\(work) \(misses) there today, \(than)."
    }

    /// Today's misses in each part of the step's song, as last read, by
    /// the part's identity.
    var missesInParts: [String: Int] { missesFound[run.index] ?? [:] }

    /// The part the step works on now, if one.
    var partWorkedOn: SongFocus.Part? {
        guard case .partMissedMost(let focus) = run.step.step else { return nil }
        return focus.part
    }

    /// The song's parts, for Choose Part: as the player showing it says.
    var partsToChoose: [SongFocus.Part] {
        guard case .partMissedMost(let focus) = run.step.step, let player = stepPlayer,
            player.songPath == focus.path
        else { return [] }
        return player.songParts
    }

    /// Whether the step offers Choose Part: a long day's step on the part
    /// missed most, once it has looked for the part, while the player
    /// shows the song and it has parts, some perhaps marked since.
    var offersChoosePart: Bool {
        guard case .partMissedMost = run.step.step, partFound != nil else { return false }
        return !partsToChoose.isEmpty
    }

    /// Whether Choose Part opens: offered, and practice going on, not
    /// paused or asked to stop.
    var canChoosePart: Bool { offersChoosePart && !isPaused && !isAskingToStop && !isEnded }

    /// Opens Choose Part, today's misses in each part read again, so each
    /// says those played since the step began.
    func openChoosePart() {
        guard canChoosePart, case .partMissedMost(let focus) = run.step.step,
            let person = record.person
        else { return }
        readMisses(in: focus.path, parts: partsToChoose, forStep: run.index, by: person) { _ in }
        isChoosingPart = true
    }

    /// Works on `part`, or with none the whole song, for the rest of the
    /// step, as the person chose, its loop on it, or with none no loop;
    /// Choose Part closes.
    func choosePart(_ part: SongFocus.Part?) {
        isChoosingPart = false
        guard case .partMissedMost(let focus) = run.step.step else { return }
        let chosen = part.map { SongFocus.part(path: focus.path, $0) } ?? .whole(path: focus.path)
        if chosen != focus {
            guard workOn(chosen) else { return }
            partsFound[run.index] = .chosen(chosen)
        }
        if let player = stepPlayer, player.songPath == focus.path {
            player.loop(part)
            forgetPlayed(on: player)
        }
    }
}
