import AppKit
import Audio
import Journal
import Library
import Pipeline
import Practice
import PracticeVocabulary
import SwiftUI
import Tuner

/// One song in the queue: its name, what is happening to it, and what can be
/// done about it.
struct ImportRow: View {
    /// What the separator does for a song as it reaches separating: one
    /// song separates at a time, and a separator that failed to start is
    /// checked before any song goes on. Songs wait while it is checked, or
    /// isn't ready, the box above saying why.
    enum Separator {
        case separatingIt
        case separatingAnotherWindowsSong
        case beingChecked
        case notReady

        /// Whether the songs waiting wait for the separator, not their turn.
        var keepsSongsWaiting: Bool { self == .beingChecked || self == .notReady }
    }

    /// The person practicing's, whose tuner's A the found pitch is said
    /// from; a preview without them, at the standard.
    @Environment(PreferencesModel.self) private var preferences: PreferencesModel?
    private var tunersA: PitchOfA { preferences?.pitchOfA ?? .standard }

    /// The song's Match Your Tuner, which its found pitch's words follow.
    enum MatchYourTuner {
        /// Not known until the song is in: its pitch is said without what
        /// the player does.
        case notKnownYet
        case on
        case off
    }

    let item: ImportQueue.Item
    let preview: StemPreviewModel?
    var matchYourTuner = MatchYourTuner.notKnownYet
    /// What the separator does for the song as it reaches separating.
    let separator: Separator
    /// Whether Separate Again puts the song's mixes in the Trash: a disk
    /// without one keeps them aside in the song's folder.
    let mixesGoToTheTrash: Bool
    let stop: () -> Void
    let remove: () -> Void
    let importAgain: () -> ImportRunner.AgainAnswer
    /// Makes the tracks of the song imported here again from its file:
    /// Separate Again… for its tracks that can't be read.
    let separateAgain: () -> Void
    /// Saves the artwork of the song imported here, which its new tracks
    /// came in without, from its file, without separating it again.
    let saveArtworkAgain: () -> Void
    /// Asks for a picture, or another song file, as the artwork of the
    /// song imported here, whose file had none: Song › Choose Artwork…
    /// for it, which the Import page, choosing no song, can't reach.
    let chooseArtwork: () -> Void
    /// Whether Choose Artwork… can ask now: not for a song no longer in
    /// the library, nor while another song's artwork is asked for.
    var canChooseArtwork = true
    /// Whether the song whose file had no artwork has some now, chosen
    /// or looked up since: the row stops saying to give it some.
    var artworkAdded = false
    @State private var isAskingToReplace = false
    /// Whether the row is too narrow for a progress bar beside its words,
    /// which it squeezed into a word a line: the bar goes under them.
    @State private var isNarrow = false

    /// The narrowest row with the progress bar beside the words: the
    /// smallest window's queue is 480.
    private nonisolated static let narrowestBesideBar = 600.0

    private var name: String { item.file.deletingPathExtension().lastPathComponent }

    /// The stage it is at, while it imports and Stop isn't pressed.
    private var stage: ImportStage? {
        if case .importing(let progress) = item.status { progress.stage } else { nil }
    }

    /// Whether the row shows work under way: an import, or the moment
    /// its artwork saves.
    private var isWorking: Bool { item.status.progress != nil || isSavingArtwork }

    /// Whether its artwork is being saved: Save Artwork Again's moment.
    private var isSavingArtwork: Bool {
        if case .savingArtwork = item.status { true } else { false }
    }

    /// The stems saved so far, each appearing as its file is written.
    private var savedStems: [Stem] { item.status.progress?.savedStems ?? [] }

    /// What analysis found: so far, while it imports, and once imported.
    private var found: ImportFindings? {
        switch item.status {
        case .imported(_, let found), .partlyImported(_, _, let found),
            .savingArtwork(_, _, let found):
            return found
        case .waiting, .importing, .stopping, .alreadyInLibrary, .stopped, .failed: break
        }
        return item.status.progress?.found
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .foregroundStyle(symbolTint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).fontWeight(.medium)
                Text(statusText)
                if let foundText {
                    Text(foundText).help(foundPitch)
                }
                ForEach(item.concerns, id: \.explanation) { concern in
                    // Only the symbol is orange: orange text fails contrast.
                    Label {
                        Text(concern.explanation)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                    }
                }
                if let preview {
                    StemPreviewView(model: preview, song: name) {
                        isAskingToReplace = true
                    }
                    .padding(.top, 4)
                }
                if isNarrow, isWorking {
                    progress.padding(.top, 4)
                }
            }
            Spacer()
            if !isNarrow, isWorking {
                progress.frame(width: 140)
            }
            actions
        }
        .padding(.vertical, 4)
        .confirmationDialog(
            Self.separateAgainTitle(item.songInLibrary ?? name),
            isPresented: $isAskingToReplace, titleVisibility: .visible
        ) {
            Button("Separate Again") {
                // Imported here, its tracks are made again only for the
                // note on those that can't be read.
                if item.status.isImported { separateAgain() } else { _ = importAgain() }
            }
        } message: {
            Text(Self.separateAgainQuestion(mixesGoToTheTrash: mixesGoToTheTrash))
        }
        .onGeometryChange(for: Bool.self) { geometry in
            geometry.size.width < Self.narrowestBesideBar
        } action: {
            isNarrow = $0
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(name)
    }

    /// How far it has come: a bar while it separates or saves, a spinner
    /// otherwise, as it stops, and as its artwork saves.
    @ViewBuilder
    private var progress: some View {
        if case .separating(let fraction) = stage, separator == .separatingIt {
            ProgressView(value: fraction).accessibilityLabel("Separating")
        } else if stage == .saving {
            ProgressView(value: Double(savedStems.count), total: Double(Stem.allCases.count))
                .accessibilityLabel(statusText)
        } else {
            ProgressView().controlSize(.small).accessibilityLabel(statusText)
        }
    }

    @ViewBuilder
    private var actions: some View {
        // Only where it can help: a file that isn't audio stays so.
        if item.status.canImportAgain {
            // A song in the library has its separated tracks made again:
            // minutes of work, and the tracks it has gone. Asked first,
            // and asked too when Import Again finds the library has come
            // to have the song, as the row turns into Separate Again.
            Group {
                switch item.again {
                case .separateAgain:
                    Button("Separate Again…") { isAskingToReplace = true }
                        .help("Makes this song's instrument tracks again from this file")
                case .importAgain:
                    Button("Import Again") {
                        if importAgain() == .asksFirst { isAskingToReplace = true }
                    }
                }
            }
        }
        // Kept, dimmed, the moment it saves, so the row doesn't move
        // under the pointer.
        if item.status.canSaveArtworkAgain || isSavingArtwork {
            Button("Save Artwork Again", action: saveArtworkAgain)
                .help("Saves this song's artwork from this file, without separating it again")
                .disabled(isSavingArtwork)
        }
        if item.status.songWithoutArtwork != nil {
            Button("Choose Artwork…", action: chooseArtwork)
                .help("Gives this song a picture of your own, or another song file's artwork")
                .disabled(!canChooseArtwork)
        }
        switch item.status {
        case .savingArtwork:
            Button("Remove from List", action: remove).disabled(true)
        case .imported, .partlyImported, .alreadyInLibrary, .stopped, .failed:
            if item.songInLibrary == nil {
                Button("Remove from List", action: remove)
            } else {
                Button("Remove from List", action: remove)
                    .help("Takes it off this list. The song stays in your library.")
                    .accessibilityHint("The song stays in your library.")
            }
        case .waiting: Button("Don't Import", action: remove)
        case .importing, .stopping:
            // Kept as the song stops, dimmed, so the row doesn't move under
            // the pointer.
            Button("Stop", action: stop).disabled(!item.status.canStop)
        }
    }

    /// What Separate Again does, as it asks, the title naming the song:
    /// what lines up after, and where the song's mixes go, made from the
    /// old tracks: to the Trash, or aside where the disk has none, as
    /// `mixesGoToTheTrash` says.
    static func separateAgainQuestion(mixesGoToTheTrash: Bool) -> String {
        let mixes =
            mixesGoToTheTrash
            ? "The song's mixes go to the Trash."
            : "This disk has no Trash, so the song's mixes are set aside in its “Earlier mixes” folder, which Settings › Library counts and deletes with its mixes."
        return
            "PracticeKit makes the instrument tracks again from this file, in a few minutes. What you've added keeps its times, so it lines up only with the same recording, starting at the same point. "
            + mixes
    }

    /// What was found: the tempo and how the recording sits in pitch,
    /// known in seconds while the instruments take minutes to separate.
    /// Pitch, not tuning: a guitar's tuning is its strings. In plain
    /// words, from the person's tuner ("a little flat"), and once in,
    /// what the player does ("; Match Your Tuner tunes it to your tuner
    /// as it plays"), the cents from A = 440 Hz in its help
    /// (``foundPitch``), never "standard pitch", which reads as standard
    /// tuning.
    private var foundText: String? {
        guard let found else { return nil }
        var parts: [String] = []
        if let tempo = found.tempoBPM {
            parts.append(TempoCertainty.estimated.said(Int(tempo.rounded())))
        }
        if let offset = found.tuningOffset {
            let pitch = RecordingPitch(offset: offset)
            let tuner = Semitones(tunersA.semitonesFromStandard)
            let said =
                switch matchYourTuner {
                case .notKnownYet: pitch.howItSits(fromTunerAt: tuner)
                case .on: pitch.saidPlainly(tunerAt: tuner, matchesTuner: true)
                case .off: pitch.saidPlainly(tunerAt: tuner, matchesTuner: false)
                }
            parts.append(said)
        }
        let lead = item.status.isImported ? "Found: " : "Found so far: "
        return parts.isEmpty ? nil : lead + parts.joined(separator: ", ")
    }

    /// The pitch found, as a tuner says it: "Recorded 18 cents flat of
    /// A = 440 Hz.", then, with the person's tuner at another A, from
    /// that, as the plain words go from it; none before it is measured.
    private var foundPitch: String {
        guard let offset = found?.tuningOffset else { return "" }
        let tuner = tunersA
        let said = RecordingPitch(offset: offset).said(
            tunerAt: Semitones(tuner.semitonesFromStandard), hertz: tuner.shownHertz)
        return "Recorded \(said)."
    }

    private var symbol: String {
        switch item.status {
        case .waiting: "clock"
        case .importing, .stopping: "waveform"
        case .imported: "checkmark.circle"
        // In, with something it was saved without.
        case .partlyImported, .savingArtwork: "checkmark.circle.trianglebadge.exclamationmark"
        // The song's own note: the list of notes is Setlists'.
        case .alreadyInLibrary: "music.note"
        case .stopped: "stop.circle"
        case .failed: "exclamationmark.triangle"
        }
    }

    /// Green when it's in, red when it failed, so the finished list reads
    /// at a glance; the words beside say the same.
    private var symbolTint: AnyShapeStyle {
        switch item.status {
        case .imported: AnyShapeStyle(.success)
        case .failed: AnyShapeStyle(.red)
        default: AnyShapeStyle(.secondary)
        }
    }
}

/// What the row says of where its import stands.
extension ImportRow {
    private var statusText: String {
        switch item.status {
        case .waiting where separator.keepsSongsWaiting:
            item.estimate.map {
                "Waiting for the instrument separator; this song will take about \($0.formatted(.fileSize)) of space"
            }
                ?? "Waiting for the instrument separator"
        case .waiting:
            item.estimate.map {
                "Waiting; it will take about \($0.formatted(.fileSize)) of space"
            }
                ?? "Waiting"
        case .importing(let progress): stageText(progress.stage)
        case .stopping: "Stopping…"
        case .imported(let song, _) where song != name:
            // "A different recording" claimed more than a match on name and
            // length knows, and a song goes beside another of its name for
            // other reasons too, as when that folder is an album's.
            "Imported as “\(song)”, beside the \(name) already in your library"
        case .imported: "Imported"
        case .partlyImported where artworkAdded: "The new tracks are in, and it has artwork now."
        case .partlyImported(_, let unsaved, _): unsaved.explanation
        case .savingArtwork: "Saving its artwork…"
        case .alreadyInLibrary(let song) where song != name: "Already in your library as “\(song)”"
        case .alreadyInLibrary: "Already in your library"
        case .stopped: "Stopped. Your library is as it was."
        case .failed(let failure): failure.explanation(naming: item.again)
        }
    }

    private func stageText(_ stage: ImportStage) -> String {
        switch stage {
        case .reading:
            SongImporter.isVideo(item.file)
                ? "Taking the sound from the video…" : "Reading the file…"
        case .analyzing: "Finding the tempo and pitch…"
        case .separating where separator == .beingChecked: "Checking the instrument separator…"
        case .separating where separator == .notReady: "Waiting for the instrument separator…"
        case .separating where separator == .separatingAnotherWindowsSong:
            "Waiting for the song importing in another window to finish separating…"
        case .separating(let fraction):
            "Separating the instruments… \(fraction.formatted(.percent.precision(.fractionLength(0))))"
        case .saving:
            savedStems.isEmpty
                ? "Saving to your library…"
                : "Saving to your library… \(savedStems.map(\.displayName).formatted(.list(type: .and)))"
        }
    }
}

#Preview("Imported, its instruments read") {
    ImportRow(
        item: ImportQueue.Item(
            file: URL(filePath: "/Previews/Harbor Road.m4a"),
            status: .imported(
                as: "Harbor Road",
                found: ImportFindings(tempoBPM: 92, tuningOffset: Semitones(-0.18)))),
        preview: .preview(
            peaks: Dictionary(
                uniqueKeysWithValues: Stem.allCases.enumerated().map { index, stem in
                    (stem, StemPreviewModel.previewPeaks(beat: 4 + Double(index), level: 0.9))
                })),
        matchYourTuner: .on, separator: .separatingIt, mixesGoToTheTrash: true,
        stop: {}, remove: {}, importAgain: { .nothing }, separateAgain: {}, saveArtworkAgain: {},
        chooseArtwork: {}
    )
    .frame(width: 640)
    .padding()
}

#Preview("Separated again, its artwork not saved") {
    ImportRow(
        item: ImportQueue.Item(
            file: URL(filePath: "/Previews/Harbor Road.m4a"),
            status: .partlyImported(
                as: "Harbor Road",
                without: .artwork(of: SongID(), because: .unwritable, tried: .withTheTracks),
                found: ImportFindings(tempoBPM: 92, tuningOffset: nil))),
        preview: nil, separator: .separatingIt, mixesGoToTheTrash: true,
        stop: {}, remove: {}, importAgain: { .nothing }, separateAgain: {}, saveArtworkAgain: {},
        chooseArtwork: {}
    )
    .frame(width: 640)
    .padding()
}

#Preview("Saving its artwork") {
    ImportRow(
        item: ImportQueue.Item(
            file: URL(filePath: "/Previews/Harbor Road.m4a"),
            status: .savingArtwork(
                as: "Harbor Road", of: SongID(),
                found: ImportFindings(tempoBPM: 92, tuningOffset: nil))),
        preview: nil, separator: .separatingIt, mixesGoToTheTrash: true,
        stop: {}, remove: {}, importAgain: { .nothing }, separateAgain: {}, saveArtworkAgain: {},
        chooseArtwork: {}
    )
    .frame(width: 640)
    .padding()
}

#Preview("Its file had no artwork, and artwork was chosen since") {
    ImportRow(
        item: ImportQueue.Item(
            file: URL(filePath: "/Previews/Harbor Road.m4a"),
            status: .partlyImported(
                as: "Harbor Road",
                without: .artwork(of: SongID(), because: .noArtwork, tried: .withTheTracks),
                found: nil)),
        preview: nil, separator: .separatingIt, mixesGoToTheTrash: true,
        stop: {}, remove: {}, importAgain: { .nothing }, separateAgain: {},
        saveArtworkAgain: {}, chooseArtwork: {}, artworkAdded: true
    )
    .frame(width: 640)
    .padding()
}

#Preview("Its artwork still not saved, for its file") {
    artworkStillUnsaved(for: [.missing, .unreadable, .noArtwork])
}

#Preview("Its artwork still not saved, for the library") {
    artworkStillUnsaved(for: [.libraryGone, .songInTheTrash, .songGone, .diskFull, .unwritable])
}

/// A row for each of `reasons` Save Artwork Again didn't save a song's
/// artwork, as its row says it.
@MainActor
private func artworkStillUnsaved(for reasons: [SongImporter.ArtworkFailure]) -> some View {
    VStack(alignment: .leading, spacing: 12) {
        ForEach(Array(reasons.enumerated()), id: \.offset) { _, reason in
            ImportRow(
                item: ImportQueue.Item(
                    file: URL(filePath: "/Previews/Harbor Road.m4a"),
                    status: .partlyImported(
                        as: "Harbor Road",
                        without: .artwork(of: SongID(), because: reason, tried: .again),
                        found: nil)),
                preview: nil, separator: .separatingIt, mixesGoToTheTrash: true,
                stop: {}, remove: {}, importAgain: { .nothing }, separateAgain: {},
                saveArtworkAgain: {}, chooseArtwork: {})
        }
    }
    .fixedSize(horizontal: false, vertical: true)
    .frame(width: 640)
    .padding()
}

extension ImportRow {
    /// "Separate “Harbor Road” again?"
    static func separateAgainTitle(_ song: String) -> String {
        "Separate “\(song)” again?"
    }
}

#if DEBUG
    #Preview("Separate again?") {
        AlertWords(
            title: ImportRow.separateAgainTitle("Harbor Road"),
            message: ImportRow.separateAgainQuestion(mixesGoToTheTrash: true),
            buttons: ["Separate Again", "Cancel"])
    }

    #Preview("Separate again, on a disk with no Trash?") {
        AlertWords(
            title: ImportRow.separateAgainTitle("Harbor Road"),
            message: ImportRow.separateAgainQuestion(mixesGoToTheTrash: false),
            buttons: ["Separate Again", "Cancel"])
    }
#endif
