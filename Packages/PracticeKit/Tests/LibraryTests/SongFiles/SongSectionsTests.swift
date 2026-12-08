import Foundation
import Library
import Testing

struct SongSectionsTests {
    @Test func sectionsKeepSongOrderWhateverOrderTheyAreAdded() {
        // Arrange
        var sections = SongSections()

        // Act
        sections.add(SongSection(name: "Chorus", start: 40, end: 60))
        sections.add(SongSection(name: "Verse", start: 10, end: 40))

        // Assert
        #expect(sections.all.map(\.name) == ["Verse", "Chorus"])
    }

    @Test(arguments: [
        (10.0...40.0, "Verse"), (40.001...59.999, "Chorus"),
        // a beat early for the pickup, a bar late to land: still the chorus
        (39.5...61.9, "Chorus"),
        // more than a bar early, or short of an edge: a plain loop
        (37.0...60.0, nil), (12.0...40.0, nil), (40.0...58.0, nil),
        // over both
        (10.0...60.0, nil),
    ])
    func aLoopIsTheSectionItSpansToWithinABarPastEachEdge(
        loop: ClosedRange<Double>, section: String?
    ) {
        // Arrange: two-second bars
        let sections = SongSections([
            SongSection(name: "Verse", start: 10, end: 40),
            SongSection(name: "Chorus", start: 40, end: 60),
        ])

        // Act
        let spanned = sections.section(spanning: loop, leeway: 2)

        // Assert
        #expect(spanned?.name == section)
    }

    @Test func aLoopOverASuggestionAndTheSectionSavedFromItIsTheSaved() {
        // Arrange: a suggested "Chorus?", then the loop over it saved
        let sections = SongSections([
            SongSection(name: "Chorus?", start: 40, end: 60, isConfirmed: false),
            SongSection(name: "Chorus", start: 40, end: 60),
        ])

        // Act
        let spanned = sections.section(spanning: 40...60, leeway: 2)

        // Assert
        #expect(spanned?.name == "Chorus")
    }

    @Test func theSectionPlayingIsFoundByTime() {
        // Arrange
        let sections = SongSections([
            SongSection(name: "Verse", start: 10, end: 40),
            SongSection(name: "Chorus", start: 40, end: 60),
        ])

        // Act
        let playing = [5.0, 20, 45].map { sections.section(at: $0)?.name }

        // Assert
        #expect(playing == [nil, "Verse", "Chorus"])
    }

    @Test func aSectionDrawnBackwardsIsPutTheRightWayRound() {
        // Act
        let section = SongSection(name: "Solo", start: 90, end: 70)

        // Assert
        #expect(section.range == 70...90)
    }

    @Test func renamingAndRemovingWorkByIdentity() {
        // Arrange
        let verse = SongSection(name: "Verse", start: 10, end: 40)
        var sections = SongSections([verse, SongSection(name: "Chorus", start: 40, end: 60)])
        var renamed = verse
        renamed.name = "Verse 1"

        // Act
        sections.update(renamed)
        let afterRename = sections.all.map(\.name)
        sections.remove(verse.id)

        // Assert
        #expect(afterRename == ["Verse 1", "Chorus"])
        #expect(sections.all.map(\.name) == ["Chorus"])
    }

    @Test func sectionsAreSavedBesideTheSong() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let sections = SongSections([
            SongSection(name: "Chorus?", start: 40, end: 60, isConfirmed: false)
        ])

        // Act
        try sections.save(to: folder.url)

        // Assert
        #expect(try SongSections.load(from: folder.url) == sections)
        #expect(
            try SongSections.load(from: folder.url.appending(path: "nothing")) == SongSections())
    }

    @Test func eachSectionCanHaveItsOwnRig() {
        // Arrange: verse on Clean (A), chorus on Crunch (B)
        var verse = SongSection(name: "Verse", start: 0, end: 30)
        verse.rigSlot = 0
        var chorus = SongSection(name: "Chorus", start: 30, end: 60)
        chorus.rigSlot = 1
        let sections = SongSections([verse, chorus, SongSection(name: "Solo", start: 60, end: 90)])

        // Act
        let slots = [10.0, 45, 75].map { sections.rigSlot(at: $0) }

        // Assert: the solo has no rig, so the rig stays as it is
        #expect(slots == [0, 1, nil])
    }

    @Test func switchingWithAPedalIgnoresTheSectionsRigs() {
        // Arrange
        var verse = SongSection(name: "Verse", start: 0, end: 30)
        verse.rigSlot = 2
        var sections = SongSections([verse])

        // Act
        sections.rigSwitching = .withPedal

        // Assert
        #expect(sections.rigSlot(at: 10) == nil)
    }

    @Test func sectionRigsSurviveSavingAndAnOlderFileStillOpens() throws {
        // Arrange
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "SectionRigs-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        var verse = SongSection(name: "Verse", start: 0, end: 30)
        verse.rigSlot = 3
        var sections = SongSections([verse])
        sections.rigSwitching = .withPedal
        let old =
            #"{"all":[{"id":"\#(UUID().uuidString)","name":"Intro","start":0,"end":5,"isConfirmed":true}]}"#

        // Act
        try sections.save(to: folder)
        let saved = try SongSections.load(from: folder)
        try Data(old.utf8).write(to: SongSections.url(in: folder))
        let older = try SongSections.load(from: folder)

        // Assert
        #expect(saved == sections)
        #expect(older.all.map(\.name) == ["Intro"])
        #expect(older.all.first?.rigSlot == nil)
        #expect(older.rigSwitching == .bySection)
    }

    @Test func theNextSectionToChangeTheRigIsFoundAhead() {
        // Arrange: verse on A, chorus on B from 30 s
        var verse = SongSection(name: "Verse", start: 0, end: 30)
        verse.rigSlot = 0
        var chorus = SongSection(name: "Chorus", start: 30, end: 60)
        chorus.rigSlot = 1
        let sections = SongSections([verse, chorus])

        // Act
        let soon = sections.nextRigChange(after: 22, within: 10, from: 0)
        let tooFar = sections.nextRigChange(after: 10, within: 10, from: 0)
        let sameRig = sections.nextRigChange(after: 22, within: 10, from: 1)

        // Assert: the chorus, 8 s ahead; nothing 20 s ahead or on the same rig
        #expect(soon?.name == "Chorus")
        #expect(tooFar == nil)
        #expect(sameRig == nil)
    }
}
