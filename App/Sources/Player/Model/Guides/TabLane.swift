import Foundation
import Library
import Observation
import Tabs

/// The song's tab, as the player shows it: imported from a Guitar Pro 7/8
/// or MusicXML file, one part of it, laid over the song from where bar 1
/// starts, kept beside the song.
@MainActor
@Observable
final class TabLane {
    /// The song's folder, where the tab is kept.
    let folder: URL
    /// The song's name, as a save that failed is said.
    private let name: String
    /// The setting: the file, the part and where bar 1 starts.
    private(set) var setting: SongTab?
    /// The file's parts.
    private(set) var parts: [Tab] = []
    /// The part chosen, laid over the song.
    private(set) var sync: TabSync?
    /// Whether the tab shows under the waveform (View › Show Tab).
    var isShown = false
    /// Whether a tab file is being chosen to import (File › Import Tab…).
    var isChoosingFile = false
    /// What went wrong, while it says something.
    private(set) var problem: String?
    /// The player's reads of the song's files: a tab it couldn't read is
    /// never imported over.
    @ObservationIgnored private let reads: SongFileReads
    /// The song's beats in seconds, which the tab follows.
    var beats: [Double] = [] {
        didSet { place() }
    }

    init(folder: URL, name: String, reads: SongFileReads) {
        self.folder = folder
        self.name = name
        self.reads = reads
    }

    /// Reads the tab kept beside the song.
    func read() throws(SongFile.Failure) {
        setting = try SongTab.load(from: folder)
        if let setting {
            do {
                parts = try setting.tabs(in: folder)
            } catch {
                problem =
                    "The tab beside the song couldn't be read. Choose Import Tab Again… to bring it in again."
            }
        }
        place()
    }

    /// The part shown.
    var tab: Tab? {
        guard let setting, parts.indices.contains(setting.part) else { return nil }
        return parts[setting.part]
    }

    /// Imports the tab file at `url`, bar 1 on the song's first beat; not
    /// over a tab that couldn't be read, which is said, as importing would
    /// erase where its bar 1 starts and which part was chosen.
    func importTab(from url: URL) {
        guard reads.allowsChange(to: SongTab.url(in: folder), .isNotMade) else { return }
        let opened = url.startAccessingSecurityScopedResource()
        defer { if opened { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url, options: .mappedIfSafe)
            var (adopted, parts) = try SongTab.adopt(
                data, named: url.lastPathComponent, in: folder)
            adopted.start = beats.first ?? 0
            self.parts = parts
            change { $0 = adopted }
        } catch let failure as TabFile.Failure {
            problem = Self.describe(failure)
        } catch {
            problem = "That file couldn't be read."
        }
    }

    /// Shows part `index` of the file.
    func choosePart(_ index: Int) {
        guard parts.indices.contains(index) else { return }
        change { $0?.part = index }
    }

    /// Bar 1 starts at `time` in the song.
    func startBar1(at time: Double) {
        change { $0?.start = max(time, 0) }
    }

    /// The song's beats to each of the tab's quarter notes.
    func setBeatsPerQuarter(_ beats: Double) {
        change { $0?.beatsPerQuarter = beats }
    }

    /// Removes the song's tab.
    func remove() {
        do {
            try SongTab.remove(from: folder)
        } catch {
            problem = "The tab couldn't be removed from beside the song."
            return
        }
        setting = nil
        parts = []
        place()
    }

    /// Changes the setting with `edit` and saves it through the window's
    /// notice, which says a save that failed, with Try Again, so Quit
    /// asks before it is lost.
    private func change(_ edit: (inout SongTab?) -> Void) {
        edit(&setting)
        if let setting {
            let saved = reads.save("tab", ofSong: name, file: SongTab.url(in: folder)) { [folder] in
                try setting.save(to: folder)
            }
            if saved { problem = nil }
        }
        place()
    }

    private func place() {
        guard let tab, let setting else {
            sync = nil
            return
        }
        sync = TabSync(
            tab: tab, start: setting.start, beats: beats, beatsPerQuarter: setting.beatsPerQuarter)
    }

    private static func describe(_ failure: TabFile.Failure) -> String {
        switch failure {
        case .unsupported:
            "Only Guitar Pro 7 and 8 (.gp) and MusicXML files can be imported. Open an older Guitar Pro file (.gp5, .gpx) in MuseScore (free) and export it as MusicXML, then import that."
        case .unreadable: "That file is damaged, or isn't what its name says."
        case .noTab: "That score has no part written as tab."
        case .tooLarge: "That file holds far more than a song's tab."
        }
    }
}
