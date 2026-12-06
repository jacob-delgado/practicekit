import Foundation
import Library
import Tabs
import Testing

struct TabSyncTests {
    /// Two bars of 4/4: a note on each beat of bar 1, one whole note in
    /// bar 2, which repeats.
    private static let tab = Tab(
        title: "", part: "", tuning: Tab.standard, tempo: 120,
        bars: [
            .init(notes: (0..<4).map { .init(string: 0, fret: $0, start: Double($0), length: 1) }),
            .init(notes: [.init(string: 1, fret: 7, start: 0, length: 4)], endsRepeat: 2),
        ])

    @Test func withoutBeatsTheTabKeepsItsOwnTempo() {
        // Act: 120 quarters a minute from 2 seconds in
        let sync = TabSync(tab: Self.tab, start: 2, beats: [])

        // Assert: half a second a quarter; the repeat plays both bars again
        #expect(sync.bars.map(\.number) == [1, 2, 1, 2])
        #expect(sync.bars.map(\.start) == [2, 4, 6, 8])
        #expect(sync.bars[0].notes.map(\.start) == [2, 2.5, 3, 3.5])
    }

    @Test func quarterNotesFollowTheSongsBeatsAsItSpeedsUp() {
        // Arrange: beats every 0.6 s, then every 0.4 s from the fifth
        let beats = [1.0, 1.6, 2.2, 2.8, 3.4, 3.8, 4.2, 4.6, 5.0]

        // Act
        let sync = TabSync(tab: Self.tab, start: 1, beats: beats)

        // Assert: bar 1 on the first four beats, bar 2 on the next four
        #expect(sync.bars[0].notes.map(\.start) == [1.0, 1.6, 2.2, 2.8])
        #expect(sync.bars[1].start == 3.4)
        #expect(abs(sync.bars[1].end - 5.0) < 1e-9)
    }

    @Test func bar1SnapsToTheBeatAtTheStartChosen() {
        // Act: started a little before the beat at 2.0
        let sync = TabSync(tab: Self.tab, start: 1.97, beats: [1, 1.5, 2, 2.5, 3, 3.5])

        // Assert
        #expect(sync.bars[0].start == 2)
    }

    @Test func pastTheLastBeatTimeGoesOnAtTheSamePace() {
        // Act
        let sync = TabSync(tab: Self.tab, start: 0, beats: [0, 0.5, 1, 1.5])

        // Assert: bar 2 ends 8 quarters in, at 4 s
        #expect(abs(sync.bars[1].end - 4) < 1e-9)
    }

    @Test func songBeatsTwiceAsFastAsTheTabsQuartersCanBeMatched() {
        // Act
        let sync = TabSync(
            tab: Self.tab, start: 0, beats: stride(from: 0, to: 20, by: 0.25).map { $0 },
            beatsPerQuarter: 2)

        // Assert: a quarter is two beats, half a second
        #expect(sync.bars[0].notes.map(\.start) == [0, 0.5, 1, 1.5])
    }

    @Test func theBarAtATimeAndLoopsByBarNumber() {
        // Arrange
        let sync = TabSync(tab: Self.tab, start: 0, beats: [])

        // Act & Assert: 2 s a bar
        #expect(sync.bar(at: 0) == 0)
        #expect(sync.bar(at: 4.5) == 2)
        #expect(sync.bar(at: 100) == nil)
        #expect(sync.span(fromBar: 1, toBar: 2) == 0...4)
        #expect(sync.span(fromBar: 2, toBar: 9) == nil)
    }
}

struct SongTabTests {
    @Test func anImportedTabIsKeptBesideTheSongWithItsSetting() throws {
        // Arrange
        let song = FileManager.default.temporaryDirectory.appending(path: "SongTab-\(UUID())")
        try FileManager.default.createDirectory(at: song, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: song) }
        let data = Data(MusicXMLTests.riff.utf8)

        // Act
        var (setting, tabs) = try SongTab.adopt(data, named: "My Riff.musicxml", in: song)
        setting.start = 12.5
        try setting.save(to: song)

        // Assert
        #expect(tabs.count == 1)
        #expect(try SongTab.load(from: song) == setting)
        #expect(try SongTab.load(from: song)?.tabs(in: song) == tabs)
        try SongTab.remove(from: song)
        #expect(try SongTab.load(from: song) == nil)
        #expect(!FileManager.default.fileExists(atPath: song.appending(path: "tab.musicxml").path))
    }

    @Test func aFileThatIsntATabIsNeverKept() throws {
        // Arrange
        let song = FileManager.default.temporaryDirectory.appending(path: "SongTab-\(UUID())")
        try FileManager.default.createDirectory(at: song, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: song) }

        // Act & Assert
        #expect(throws: TabFile.Failure.unreadable) {
            try SongTab.adopt(Data("nope".utf8), named: "x.musicxml", in: song)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: song.path).isEmpty)
    }

    @Test func aDamagedSettingIsSetAsideAndSaid() throws {
        // Arrange
        let song = FileManager.default.temporaryDirectory.appending(path: "SongTab-\(UUID())")
        try FileManager.default.createDirectory(at: song, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: song) }
        try Data("{not json".utf8).write(to: song.appending(path: "tab.json"))

        // Act & Assert
        #expect(throws: SongFile.Failure.damaged(setAside: "tab.damaged.json")) {
            try SongTab.load(from: song)
        }
    }
}
