import Foundation
import Library
import Testing
import Theory

struct SongTuningTests {
    @Test(arguments: [
        (1, GuitarTuning.halfStepDown, 0), (2, .wholeStepDown, 0), (3, .cSharpStandard, 0),
        (-2, .standard, 2),
    ])
    func oldTransposeRulesBecomeTunings(rule: Int, tuning: GuitarTuning, capo: Int) {
        // Act
        let song = SongTuning(fromRule: rule)

        // Assert
        #expect(song.tuning == tuning)
        #expect(song.recordedCapo == capo)
    }

    @Test(arguments: [
        (GuitarTuning.halfStepDown, 0, 0, 1), (.halfStepDown, 0, 2, 3), (.standard, 2, 0, -2),
        (.wholeStepDown, 0, 0, 2),
    ])
    func standardTuningMatchesTheSongsShapesAfterAShift(
        tuning: GuitarTuning, recordedCapo: Int, capo: Int, shift: Int
    ) {
        // Act & Assert: a capo on your guitar raises it, so the song goes up too
        #expect(
            SongTuning(tuning: tuning, recordedCapo: recordedCapo).standardShift(capo: capo)
                == shift
        )
    }

    @Test func dropAndOpenTuningsCanOnlyBeMatchedByRetuning() {
        // Act & Assert
        #expect(SongTuning(tuning: .dropD).standardShift() == nil)
    }

    @Test func anOldTransposeFileIsReadOnceIntoTheSongsTuning() throws {
        // Arrange
        let library = try TemporaryFolder()
        defer { library.remove() }
        let song = library.url.appending(path: "Warning")
        try FileManager.default.createDirectory(at: song, withIntermediateDirectories: true)
        try Data("+1 | Warning\n".utf8).write(to: library.url.appending(path: "transpose.txt"))

        // Act
        let first = try SongTuning.resolve(
            songFolder: song, relativePath: "Warning", libraryFolder: library.url)
        try FileManager.default.removeItem(at: library.url.appending(path: "transpose.txt"))
        let again = try SongTuning.resolve(
            songFolder: song, relativePath: "Warning", libraryFolder: library.url)

        // Assert: kept beside the song, so the file isn't needed again
        #expect(first.tuning == .halfStepDown)
        #expect(again == first)
    }

    @Test func aSongWithNothingSavedIsInStandardTuning() throws {
        // Arrange
        let library = try TemporaryFolder()
        defer { library.remove() }

        // Act
        let tuning = try SongTuning.resolve(
            songFolder: library.url.appending(path: "Song"), relativePath: "Song",
            libraryFolder: library.url)

        // Assert
        #expect(tuning == SongTuning())
    }

    @Test func anOldTransposeFileThatCantBeReadIsSaid() throws {
        // Arrange: a folder stands where the file would be
        let library = try TemporaryFolder()
        defer { library.remove() }
        try FileManager.default.createDirectory(
            at: library.url.appending(path: "transpose.txt"), withIntermediateDirectories: true)

        // Act & Assert
        #expect(throws: (any Error).self) {
            try SongTuning.resolve(
                songFolder: library.url.appending(path: "Song"), relativePath: "Song",
                libraryFolder: library.url)
        }
    }

    @Test func aTuningFoundInTheOldFileThatCantBeSavedIsSaid() throws {
        // Arrange: the song's folder is gone, so nothing can be saved in it
        let library = try TemporaryFolder()
        defer { library.remove() }
        try Data("+1 | Warning\n".utf8).write(to: library.url.appending(path: "transpose.txt"))

        // Act & Assert
        #expect(throws: (any Error).self) {
            try SongTuning.resolve(
                songFolder: library.url.appending(path: "Warning"), relativePath: "Warning",
                libraryFolder: library.url)
        }
    }
}
