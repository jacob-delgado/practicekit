import Audio
import Pipeline
import PracticeVocabulary
import Testing

struct ExportVariantTests {
    @Test func aSongInItsOwnKeyGetsTwelveFiles() {
        // Act
        let labels = ExportVariant.all(transpose: Semitones(0), speeds: [0.75]).map(\.label)

        // Assert
        #expect(
            labels == [
                "drums+bass",
                "drums+bass+vocals (no guitar)", "drums+bass+vocals (no guitar) @75%",
                "guitar quiet (-12dB)", "guitar quiet (-12dB) @75%",
                "split - guitar L, band R", "split - guitar L, band R @75%",
                "guitar only", "guitar only @75%",
                "guitar+drums", "drums only", "vocals only",
            ])
    }

    @Test func aTransposedSongAddsEveryMixButDrumsOnlyInTheNewKey() {
        // Act
        let variants = ExportVariant.all(transpose: Semitones(1), speeds: [0.75])

        // Assert
        #expect(variants.count == 23)
        #expect(variants.contains { $0.label == "guitar only [+1 semitone] @75%" })
        #expect(!variants.contains { $0.label.hasPrefix("drums only [") })
    }

    @Test func fileNamesAndTitlesCarryTheTempoAtTheirSpeed() throws {
        // Arrange
        let variant = try #require(
            ExportVariant.all(transpose: Semitones(-2), speeds: [0.75]).first {
                $0.label == "guitar only [-2 semitones] @75%"
            })

        // Act
        let tempo = SongTempo(confirmedBPM: 123)
        let file = variant.fileName(title: "Warning", tempo: tempo, fileExtension: "m4a")
        let title = variant.title(song: "Warning", tempo: tempo)

        // Assert
        #expect(file == "Warning - guitar only [-2 semitones] @75% - 92 BPM.m4a")
        #expect(title == "Warning [guitar only [-2 semitones] @75%] (92 BPM)")
    }

    /// A mix's name and title tag give the tempo the app says for its
    /// speed, as the player, the bar and Progress do: the full speed in
    /// whole BPM first, then the speed, never a BPM of their own.
    @Test(arguments: [
        (118.0, 0.75, "Warning - guitar only @75% - 89 BPM.m4a", "(89 BPM)"),
        (74.5, 1.0, "Warning - guitar only - 75 BPM.m4a", "(75 BPM)"),
        (117.7, 0.75, "Warning - guitar only @75% - 89 BPM.m4a", "(89 BPM)"),
    ])
    func aMixsNameGivesTheTempoTheAppSaysAtItsSpeed(
        found: Double, speed: Double, file: String, tag: String
    ) throws {
        // Arrange
        let variant = try #require(
            ExportVariant.all(transpose: Semitones(0), speeds: [0.75]).first {
                $0.recipe.name == "guitar only" && $0.speed == speed
            })

        // Act
        let tempo = SongTempo(foundBPM: found)
        let named = variant.fileName(title: "Warning", tempo: tempo, fileExtension: "m4a")
        let title = variant.title(song: "Warning", tempo: tempo)

        // Assert
        #expect(named == file)
        #expect(title.hasSuffix(tag))
    }

    @Test func aSongWithoutATempoHasNoneInItsName() throws {
        // Arrange
        let variant = try #require(ExportVariant.all(transpose: Semitones(0), speeds: []).first)

        // Act
        let file = variant.fileName(title: "Warning", tempo: SongTempo(), fileExtension: "flac")

        // Assert
        #expect(file == "Warning - drums+bass.flac")
    }

    @Test(arguments: [
        ("Warning - drums+bass.m4a", true), ("Warning - drums+bass - 120 BPM.m4a", true),
        ("Warning (Live) - drums+bass - 120 BPM.m4a", true),
        ("Warning - drums+bass+vocals (no guitar) - 120 BPM.m4a", false),
        ("Warning - drums+bass - 120 BPM.flac", false), ("drums+bass.m4a", false),
    ])
    func filesOfAVariantAreRecognizedAtAnyTempoAndTitle(name: String, matches: Bool) throws {
        // Arrange: the song may have been renamed since its mixes were made
        let variant = try #require(ExportVariant.all(transpose: Semitones(0), speeds: []).first)

        // Act
        let recognized = variant.names(name, fileExtension: "m4a")

        // Assert
        #expect(recognized == matches)
    }

    /// A mix's title tag gives back its song's title, less the label and
    /// tempo export added, for Add Again to name a song whose journal
    /// record is gone; a tag that isn't a mix's gives none.
    @Test(arguments: [
        ("Harbor Road [guitar only] (90 BPM)", "Harbor Road"),
        ("Harbor Road [guitar only [+1 semitone] @75%] (68 BPM)", "Harbor Road"),
        ("Low [Live] [drums+bass+vocals (no guitar)]", "Low [Live]"),
        ("Harbor Road", nil), ("Harbor Road [acoustic]", nil), ("[guitar only]", nil),
    ])
    func aMixsTitleTagGivesBackItsSongsTitle(tag: String, title: String?) {
        // Act
        let found = ExportVariant.songTitle(ofTitleTag: tag)

        // Assert
        #expect(found == title)
    }

    /// A mix's album tag gives back its song's album, and no album for a
    /// song that had none, as export tags that "Practice".
    @Test(
        arguments: [
            (nil, "Practice (Practice Tracks)"), ("Low Water", "Low Water (Practice Tracks)"),
        ] as [(String?, String)])
    func aMixsAlbumTagGivesBackItsSongsAlbum(album: String?, tag: String) {
        // Act
        let made = ExportVariant.albumTag(of: album)
        let found = ExportVariant.album(ofTag: made)

        // Assert
        #expect(made == tag)
        #expect(found == album)
    }
}
