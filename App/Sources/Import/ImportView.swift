import AppKit
import Audio
import Library
import Pipeline
import Practice
import PracticeVocabulary
import SwiftUI

/// The Import screen: the separation model's state, the queue of songs with
/// what is happening to each, and the import settings (docs/design.md,
/// *Import*).
struct ImportView: View {
    @Bindable var model: ImportModel
    /// The library's songs, for a row whose song's file had no artwork:
    /// Choose Artwork… asks for that song's, dimmed once it isn't listed,
    /// and the row says when it has artwork since.
    let songs: [Song]
    /// Whether Choose Artwork… can ask now: not while another song's
    /// artwork is asked for or saving.
    let canChooseArtwork: Bool
    /// Asks for the artwork of a song imported whose file had none
    /// (Choose Artwork… on its row).
    let chooseArtwork: (Song) -> Void
    @AppStorage(AppSettings.importKeepsMacAwake, store: AppSettings.store) private var keepAwake =
        true
    @AppStorage(AppSettings.importNotifiesWhenReady, store: AppSettings.store) private var notify =
        false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            ModelStatusView(model: model)
            if model.queue.items.isEmpty {
                EmptyStateView(
                    title: "Drop Songs Here", symbol: "square.and.arrow.down",
                    message:
                        "Drag songs (M4A, MP3, WAV, FLAC, AIFF) or videos (MOV, MP4) into this window, or click Import Songs.",
                    // Said before it is tried: a streamed song has no file
                    // to drag or choose, which reads as the app failing.
                    note:
                        "Songs that only stream, as from Apple Music or Spotify, can't be imported. Choose song files on your Mac.",
                    actions: [.init(title: "Import Songs…") { model.chooseFiles() }]
                )
            } else {
                queue
            }
            settings
        }
        .padding(20)
        .navigationTitle("Import")
        .task { await model.measureFreeSpace() }
    }

    /// The title, and the queue's buttons once there is a queue: until
    /// then, Import Songs… is the empty list's own, named as the File
    /// menu's item and every other screen's button are.
    private var header: some View {
        PageHeader(title: "Import Songs") {
            if model.queue.items.contains(where: { $0.status.isFinished }) {
                Button("Clear Finished") { model.clearFinished() }
            }
            if !model.queue.items.isEmpty {
                Button("Import Songs…") { model.chooseFiles() }
            }
        }
    }

    /// What the separator does for the songs here.
    private var separator: ImportRow.Separator {
        switch model.separation.state {
        case .ready:
            model.runner.waitsForAnotherImport ? .separatingAnotherWindowsSong : .separatingIt
        case .verifying: .beingChecked
        case .checking, .missing, .downloading, .paused, .wontStart, .downloadFailed, .noFolder:
            .notReady
        }
    }

    /// The songs, in a stack rather than a `List`: a list's row could keep
    /// the accessibility of what it showed before, and VoiceOver read a
    /// song as "Separating the instruments… 100%" once the screen said it
    /// was imported. Not a lazy stack, which builds only the rows in view:
    /// VoiceOver, Tab and a UI test couldn't reach the songs below them
    /// until the queue was scrolled. Each song's preview reads its stems
    /// only as it comes into view, so a long queue doesn't read them all
    /// at once, and stops a stem it plays as it leaves view, as the list
    /// did.
    private var queue: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(model.queue.items) { item in
                    let withoutArtwork = item.status.songWithoutArtwork.flatMap { id in
                        songs.first { $0.id == id }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        if item.id != model.queue.items.first?.id { Divider() }
                        ImportRow(
                            item: item,
                            preview: item.status.isImported ? model.previews[item.id] : nil,
                            matchYourTuner: model.matchesTuner[item.id].map { $0 ? .on : .off }
                                ?? .notKnownYet,
                            separator: separator, mixesGoToTheTrash: model.libraryHasTrash,
                            stop: { model.stop(item.id) }, remove: { model.remove(item.id) },
                            importAgain: { model.importAgain(item.id) },
                            separateAgain: { model.separateAgain(item.id) },
                            saveArtworkAgain: { model.saveArtworkAgain(item.id) },
                            chooseArtwork: { withoutArtwork.map(chooseArtwork) },
                            canChooseArtwork: canChooseArtwork && withoutArtwork != nil,
                            artworkAdded: withoutArtwork?.coverArt != nil)
                    }
                }
            }
            // Named on the stack: named on the scroll view, it left the
            // stack inside an unnamed group, which the audit refuses. The
            // name says how many songs, as VoiceOver said of the list: a
            // value set on the group never reached accessibility.
            .accessibilityElement(children: .contain)
            .accessibilityLabel(
                Text("Import Queue, ^[\(model.queue.items.count) song](inflect: true)"))
        }
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Keep this Mac awake while importing", isOn: $keepAwake)
            Toggle("Tell me when each song is ready", isOn: $notify)
                .task(id: notify) { if notify { await model.askToNotify() } }
            if notify && model.notificationsBlocked {
                HStack {
                    TintedIconLabel.problem(
                        "PracticeKit isn't allowed to send notifications, so it can't tell you. Allow them in System Settings."
                    )
                    .acrossTheRow()
                    Button("Open Notification Settings", action: openNotificationSettings)
                }
            }
            // Not fixedSize: with it, the screen grew taller than the
            // window, and the queue's rows went out of reach.
            HStack(alignment: .firstTextBaseline) {
                Text(model.savedWhere)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("Show in Finder") { NSWorkspace.shared.show(model.libraryInFinder) }
            }
            // Said only when it is short: need and free side by side, every
            // time, left the sum to the person.
            if let shortage = model.spaceShortage {
                HStack {
                    TintedIconLabel.problem(shortage).acrossTheRow()
                    freeUpSpace
                }
            }
        }
    }

    /// Where the space is freed on the library's disk.
    private var freeUpSpace: some View { FreeUpSpaceButton(disk: model.libraryDisk) }

    private func openNotificationSettings() {
        if let url = URL(
            string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")
        {
            NSWorkspace.shared.open(url)
        }
    }

}

/// Songs in a preview's queue, waiting their turn.
@MainActor
private let previewWaiting: [ImportModel.PreviewSong] = [
    .init(file: "Harbor Road.m4a", status: .waiting, estimate: 96_000_000),
    .init(
        file: "\(PreviewLibrary.longTitleSong.name).flac", status: .waiting,
        estimate: 182_000_000),
    .init(file: "Rehearsal.mov", status: .waiting, estimate: 64_000_000),
]

/// The screen as the window shows it, `width` by `height`, the import
/// settings kept apart from the app's: "Tell me when each song is ready"
/// on as `notifies` says, whatever another preview left.
@MainActor
private func importPreview(
    _ model: ImportModel, width: CGFloat = 760, height: CGFloat = 640, notifies: Bool = false
) -> some View {
    UserDefaults.previews.set(notifies, forKey: AppSettings.importNotifiesWhenReady)
    return ImportView(model: model, songs: [], canChooseArtwork: true, chooseArtwork: { _ in })
        .frame(width: width, height: height)
}

/// A song being separated, with a low bit rate and what was found so far.
@MainActor
private let previewSeparating = ImportModel.PreviewSong(
    file: "Morning Light.mp3",
    status: .importing(
        .init(
            stage: .separating(0.37),
            found: ImportFindings(tempoBPM: 76, tuningOffset: Semitones(-0.18)))),
    concerns: [.lowBitRate(kilobitsPerSecond: 128, format: "MP3")])

#Preview("Nothing to import") {
    importPreview(.preview())
}

#Preview("Nothing to import, dark") {
    importPreview(.preview())
        .preferredColorScheme(.dark)
}

#Preview("Notifications aren't allowed") {
    importPreview(.preview(previewWaiting, notificationsAllowed: false), notifies: true)
}

#Preview("Songs waiting for the model") {
    importPreview(.preview(previewWaiting, separation: .missing))
}

#Preview("Songs waiting, too little space for them and the model") {
    importPreview(.preview(previewWaiting, separation: .missing, free: 800_000_000))
}

#Preview("Songs waiting, too little space on another disk") {
    importPreview(
        .preview(
            previewWaiting, free: 200_000_000,
            disk: .other(
                named: "Music Drive",
                at: URL(filePath: "/Volumes/Music Drive", directoryHint: .isDirectory))))
}

#Preview("Downloading the model") {
    importPreview(.preview(previewWaiting, separation: .downloading(0.42)))
}

#Preview("The model's download paused") {
    importPreview(.preview(previewWaiting, separation: .paused(0.42)))
}

#Preview("The model's download failed") {
    importPreview(.preview(previewWaiting, separation: .downloadFailed))
}

#Preview("No folder for the model") {
    importPreview(.preview(previewWaiting, separation: .noFolder))
}

#Preview("Separating, with what was found") {
    importPreview(.preview([previewSeparating] + previewWaiting))
}

#Preview("Separating, dark") {
    importPreview(.preview([previewSeparating] + previewWaiting))
        .preferredColorScheme(.dark)
}

#Preview("Separating, the separator checked") {
    importPreview(
        .preview(
            [previewSeparating] + previewWaiting, separation: .verifying(PreviewLibrary.folder)))
}

// The smallest window (760) less the sidebar as it opens (240).
#Preview("Separating, the smallest window") {
    importPreview(.preview([previewSeparating] + previewWaiting), width: 520, height: 560)
}

#Preview("Saving, the smallest window") {
    let saving = ImportModel.PreviewSong(
        file: "Morning Light.mp3",
        status: .importing(
            .init(
                stage: .saving, found: ImportFindings(tempoBPM: 76, tuningOffset: Semitones(0.01)),
                savedStems: [.drums, .bass])))
    return importPreview(.preview([saving] + previewWaiting), width: 520, height: 560)
}

#Preview("Nothing to import, the smallest window") {
    importPreview(.preview(), width: 520, height: 560)
}

#Preview("Saving, two instruments saved") {
    let saving = ImportModel.PreviewSong(
        file: "Morning Light.mp3",
        status: .importing(
            .init(
                stage: .saving, found: ImportFindings(tempoBPM: 76, tuningOffset: Semitones(0.01)),
                savedStems: [.drums, .bass])))
    return importPreview(.preview([saving] + previewWaiting))
}

#Preview("Taking the sound from a video") {
    let reading = ImportModel.PreviewSong(
        file: "Rehearsal.mov", status: .importing(.init(stage: .reading)), estimate: 64_000_000)
    return importPreview(.preview([reading]))
}

#Preview("Finished, every outcome") {
    let songs: [ImportModel.PreviewSong] = [
        .init(
            file: "Harbor Road.m4a",
            status: .imported(
                as: "Harbor Road",
                found: ImportFindings(tempoBPM: 92, tuningOffset: Semitones(0.02)))),
        .init(file: "Morning Light.mp3", status: .alreadyInLibrary(as: "Morning Light")),
        .init(file: "Night Drive.mp3", status: .imported(as: "Night Drive 2", found: nil)),
        .init(file: "Harbor Road.wav", status: .alreadyInLibrary(as: "Harbor Road 2")),
        .init(file: "Old Demo.wav", status: .stopped),
        .init(file: "Notes.pdf", status: .failed(.notAudio)),
        .init(file: "Bought on Apple Music.m4p", status: .failed(.protected)),
        .init(file: "Silence.aiff", status: .failed(.silent)),
        .init(file: "Interrupted.m4a", status: .failed(.unexpected)),
        .init(
            file: "Late Rain.m4a",
            status: .partlyImported(
                as: "Late Rain",
                without: .artwork(of: SongID(), because: .unwritable, tried: .withTheTracks),
                found: nil)),
        .init(
            file: "Salt Flats.m4a",
            status: .partlyImported(
                as: "Salt Flats", without: .artwork(of: SongID(), because: .missing, tried: .again),
                found: nil)),
        .init(
            file: "First Light.m4a",
            status: .partlyImported(as: "First Light", without: .details, found: nil)),
        .init(file: "Moved Away.m4a", status: .failed(.songGone("Moved Away", now: nil))),
    ]
    return importPreview(.preview(songs), height: 1_560)
}
