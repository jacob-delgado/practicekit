import Journal
import Library

/// A part of the app that outlives each journal and keeps what is the
/// person practicing's in the one open (the pedals, the preferences):
/// bound to each journal as it opens, before it joins the journal's
/// people, and let go as it closes or another replaces it, so nothing is
/// written to a journal closed.
@MainActor
protocol JournalBound: AnyObject {
    /// Reads and writes through `journal` from now on, saying what fails
    /// in `problems`, its library's.
    func bind(to journal: Journal, problems: LibraryProblems)
    /// The journal closed or is being replaced: nothing is read or
    /// written until the next is bound.
    func unbind()
}
