import Analysis
import AudioEngine
import Foundation
import Journal
import Library
import PracticeVocabulary
import SwiftUI
import Tabs
import Theory

/// Sample data for the player's previews: a song of 3:24 with a made-up
/// shape for each stem, and its sections.
extension PlayerModel {
    /// The song's length in the previews.
    static let previewSeconds = 204.0

    /// `song` loaded with sample shapes and `sections`, a solo among them
    /// on rig B, its player doing what `playback` says, with no sound
    /// following it, `practicing` practicing, or nobody with nil.
    static func preview(
        _ song: Song = PreviewLibrary.typicalSong, sections: [SongSection] = previewSections,
        problems: LibraryProblems = LibraryProblems(), playback: SongPlayback = .paused(.off),
        practicing: LibraryProblems.Owner? = PreviewLibrary.practicing
    ) -> PlayerModel {
        loaded(
            song, problems: problems, stemPeaks: previewStemPeaks,
            durationSeconds: previewSeconds, sections: sections,
            rigs: previewRigs(for: sections), playback: playback, practicing: practicing)
    }

    /// `song` as it is while its stems load, nothing yet to play: no
    /// preview loads it.
    static func previewLoading(_ song: Song = PreviewLibrary.typicalSong) -> PlayerModel {
        PlayerModel(
            song: song, stems: PreviewLibrary.stems(in: song.folder),
            journal: PreviewLibrary.inMemoryJournal(), problems: LibraryProblems(),
            person: nil, practicing: PreviewLibrary.practicing, takeRows: .onDisk(),
            preferences: PreferencesModel())
    }

    /// Each solo of `sections` on rig B, as the sample song plays it.
    private static func previewRigs(for sections: [SongSection]) -> SectionRigs {
        var rigs = SectionRigs()
        for solo in sections where solo.name == "Solo" { rigs.setSlot(.rigB, of: solo.id) }
        return rigs
    }

    /// The sample song loaded, as ``preview(_:sections:problems:)``, from a
    /// folder of its own named `name` in the temporary folder, emptied
    /// first so each render starts the same, `tab` its tab. `write` puts
    /// files beside the song (its tab's), which the player reads as it
    /// reads a real song's, and the song's own saves land there too. A file that
    /// can't be written is kept in the model's problems, which a preview
    /// shows with ``showingProblems(of:)``.
    static func preview(
        withFilesIn name: String, tab: AdoptedTab? = nil,
        write: @escaping @MainActor (URL) throws -> Void = { _ in }
    ) -> PlayerModel {
        let files = FileManager.default
        let typical = PreviewLibrary.typicalSong
        let folder = files.temporaryDirectory.appending(
            path: "PracticeKit Previews/\(name)/Songs/\(typical.id.folderName)",
            directoryHint: .isDirectory)
        let problems = LibraryProblems()
        problems.attempt(.couldNot("write the files of the \(name) preview")) {
            if files.fileExists(atPath: folder.path(percentEncoded: false)) {
                try files.removeItem(at: folder)
            }
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
            try write(folder)
        }
        var facts = typical.facts
        facts.tab = tab
        return preview(
            Song(id: typical.id, folder: folder, stems: typical.stems, facts: facts),
            problems: problems)
    }

    /// The sample song with ``previewTab`` as its tab, bar 1 at the start,
    /// as ``preview(withFilesIn:tab:write:)`` makes it: its file beside the
    /// song, or, unless `keepingItsFile`, gone since it was adopted.
    static func preview(withTabIn name: String, keepingItsFile: Bool = true) -> PlayerModel {
        let tab = AdoptedTab()
        return preview(withFilesIn: name, tab: tab) { folder in
            guard keepingItsFile else { return }
            let opened = try OpenedTabFile(Data(previewTab.utf8), named: "Harbor Road.musicxml")
            try SongTab.adopt(opened, as: tab, replacing: nil, in: folder) {}
        }
    }

    /// The sample song's beats: 92 a minute, from the start.
    static var previewBeats: [Double] {
        Array(stride(from: 0, to: previewSeconds, by: 60 / 92.0))
    }

    /// G, D, E minor and C, a bar each, through the song, as corrected by
    /// ear: the chords ``previewTab`` picks.
    static var previewChords: ChordTimeline {
        let bar = 4 * 60 / 92.0
        let progression = [
            Chord(root: PitchClass(7), quality: .major),
            Chord(root: PitchClass(2), quality: .major),
            Chord(root: PitchClass(4), quality: .minor),
            Chord(root: PitchClass(0), quality: .major),
        ]
        let changes = stride(from: 0, to: previewSeconds, by: bar).enumerated().map {
            ChordTimeline.Change(time: $1, chord: progression[$0 % progression.count])
        }
        return ChordTimeline(changes: changes, source: .corrected)
    }

    /// Keeps `chords` as the song's in its journal, from where `chords`
    /// says they came: found, found and corrected by ear, or added by
    /// hand; and reads them into the chord lane, as the song opening does;
    /// returns the player, for a preview to show.
    func keepingChords(_ chords: ChordTimeline) -> PlayerModel {
        let (journal, id) = (journal, song.id)
        problems.attempt(.couldNot("keep the preview's chords")) {
            if chords.source != .added { try journal.keepFoundChords(chords.changes, of: id) }
            if chords.source != .found { try journal.correctChords(chords, of: id) }
        }
        chordLane.read()
        return self
    }

    /// Keeps `lyrics` as the song's in its journal, and reads them into the
    /// lyrics lane, as the song opening does; returns the player, for a
    /// preview to show.
    func keepingLyrics(_ lyrics: SongLyrics) -> PlayerModel {
        let (journal, id) = (journal, song.id)
        problems.attempt(.couldNot("keep the preview's lyrics")) {
            try journal.keepLyrics(lyrics, of: id)
        }
        lyricsLane.read()
        return self
    }

    /// The guitar part's first two bars, as the notes found in it: the
    /// G and D bars of ``previewTab``, a downbeat louder than the rest.
    static var previewNoteRoll: NoteRoll {
        let eighth = 30 / 92.0
        let riff = [43, 50, 55, 59, 67, 59, 55, 50, 50, 57, 66, 62, 66, 62, 57, 50]
        return NoteRoll(
            notes: riff.enumerated().map { index, midi in
                let start = Double(index) * eighth
                return NoteRoll.Note(
                    midi: midi, start: start, end: start + eighth * 0.9,
                    strength: index.isMultiple(of: 8) ? 1 : 0.6)
            })
    }

    /// The same riff as a MusicXML tab, four bars in standard tuning: G, D,
    /// E minor and C picked as eighth notes.
    static let previewTab = """
        <?xml version="1.0" encoding="UTF-8"?>
        <score-partwise version="4.0">
          <work><work-title>Harbor Road</work-title></work>
          <part-list><score-part id="P1"><part-name>Guitar</part-name></score-part></part-list>
          <part id="P1">
            <measure number="1">
              <attributes>
                <divisions>2</divisions>
                <time><beats>4</beats><beat-type>4</beat-type></time>
                <staff-details>
                  <staff-lines>6</staff-lines>
                  <staff-tuning line="1"><tuning-step>E</tuning-step><tuning-octave>2</tuning-octave></staff-tuning>
                  <staff-tuning line="2"><tuning-step>A</tuning-step><tuning-octave>2</tuning-octave></staff-tuning>
                  <staff-tuning line="3"><tuning-step>D</tuning-step><tuning-octave>3</tuning-octave></staff-tuning>
                  <staff-tuning line="4"><tuning-step>G</tuning-step><tuning-octave>3</tuning-octave></staff-tuning>
                  <staff-tuning line="5"><tuning-step>B</tuning-step><tuning-octave>3</tuning-octave></staff-tuning>
                  <staff-tuning line="6"><tuning-step>E</tuning-step><tuning-octave>4</tuning-octave></staff-tuning>
                </staff-details>
              </attributes>
              <direction><sound tempo="92"/></direction>
        \(tabMeasure([(6, 3), (4, 0), (3, 0), (2, 0), (1, 3), (2, 0), (3, 0), (4, 0)]))
            </measure>
            <measure number="2">
        \(tabMeasure([(4, 0), (3, 2), (1, 2), (2, 3), (1, 2), (2, 3), (3, 2), (4, 0)]))
            </measure>
            <measure number="3">
        \(tabMeasure([(6, 0), (5, 2), (4, 2), (3, 0), (2, 0), (3, 0), (4, 2), (5, 2)]))
            </measure>
            <measure number="4">
        \(tabMeasure([(5, 3), (4, 2), (3, 0), (2, 1), (1, 0), (2, 1), (3, 0), (4, 2)]))
            </measure>
          </part>
        </score-partwise>
        """

    /// Eighth notes, each a (string, fret): string 1 is the highest.
    private static func tabMeasure(_ notes: [(string: Int, fret: Int)]) -> String {
        notes.map { note in
            "      <note><duration>1</duration><notations><technical><string>\(note.string)</string>"
                + "<fret>\(note.fret)</fret></technical></notations></note>"
        }
        .joined(separator: "\n")
    }

    /// Each stem's shape: quieter verses, louder choruses, and a texture of
    /// its own.
    static var previewStemPeaks: [Stem: [Float]] {
        let count = 1_600
        var shapes: [Stem: [Float]] = [:]
        for (index, stem) in Stem.allCases.enumerated() {
            shapes[stem] = (0..<count).map { bucket in
                let along = Double(bucket) / Double(count)
                let swell = 0.55 + 0.3 * sin(along * .pi * 6)
                let texture = 0.15 * sin(Double(bucket) * (0.37 + Double(index) * 0.11))
                return Float(min(max(swell + texture, 0.05), 1) * (1 - Double(index) * 0.15))
            }
        }
        return shapes
    }

    /// Intro to outro, with one chorus still a suggestion and a solo on
    /// rig B, each starting on a bar line as a song's sections do.
    static var previewSections: [SongSection] {
        [
            previewSection("Intro", bars: 0..<4),
            previewSection("Verse", bars: 4..<20),
            previewChorus,
            previewSection("Verse", bars: 32..<48),
            previewSection("Chorus", bars: 48..<60, isConfirmed: false),
            previewSection("Solo", bars: 60..<72),
            previewSection("Outro", bars: 72..<78),
        ]
    }

    /// The sample song's sections as found, its solo saved, with parts the
    /// person marked inside and across them: a hard bar in the first
    /// chorus, a spot leading into it across where the verse meets it,
    /// and the solo's last bars with a bend in them, three deep.
    static var previewNestedSections: [SongSection] {
        [
            previewSection("Intro", bars: 0..<4, isConfirmed: false),
            previewSection("Verse", bars: 4..<20, isConfirmed: false),
            previewSection("Into Chorus", bars: 19..<21),
            previewSection("Chorus", bars: 20..<32, isConfirmed: false),
            previewSection("Hard bar", bars: 26..<28),
            previewSection("Verse", bars: 32..<48, isConfirmed: false),
            previewSection("Chorus", bars: 48..<60, isConfirmed: false),
            previewSection("Solo", bars: 60..<72),
            previewSection("Solo's last bars", bars: 66..<72),
            previewSection("Bend", bars: 70..<71),
            previewSection("Outro", bars: 72..<78, isConfirmed: false),
        ]
    }

    /// The sample song's first chorus, bars 21 to 32.
    static var previewChorus: SongSection { previewSection("Chorus", bars: 20..<32) }

    /// The section of the sample song from the start of bar
    /// `bars.lowerBound` (counted from 0) to the start of
    /// `bars.upperBound`, a bar being 4 beats at 92 a minute.
    private static func previewSection(
        _ name: String, bars: Range<Int>, isConfirmed: Bool = true
    ) -> SongSection {
        let bar = 4 * 60 / 92.0
        return SongSection(
            name: name, start: Double(bars.lowerBound) * bar,
            end: Double(bars.upperBound) * bar, isConfirmed: isConfirmed)
    }
}

extension View {
    /// The view under the banner the window shows a library problem in, so
    /// a preview whose files couldn't be written says so rather than
    /// passing for a song with none.
    func showingProblems(of model: PlayerModel) -> some View {
        VStack(spacing: 0) {
            LibraryProblemBanner(problems: model.problems)
            self
        }
    }
}
