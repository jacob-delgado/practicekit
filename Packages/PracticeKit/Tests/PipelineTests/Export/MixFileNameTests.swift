import Pipeline
import Testing

/// What an exported mix's file is called, whatever its song's title.
struct MixFileNameTests {
    @Test(arguments: [
        ("AC/DC", "AC-DC - drums only - 120 BPM.m4a"),
        ("Time: Live", "Time- Live - drums only - 120 BPM.m4a"),
        ("../x", "-x - drums only - 120 BPM.m4a"),
        (".x", "x - drums only - 120 BPM.m4a"),
    ])
    func aTitleIsMadeSafeForAFileName(title: String, name: String) {
        // Act
        let made = MixFileName.name(
            title: title, label: "drums only", bpm: 120, fileExtension: "m4a")

        // Assert
        #expect(made == name)
    }

    @Test func aLongTitleIsShortenedToFitTheDisksLimit() {
        // Arrange: three hundred letters, each two bytes
        let title = String(repeating: "é", count: 300)

        // Act
        let made = MixFileName.name(
            title: title, label: "drums only", bpm: 120, fileExtension: "m4a")

        // Assert: within 255 bytes, its variant and tempo whole
        #expect(made.utf8.count <= 255)
        #expect(made.utf8.count > 250)
        #expect(made.hasSuffix(" - drums only - 120 BPM.m4a"))
        #expect(made.hasPrefix("ééé"))
    }

    @Test func aMixWithoutATempoHasNoneInItsName() {
        // Act
        let made = MixFileName.name(
            title: "Warning", label: "drums+bass", bpm: nil, fileExtension: "flac")

        // Assert
        #expect(made == "Warning - drums+bass.flac")
    }
}
