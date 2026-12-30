import Analysis
import AppKit
import Audio
import Library
import Observation
import PracticeVocabulary
import SwiftUI

/// A just-imported song's instruments: each one's waveform, and Listen to
/// hear it on its own.
@MainActor
@Observable
final class StemPreviewModel {
    private(set) var peaks: [Stem: [Float]] = [:]
    /// The stem playing, until it is stopped or plays to its end.
    private(set) var playback = SoundPlayback<Stem>.stopped
    /// The stems whose sound couldn't be read, to say so in their rows.
    private(set) var unreadable: Set<Stem> = []
    /// Whether the Mac's sound output wouldn't start the last stem asked.
    private(set) var soundNotStarted = false
    @ObservationIgnored private let player = SoundFilePlayer()
    private let files: StemFiles?

    /// The instruments `files` holds; none, for a preview of a song
    /// still separating.
    init(_ files: StemFiles?) {
        self.files = files
    }

    /// Reads each stem's waveform, one stem at a time, away from the main
    /// actor: a stem of a long song is large, so only one is held at once.
    func load() async {
        guard let files else { return }
        for stem in Stem.allCases where peaks[stem] == nil {
            let url = files.url(for: stem)
            do {
                peaks[stem] = try await Task.detached(priority: .utility) {
                    WaveformPeaks(of: try AudioFile.load(url), buckets: 200).values
                }.value
            } catch {
                peaks[stem] = []
                unreadable.insert(stem)
            }
        }
    }

    /// The stem playing; nil while none is.
    var playing: Stem? { playback.sound }

    /// Whether `stem`'s waveform is still being read.
    func isReading(_ stem: Stem) -> Bool {
        files != nil && peaks[stem] == nil && !unreadable.contains(stem)
    }

    /// The files of the stems that couldn't be read, in the stems' order,
    /// to show in Finder.
    var unreadableFiles: [URL] {
        guard let files else { return [] }
        return Stem.allCases.filter(unreadable.contains).map(files.url(for:))
    }

    /// Plays `stem` alone, or stops it if it is the one playing.
    func toggle(_ stem: Stem) {
        player.stop()
        soundNotStarted = false
        guard playing != stem, let files else {
            playback = .stopped
            return
        }
        #if DEBUG
            // UI tests have no sound device to play to.
            if UITestLibrary.isActive {
                playback = .playing(stem)
                return
            }
        #endif
        do {
            try player.play(files.url(for: stem)) { [weak self] in
                guard let self else { return }
                playback = playback.ended(stem)
            }
            playback = .playing(stem)
        } catch {
            playback = .stopped
            switch error {
            case .notRead: unreadable.insert(stem)
            case .notStarted:
                soundNotStarted = true
                SoundNotStartedNote.announce(pressAgain: "Listen")
            }
        }
    }

    func stop() {
        player.stop()
        playback = .stopped
    }
}

extension StemPreviewModel {
    /// For previews: a song's stems as if `peaks` had been read from them
    /// and `unreadable` couldn't be, and as if the sound output had
    /// refused a stem when `soundNotStarted`. Nothing is played, and the
    /// stems are looked for in a sample song's folder, which has none
    /// (``PreviewLibrary/folder``).
    static func preview(
        peaks: [Stem: [Float]], unreadable: Set<Stem> = [], soundNotStarted: Bool = false
    ) -> StemPreviewModel {
        let model = StemPreviewModel(PreviewLibrary.typicalSong.stems)
        model.peaks = peaks
        model.unreadable = unreadable
        model.soundNotStarted = soundNotStarted
        return model
    }

    /// A stem's sample shape: a swell every `beat` peaks, as loud as `level`.
    static func previewPeaks(beat: Double, level: Float) -> [Float] {
        (0..<200).map { index in
            level * Float(0.35 + 0.65 * abs(sin(Double(index) * .pi / beat)))
        }
    }
}

/// The four instruments of an imported song, each with its waveform.
struct StemPreviewView: View {
    @State var model: StemPreviewModel
    let song: String
    /// Makes the song's tracks again from its row's file, asked first:
    /// for tracks it can't read.
    let separateAgain: () -> Void
    /// Whether the song has scrolled into view, which is when its stems
    /// are read: the queue builds every row, and a long queue's songs,
    /// shown at once, each read a stem at the same time.
    @State private var hasBeenSeen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Stem.allCases, id: \.self) { stem in
                HStack(spacing: 8) {
                    Text(stem.displayName).frame(width: 110, alignment: .leading)
                    waveform(of: stem)
                    Button {
                        model.toggle(stem)
                    } label: {
                        // One width for both, so the waveform never jumps.
                        Text(model.playing == stem ? "Stop" : "Listen").frame(minWidth: 52)
                    }
                    // Nothing to hear: dimmed, as the row says why.
                    .disabled(model.unreadable.contains(stem))
                    .accessibilityLabel(
                        model.playing == stem
                            ? "Stop \(stem.displayName)"
                            : "Listen to \(stem.displayName) of \(song)")
                }
                .font(.callout)
            }
            if !model.unreadable.isEmpty {
                unreadableNote.font(.callout)
            }
            if model.soundNotStarted {
                SoundNotStartedNote(pressAgain: "Listen").font(.callout)
            }
        }
        // A stem playing stops as the instruments scroll out of view,
        // where its Stop can't be pressed: the queue builds every row, so
        // scrolling one away never makes it disappear.
        .onScrollVisibilityChange(threshold: 0.01) { visible in
            if visible { hasBeenSeen = true } else { model.stop() }
        }
        .task(id: hasBeenSeen) {
            if hasBeenSeen { await model.load() }
        }
        .onDisappear { model.stop() }
    }
}

extension StemPreviewView {
    /// What a stem's row shows: its waveform, a spinner while it is read,
    /// or that it couldn't be.
    @ViewBuilder
    fileprivate func waveform(of stem: Stem) -> some View {
        if model.unreadable.contains(stem) {
            Text("Couldn't be read")
                .frame(maxWidth: .infinity, minHeight: 22, alignment: .leading)
        } else if model.isReading(stem) {
            ProgressView()
                .controlSize(.small)
                .frame(maxWidth: .infinity, minHeight: 22, alignment: .leading)
                .accessibilityLabel("Reading \(stem.displayName)")
        } else {
            MiniWaveform(peaks: model.peaks[stem] ?? [])
                .frame(height: 22)
                .accessibilityHidden(true)
        }
    }

    /// Tracks that couldn't be read, and what to do: look for them in
    /// Finder, or make them again from the file the row imported.
    fileprivate var unreadableNote: some View {
        VStack(alignment: .leading, spacing: 6) {
            TintedIconLabel.problem(Self.unreadable(count: model.unreadable.count))
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Show in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting(model.unreadableFiles)
                }
                .accessibilityLabel("Show the Unreadable Tracks of \(song) in Finder")
                Button("Separate Again…", action: separateAgain)
                    .accessibilityLabel("Separate \(song) Again…")
            }
        }
        .padding(.top, 4)
    }

    /// What `count` tracks that couldn't be read mean, and what to do.
    fileprivate static func unreadable(count: Int) -> String {
        count == 1
            ? "A track couldn't be read, so it can't be played. Separate Again makes the song's tracks again from this file."
            : "\(count) tracks couldn't be read, so they can't be played. Separate Again makes the song's tracks again from this file."
    }
}

/// A small waveform: one bar per peak, mirrored about the middle, in the
/// gray the player's waveform draws, not the accent, which the person
/// picks: a yellow shape all but vanished on the sheet. The gray
/// measures 4.0:1 on the sheet light and 5.9:1 dark.
private struct MiniWaveform: View {
    let peaks: [Float]

    var body: some View {
        Canvas { context, size in
            guard !peaks.isEmpty else { return }
            let width = size.width / CGFloat(peaks.count)
            for (index, peak) in peaks.enumerated() {
                let height = max(1, CGFloat(min(peak, 1)) * size.height)
                let bar = CGRect(
                    x: CGFloat(index) * width, y: (size.height - height) / 2,
                    width: max(1, width - 0.5),
                    height: height)
                context.fill(Path(bar), with: .color(.secondary))
            }
        }
    }
}

#Preview("Four stems read") {
    StemPreviewView(
        model: .preview(
            peaks: [
                .drums: StemPreviewModel.previewPeaks(beat: 4, level: 0.9),
                .bass: StemPreviewModel.previewPeaks(beat: 8, level: 0.6),
                .other: StemPreviewModel.previewPeaks(beat: 13, level: 0.7),
                .vocals: StemPreviewModel.previewPeaks(beat: 21, level: 0.8),
            ]),
        song: "Harbor Road", separateAgain: {}
    )
    .frame(width: 560)
    .padding()
}

#Preview("Reading the stems") {
    StemPreviewView(
        model: .preview(peaks: [.drums: StemPreviewModel.previewPeaks(beat: 4, level: 0.9)]),
        song: "Harbor Road", separateAgain: {}
    )
    .frame(width: 560)
    .padding()
}

#Preview("A stem that couldn't be read") {
    StemPreviewView(
        model: .preview(
            peaks: [
                .drums: StemPreviewModel.previewPeaks(beat: 4, level: 0.9),
                .bass: StemPreviewModel.previewPeaks(beat: 8, level: 0.6),
                .other: StemPreviewModel.previewPeaks(beat: 13, level: 0.7),
                .vocals: [],
            ],
            unreadable: [.vocals]),
        song: "Harbor Road", separateAgain: {}
    )
    .frame(width: 560)
    .padding()
}

#Preview("The sound output didn't start") {
    StemPreviewView(
        model: .preview(
            peaks: [
                .drums: StemPreviewModel.previewPeaks(beat: 4, level: 0.9),
                .bass: StemPreviewModel.previewPeaks(beat: 8, level: 0.6),
                .other: StemPreviewModel.previewPeaks(beat: 13, level: 0.7),
                .vocals: StemPreviewModel.previewPeaks(beat: 21, level: 0.8),
            ],
            soundNotStarted: true),
        song: "Harbor Road", separateAgain: {}
    )
    .frame(width: 560)
    .padding()
}
