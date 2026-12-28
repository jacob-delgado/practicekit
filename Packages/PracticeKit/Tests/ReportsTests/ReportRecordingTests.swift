import Foundation
import PracticeVocabulary
import Reports
import Testing
import Theory

/// How a shared take says the song played as it was recorded.
struct ReportRecordingTests {
    private static let song = PracticeReport.Song(id: SongID(), name: "Song A")

    @Test(arguments: [
        (1.0, KeyShift.none, ""),
        (0.75, KeyShift.none, " at 75%"),
        (1.0, KeyShift.up(2), ", with Key a whole step up"),
        (0.75, KeyShift.down(1), " at 75%, with Key a half step down"),
    ])
    func aTakeSaysTheSpeedAndKeyItWasRecordedAt(speed: Double, key: KeyShift, said: String) {
        // Arrange
        let recording = PracticeReport.Recording(
            song: Self.song, recordedAt: .now, speed: speed, keyShift: key)

        // Act & Assert
        #expect(recording.asPlayed == said)
    }

    @Test func aTakesKeyComesBackFromItsFile() throws {
        // Arrange
        let recording = PracticeReport.Recording(
            song: Self.song, recordedAt: Date(timeIntervalSince1970: 1_796_040_000), speed: 1,
            keyShift: .down(3))

        // Act
        let read = try JSONDecoder().decode(
            PracticeReport.Recording.self, from: JSONEncoder().encode(recording))

        // Assert
        #expect(read == recording)
        #expect(read.keyShift == .down(3))
    }
}
