import Analysis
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
    let folder: URL
    private(set) var peaks: [Stem: [Float]] = [:]
    /// The stem playing, until it is stopped or plays to its end.
    private(set) var playback = SoundPlayback<Stem>.stopped
    /// The stems whose sound couldn't be read, to say so in their rows.
    private(set) var unreadable: Set<Stem> = []
    /// Whether the Mac's sound output wouldn't start the last stem asked.
    private(set) var soundNotStarted = false
    @ObservationIgnored private let player = SoundFilePlayer()
    private let files: StemFiles?

    init(folder: URL) {
        self.folder = folder
        files = StemFiles.newest(among: SongFolder.stemsFolders(in: folder))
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
        let model = StemPreviewModel(folder: PreviewLibrary.typicalSong.folder)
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
    /// Whether the song has scrolled into view, which is when its stems
    /// are read: the queue builds every row, and a long queue's songs,
    /// shown at once, each read a stem at the same time.
    @State private var hasBeenSeen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Stem.allCases, id: \.self) { stem in
                HStack(spacing: 8) {
                    Text(stem.displayName).frame(width: 110, alignment: .leading)
                    if model.unreadable.contains(stem) {
                        Text("Couldn't be read")
                            .frame(maxWidth: .infinity, minHeight: 22, alignment: .leading)
                    } else {
                        MiniWaveform(peaks: model.peaks[stem] ?? [])
                            .frame(height: 22)
                            .accessibilityHidden(true)
                    }
                    Button {
                        model.toggle(stem)
                    } label: {
                        // One width for both, so the waveform never jumps.
                        Text(model.playing == stem ? "Stop" : "Listen").frame(minWidth: 52)
                    }
                    .accessibilityLabel(
                        model.playing == stem
                            ? "Stop \(stem.displayName)"
                            : "Listen to \(stem.displayName) of \(song)")
                }
                .font(.callout)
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

/// A small waveform: one bar per peak, mirrored about the middle.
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
                context.fill(Path(bar), with: .color(.accentColor.opacity(0.8)))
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
        song: "Harbor Road"
    )
    .frame(width: 560)
    .padding()
}

#Preview("Reading the stems") {
    StemPreviewView(
        model: .preview(peaks: [.drums: StemPreviewModel.previewPeaks(beat: 4, level: 0.9)]),
        song: "Harbor Road"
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
        song: "Harbor Road"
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
        song: "Harbor Road"
    )
    .frame(width: 560)
    .padding()
}
