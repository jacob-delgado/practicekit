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
    /// The section's identity, for a section item.
    var itemSectionID: String? { get set }
    /// The scale's or chord change's id, for a scale or change item.
    var itemID: String? { get set }
}

extension PracticeItemColumns {
    /// The item kept; nil for none.
    var keptItem: PracticeItem? {
        switch itemKindValue.flatMap(PracticeItemKind.init(rawValue:)) {
        case .song: itemSong.map { .song($0.songID) }
        case .section: itemSectionID.map { .section(id: $0) }
        case .scale: itemID.map { .scale(id: $0) }
        case .change: itemID.map { .change(id: $0) }
        case nil: nil
        }
    }
}

extension Journal {
    /// Keeps `item` in `model`'s item columns, its song by its record.
    func keep(_ item: PracticeItem, in model: some PracticeItemColumns) throws {
        switch item {
        case .song(let song):
            model.itemKindValue = PracticeItemKind.song.rawValue
            model.itemSong = try record(of: song)
        case .section(let id):
            model.itemKindValue = PracticeItemKind.section.rawValue
            model.itemSectionID = id
        case .scale(let id):
            model.itemKindValue = PracticeItemKind.scale.rawValue
            model.itemID = id
        case .change(let id):
            model.itemKindValue = PracticeItemKind.change.rawValue
            model.itemID = id
        }
    }
}
