import Foundation
import PracticeVocabulary

/// What kind of practice item a model keeps, in its item columns.
enum PracticeItemKind: String, CaseIterable {
    case song, section, scale, change
}

/// A model that keeps one practice item in four columns: its kind, and
/// the one column that kind names. A goal and a reviewer's suggested goal
/// keep theirs alike.
protocol PracticeItemColumns: AnyObject {
    /// The item's kind, as a ``PracticeItemKind`` raw value; nil for none.
    var itemKindValue: String? { get set }
    /// The song, for a song item.
    var itemSong: SongRecord? { get set }
    /// The section, for a section item.
    var itemSection: SectionRecord? { get set }
    /// The scale's or chord change's id, for a scale or change item.
    var itemID: String? { get set }
}

extension PracticeItemColumns {
    /// The item kept; nil for none.
    var keptItem: PracticeItem? {
        switch itemKindValue.flatMap(PracticeItemKind.init(rawValue:)) {
        case .song: itemSong.map { .song($0.songID) }
        case .section: itemSection.map { .section(id: $0.sectionID) }
        case .scale: itemID.map { .scale(id: $0) }
        case .change: itemID.map { .change(id: $0) }
        case nil: nil
        }
    }
}

extension Journal {
    /// Keeps `item` in `model`'s item columns, its song or section by its
    /// record: one the journal doesn't know is refused
    /// (``Failure/songUnknown``, ``Failure/sectionUnknown``), and so is a
    /// section of a song not ready, as the song itself is. A retired
    /// section is kept, as history goes on naming it.
    func keep(_ item: PracticeItem, in model: some PracticeItemColumns) throws {
        switch item {
        case .song(let song):
            model.itemKindValue = PracticeItemKind.song.rawValue
            model.itemSong = try record(of: song)
        case .section(let id):
            guard let section = try sectionRecord(id) else { throw Failure.sectionUnknown }
            guard section.song.state == .ready else { throw Failure.songUnknown }
            model.itemKindValue = PracticeItemKind.section.rawValue
            model.itemSection = section
        case .scale(let id):
            model.itemKindValue = PracticeItemKind.scale.rawValue
            model.itemID = id
        case .change(let id):
            model.itemKindValue = PracticeItemKind.change.rawValue
            model.itemID = id
        }
    }
}
