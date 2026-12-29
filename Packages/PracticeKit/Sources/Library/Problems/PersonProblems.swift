import Foundation

/// Who a failure is for.
extension LibraryProblems {
    /// A person whose work it was, by ID and name: the same person,
    /// whatever their name, as they may be renamed.
    public struct Owner: Hashable, Sendable {
        /// Their ID.
        public let id: UUID
        /// Their name, said in a failure once someone else practices.
        public let name: String

        /// `name`, whose ID is `id`.
        public init(id: UUID, name: String) {
            self.id = id
            self.name = name
        }

        /// Whether `one` and `other` are the same person.
        public static func == (one: Owner, other: Owner) -> Bool {
            one.id == other.id
        }

        /// Hashes the person, not their name.
        public func hash(into hasher: inout Hasher) {
            hasher.combine(id)
        }
    }

    /// What couldn't be done for `owner`, nil for nobody in particular.
    public func owned(by owner: Owner?) -> PersonProblems {
        PersonProblems(problems: self, owner: owner)
    }
}

/// What couldn't be done for one person, said with the library's problems
/// (``LibraryProblems/owned(by:)``): it stays theirs, so another person's
/// work of the same never replaces it, and once someone else practices it
/// is said with their name, and tried again for them.
@MainActor
public struct PersonProblems {
    /// The library's problems, which theirs are said with.
    public let library: LibraryProblems
    private let owner: LibraryProblems.Owner?

    fileprivate init(problems: LibraryProblems, owner: LibraryProblems.Owner?) {
        library = problems
        self.owner = owner
    }

    /// Runs `work` as ``LibraryProblems/attempt(_:_:)`` does, for them.
    @discardableResult
    public func attempt(
        _ problem: LibraryProblems.Problem, _ work: @escaping @MainActor () throws -> Void
    ) -> Bool {
        library.attempt(problem.owned(by: owner), work)
    }

    /// Reads with `read`, as ``LibraryProblems/read(_:readAgain:_:)``
    /// does, for them: Try Again calls `readAgain`, the screen's own read.
    public func read<Value>(
        _ problem: LibraryProblems.Problem, readAgain: @escaping @MainActor () -> Void,
        _ read: @MainActor () throws -> Value
    ) -> Value? {
        library.read(problem.owned(by: owner), readAgain: readAgain, read)
    }

    /// Runs `work`, which waits between its parts, as
    /// ``LibraryProblems/attempt(_:beginAgain:_:)`` does, for them.
    @discardableResult
    public func attempt(
        _ problem: LibraryProblems.Problem, beginAgain: @escaping @MainActor () -> Void,
        _ work: @MainActor () async throws -> Void
    ) async -> Bool {
        await library.attempt(problem.owned(by: owner), beginAgain: beginAgain, work)
    }

    /// Tries their failed saves of what `problem` saves again, as
    /// ``LibraryProblems/saveHeld(before:)`` does.
    public func saveHeld(before problem: LibraryProblems.Problem) {
        library.saveHeld(before: problem.owned(by: owner))
    }

    /// Says `sentence`, a note for them alone, while they practice: it
    /// goes as someone else is chosen, and is said once however often it
    /// is told.
    public func tell(_ sentence: String) {
        library.tell(sentence, for: owner)
    }

    /// Says `problem`, whose work failed with `error` where its failure
    /// couldn't be said at once (a take saved off the main actor), for
    /// them, as ``LibraryProblems/say(_:as:failedWith:retry:)`` does. Once
    /// they are removed it goes, and one said after is never kept, so
    /// neither Try Again nor Quit runs `retry` for someone no longer here.
    public func say(
        _ problem: LibraryProblems.Problem, as id: UUID, failedWith error: any Error,
        retry: @escaping @MainActor () throws -> Void
    ) {
        library.say(problem.owned(by: owner), as: id, failedWith: error, retry: retry)
    }
}
