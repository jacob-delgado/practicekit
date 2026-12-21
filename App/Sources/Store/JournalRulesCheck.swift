#if DEBUG
    @_spi(JournalInvariants) import Journal

    /// The check, in a debug build, that a journal just opened keeps the
    /// rules its rows keep that count rows
    /// (`Journal.openingInvariantViolations()`): a row breaking one is the
    /// app's mistake, so the build stops there, having logged each rule
    /// broken. The rules that walk a history row by row, seconds on a
    /// decade of practice, are the tests' to check.
    enum JournalRulesCheck {
        /// Checks `journal`, reporting each rule it breaks as a mistake.
        @MainActor
        static func run(on journal: Journal) {
            let broken: [InvariantViolation]
            do {
                broken = try journal.openingInvariantViolations()
            } catch {
                Mistake.report("The journal's rules couldn't be read: \(error)")
                return
            }
            guard !broken.isEmpty else { return }
            Mistake.report(
                "The journal breaks its rules: "
                    + broken.map { "\($0.rule) in \($0.rows) rows" }.joined(separator: "; "))
        }
    }
#endif
