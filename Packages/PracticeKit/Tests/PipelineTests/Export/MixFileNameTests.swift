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

    /// A mix's file name gives back its song's title, as the name made it,
    /// whichever variant, key and speed it is, for Add Again to name a
    /// song whose journal record is gone.
    @Test(arguments: [
        ("Harbor Road - guitar only - 90 BPM.flac", "Harbor Road"),
        ("Harbor Road - drums+bass+vocals (no guitar) [+2 semitones] @75%.wav", "Harbor Road"),
        ("AC-DC - split - guitar L, band R @50% - 60 BPM.m4a", "AC-DC"),
        ("Live - guitar only - Encore - drums+bass.mp3", "Live - guitar only - Encore"),
    ])
    func aMixsNameGivesBackItsSongsTitle(name: String, title: String) {
        // Act
        let found = MixFileName.songTitle(ofFileName: name)

        // Assert
        #expect(found == title)
    }

    /// A file named like no mix gives no title.
    @Test(arguments: [
        "Harbor Road.flac", "Harbor Road - acoustic only.flac", " - guitar only.m4a",
        "Harbor Road - guitar only - fast.flac",
    ])
    func aNameOfNoMixGivesNoTitle(name: String) {
        // Act
        let found = MixFileName.songTitle(ofFileName: name)

        // Assert
        #expect(found == nil)
    }
}
