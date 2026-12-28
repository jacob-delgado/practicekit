import Foundation
import PracticeVocabulary

/// Songs PracticeKit has no details for: folders in the library's `Songs/`
/// the journal has no record of, as after a fresh start, or one from
/// another Mac or a Debug build, found by a scan that opened every song
/// folder. A notice says so with Add Again, which lists every one at once
/// from what its folder holds. Nothing here moves a folder, which may be
/// another PracticeKit's; Finder can.
public struct SongsWithoutDetails: Equatable, Sendable {
    /// Where the notice is.
    public enum Phase: Equatable, Sendable {
        /// Offering Add Again: not tried, or the last try added every one.
        case offered
        /// Adding `total` songs again, `left` still to hand out, `done` of
        /// them so far, `notAdded` of those left without details, until
        /// done or stopped.
        case adding(left: [SongFolderFound], done: Int, total: Int, notAdded: Int)
        /// The last try left some, whose tracks couldn't be read.
        case someNotAdded
        /// Put away by the person while it named `named`: it stays away
        /// until a song beside them is found.
        case putAway(named: Set<SongID>)
    }

    /// Why a command doesn't apply.
    public enum Refusal: Error, Equatable {
        /// Add Again is adding them already.
        case adding
        /// Add Again isn't adding any.
        case notAdding
        /// No song is found without details.
        case noneToAdd
    }

    /// The song folders found without details, by the last scan.
    public private(set) var folders: [SongFolderFound] = []
    /// Where the notice is.
    public private(set) var phase = Phase.offered

    /// None found yet.
    public init() {}

    /// Whether the notice shows: songs found, not put away, or being
    /// added.
    public var isShown: Bool {
        switch phase {
        case .adding: true
        case .offered, .someNotAdded: !folders.isEmpty
        case .putAway: false
        }
    }

    /// Whether Add Again can be clicked: not while it adds.
    public var canAddAgain: Bool {
        switch phase {
        case .offered, .someNotAdded, .putAway: !folders.isEmpty
        case .adding: false
        }
    }

    /// What the notice says: the songs found, how many Add Again is
    /// adding, or those it couldn't, and what to do.
    public var sentence: String {
        let one = folders.count == 1
        switch phase {
        case .adding(_, let done, let total, _):
            return total == 1
                ? "Adding a song again…" : "Adding \(min(done + 1, total)) of \(total) songs again…"
        case .someNotAdded:
            return one
                ? "Couldn't add a song again, as its separated tracks couldn't be read. Check "
                    + "that you can open its folder in Finder, then click Add Again."
                : "Couldn't add \(folders.count) songs again, as their separated tracks "
                    + "couldn't be read. Check that you can open their folders in Finder, then "
                    + "click Add Again."
        case .offered, .putAway:
            // A name comes back only from a mix export wrote
            // (`SongFoundAgain`), which most people never made.
            let found =
                one
                ? "A song in your library isn't listed: PracticeKit no longer has its details. "
                    + "Add Again lists it with its tracks. Its name comes back only from a mix "
                    + "you exported. Its sections, chords, lyrics, key, tempo, tuning and capo "
                    + "need setting up again, and so does \(Self.eachSetup)"
                : "\(Self.startingASentence(folders.count)) songs in your library aren't listed: "
                    + "PracticeKit no longer "
                    + "has their details. Add Again lists them with their tracks. Their names "
                    + "come back only from mixes you exported. Their sections, chords, lyrics, "
                    + "key, tempo, tuning and capo need setting up again, and so does "
                    + Self.eachSetup
            return quieter.map { "\(found) \($0)" } ?? found
        }
    }

    /// What each person set up of a song, which starts again with it.
    private static let eachSetup =
        "each person's setup: mix, speed and Key, chord shapes, rigs and tab part."

    /// What the notice says of the songs found whose tracks keep no gain
    /// it can read: they may play quieter, as nothing else knows how
    /// much, and tracks that needed no lowering lost nothing. Said of
    /// those written before PracticeKit kept it with them, then of those
    /// whose tags hold a gain that isn't one. Importing a song's file
    /// again, which brings it back, is Add Again's help's to say. Nil when
    /// every one keeps it.
    private var quieter: String? {
        let said = [
            quieter(.notKept) { "an earlier PracticeKit made \($0) tracks" },
            quieter(.unreadable) {
                "PracticeKit can't read how much \($0) tracks were turned down"
            },
        ].compactMap(\.self)
        return said.isEmpty ? nil : said.joined(separator: " ")
    }

    /// That the songs found whose tracks keep their gain as `gain` says
    /// may play quieter, as `because` says of "its" or "their" tracks; nil
    /// when none does.
    private func quieter(_ gain: SongFolderFound.GainKept, because: (String) -> String) -> String? {
        let count = folders.count { $0.gainKept == gain }
        guard count > 0 else { return nil }
        let mayPlayQuieter = "may play a little quieter, as"
        guard folders.count > 1 else { return "It \(mayPlayQuieter) \(because("its"))." }
        return switch count {
        case 1: "One of them \(mayPlayQuieter) \(because("its"))."
        case folders.count: "They \(mayPlayQuieter) \(because("their"))."
        default: "\(Self.startingASentence(count)) of them \(mayPlayQuieter) \(because("their"))."
        }
    }

    /// "Two": a count that begins a sentence, in words.
    private static func startingASentence(_ count: Int) -> String {
        let spelled = count.spelledOut
        return spelled.prefix(1).uppercased() + spelled.dropFirst()
    }

    /// How far Add Again has got, 0 to 1, while it adds; nil otherwise.
    public var progress: Double? {
        guard case .adding(_, let done, let total, _) = phase, total > 0 else { return nil }
        return Double(done) / Double(total)
    }

    /// Whether the notice offers Show in Finder: only once Add Again left
    /// songs whose tracks couldn't be read, as its sentence asks the
    /// person to check that their folders open. Elsewhere it would show
    /// folders named by number, which mean nothing to them.
    public var offersShowInFinder: Bool { phase == .someNotAdded }

    /// Whether the notice names song `id`: found without details by the
    /// latest read, and not added since.
    public func names(_ id: SongID) -> Bool {
        folders.contains { $0.id == id }
    }

    /// The folders named, to show in Finder.
    public var toShowInFinder: [URL] { folders.map(\.folder) }

    /// A scan that opened every song folder found `folders` without
    /// details: the notice names them, and, put away, comes back once one
    /// it didn't name is found.
    public mutating func found(_ folders: [SongFolderFound]) {
        self.folders = folders
        if case .putAway(let named) = phase, !Set(folders.map(\.id)).isSubset(of: named) {
            phase = .offered
        }
    }

    /// Begins Add Again on every folder found, each handed out in turn
    /// (``nextToAdd()``). Refused while it adds already, or with none
    /// found.
    public mutating func beginAdding() throws(Refusal) {
        if case .adding = phase { throw .adding }
        guard !folders.isEmpty else { throw .noneToAdd }
        phase = .adding(left: folders, done: 0, total: folders.count, notAdded: 0)
    }

    /// The next song for Add Again to add, or nil once none is left. One
    /// listed meanwhile, by another window's Add Again, is passed over
    /// and counted as added: the read that listed it no longer names it,
    /// and its tracks aren't read again. Refused unless it is adding.
    public mutating func nextToAdd() throws(Refusal) -> SongFolderFound? {
        guard case .adding(var left, var done, let total, let notAdded) = phase else {
            throw .notAdding
        }
        while let folder = left.first {
            left.removeFirst()
            if names(folder.id) {
                phase = .adding(left: left, done: done, total: total, notAdded: notAdded)
                return folder
            }
            done += 1
        }
        phase = .adding(left: [], done: done, total: total, notAdded: notAdded)
        return nil
    }

    /// Add Again added the song `id`, which is listed now, so no longer
    /// named here. Refused unless it is adding.
    public mutating func added(_ id: SongID) throws(Refusal) {
        guard case .adding(let left, let done, let total, let notAdded) = phase else {
            throw .notAdding
        }
        folders.removeAll { $0.id == id }
        phase = .adding(left: left, done: done + 1, total: total, notAdded: notAdded)
    }

    /// Add Again couldn't add one, as its tracks couldn't be read: it
    /// stays named, to try again. Refused unless it is adding.
    public mutating func couldNotAdd() throws(Refusal) {
        guard case .adding(let left, let done, let total, let notAdded) = phase else {
            throw .notAdding
        }
        phase = .adding(left: left, done: done + 1, total: total, notAdded: notAdded + 1)
    }

    /// Add Again ended: the notice goes once it added every one, and says
    /// so otherwise. Refused unless it is adding.
    public mutating func finished() throws(Refusal) {
        guard case .adding(_, _, _, let notAdded) = phase else { throw .notAdding }
        phase = notAdded == 0 ? .offered : .someNotAdded
    }

    /// The person stopped Add Again: the notice offers the songs it didn't
    /// add again, any it couldn't among them, as Add Again tries each
    /// again. Refused unless it is adding.
    public mutating func stopped() throws(Refusal) {
        guard case .adding = phase else { throw .notAdding }
        phase = .offered
    }

    /// The person put the notice away, for the songs it names. Refused
    /// while Add Again adds them.
    public mutating func putAway() throws(Refusal) {
        if case .adding = phase { throw .adding }
        phase = .putAway(named: Set(folders.map(\.id)))
    }
}

extension SongFolderFound {
    /// How a folder's tracks keep the gain they were stored at.
    fileprivate enum GainKept {
        /// In a set's tags, or no whole set to play.
        case kept
        /// Not at all: written before PracticeKit kept it with them.
        case notKept
        /// In tags that hold a gain that isn't one.
        case unreadable
    }

    /// How the folder's tracks keep their gain: kept once a set keeps it,
    /// as tagging began at once, so a folder where any set keeps it has
    /// its newest keep it too, the set Add Again lists it with; otherwise
    /// unreadable once a set's tags hold one that isn't a gain.
    fileprivate var gainKept: GainKept {
        guard !completeStems.isEmpty, completeStems.values.allSatisfy({ $0.storedGain == nil })
        else { return .kept }
        return unreadableGains.isEmpty ? .notKept : .unreadable
    }
}
