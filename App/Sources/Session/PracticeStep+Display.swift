import Foundation
import Library
import Practice

extension PracticeStep {
    /// What the step works on, in words, beside its kind: "Song A, Chorus",
    /// "Spider", "A minor pentatonic, position 1", "G to D". Nil when the
    /// kind says it all. `pathScale` is the next scale on the person's
    /// path, `on` the day (for the warm-up), `songs` the library.
    func detail(pathScale: ScaleStep?, on day: Date, songs: [Song]) -> String? {
        switch self {
        case .hearIt(let song), .song(let song), .eyesClosed(let song):
            let name =
                songs.first { $0.relativePath == song.path }?.name
                ?? URL(filePath: song.path).lastPathComponent
            return song.part.map { "\(name), \($0.name)" } ?? name
        case .drill(.warmUp):
            return WarmUp.exercise(on: day).title
        case .drill(.scale(.chosen(let step))):
            return step.title
        case .drill(.scale(.nextOnPath)):
            return pathScale?.title ?? "Your scale path"
        case .drill(.changes(.fromSong)):
            return "The song's chords"
        case .drill(.changes(.pair(let change))):
            return "\(change.from.symbol) to \(change.to.symbol)"
        case .tune, .review, .rest:
            return nil
        }
    }

    /// What it works on, by identity, for the journal.
    var item: String? {
        switch self {
        case .drill(.scale(.chosen(let step))): step.id
        case .drill(.changes(.pair(let change))): change.id
        default: nil
        }
    }
}
