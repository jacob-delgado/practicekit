import PracticeVocabulary

extension JournalRead where Value == ChordTimeline? {
    /// Corrects the chords read with `change`, none yet starting as a
    /// person's added, and returns them corrected, for the journal to
    /// keep, with what the correction changed, measured on the chords
    /// read, for Edit › Undo to take out only that. Throws ``NotRead``
    /// while unread, changing nothing: an Edit measured from the chords
    /// seen before a read, none, would bring every chord the read found,
    /// and its Undo would take them all out.
    public mutating func correct(
        _ change: (inout ChordTimeline) -> Void
    ) throws(NotRead) -> (corrected: ChordTimeline, edit: ChordTimeline.Edit) {
        guard case .read(let timeline) = self else { throw NotRead() }
        var corrected = timeline ?? ChordTimeline(source: .added)
        let edit = corrected.edit(change)
        self = .read(corrected)
        return (corrected, edit)
    }
}
