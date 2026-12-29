import Library
import Practice

/// Today as previews show it.
extension TodayModel {
    /// Today for `library`'s person, read as the screen reads it, with
    /// `song` and `drills` chosen to work on for `length`.
    static func preview(
        _ library: PreviewLibrary, length: PlannedLength = .unchosen, song: Song? = nil,
        drills: [Drill.Slot] = []
    ) -> TodayModel {
        let model = TodayModel(
            for: library.person, journal: library.journal,
            problems: library.problems.owned(by: nil), preferences: .preview(library),
            defaults: .previews)
        #if DEBUG
            model.readAtOnce()
        #endif
        if let song { model.chooseSong(song.id) }
        for slot in drills { model.setDrill(slot, on: true) }
        model.length = length
        return model
    }
}
