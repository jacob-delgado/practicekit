import Foundation
import PracticeVocabulary

/// The rigs chosen for a song's sections, kept beside it in
/// `sections.json`, while the journal keeps the sections themselves.
extension SectionRigs {
    /// The file in a song's folder.
    public static func url(in songFolder: URL) -> URL {
        songFolder.appending(path: "sections.json")
    }

    /// The rigs saved for the song in `songFolder`; none when none were
    /// saved. A damaged file is set aside (``SongFile/read(_:from:decoder:)``).
    public static func load(from songFolder: URL) throws(SongFile.Failure) -> SectionRigs {
        try SongFile.read(SavedRigs.self, from: url(in: songFolder))?.rigs ?? SectionRigs()
    }

    /// Saves the rigs beside the song, replacing the file atomically.
    public func save(to songFolder: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(SavedRigs(self)).write(to: Self.url(in: songFolder), options: .atomic)
    }
}

/// The rigs as `sections.json` keeps them: a slot no rig has makes the
/// file damaged, read so.
private struct SavedRigs: Codable {
    var slots: [UUID: RigSlot]
    var rigSwitching: SectionRigs.RigSwitching?

    init(_ rigs: SectionRigs) {
        slots = Dictionary(uniqueKeysWithValues: rigs.slots.map { ($0.key.uuid, $0.value) })
        rigSwitching = rigs.rigSwitching == .bySection ? nil : rigs.rigSwitching
    }

    /// The rigs it keeps.
    var rigs: SectionRigs {
        SectionRigs(
            slots: Dictionary(uniqueKeysWithValues: slots.map { (SectionID($0.key), $0.value) }),
            rigSwitching: rigSwitching ?? .bySection)
    }
}
