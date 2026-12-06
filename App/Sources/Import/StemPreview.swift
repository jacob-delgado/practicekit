import AVFoundation
import Analysis
import Audio
import Library
import Observation
import SwiftUI

/// A just-imported song's instruments: each one's waveform, and Listen to
/// hear it on its own.
@MainActor
@Observable
final class StemPreviewModel {
    let folder: URL
    private(set) var peaks: [Stem: [Float]] = [:]
    private(set) var playing: Stem?
    /// The stems whose sound couldn't be read, to say so in their rows.
    private(set) var unreadable: Set<Stem> = []
    @ObservationIgnored private var player: AVAudioPlayer?
    private let files: StemFiles?

    init(folder: URL) {
        self.folder = folder
        files = StemFiles.find(in: folder.appending(path: "stems"))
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

    /// Plays `stem` alone, or stops it if it is the one playing.
    func toggle(_ stem: Stem) {
        player?.stop()
        guard playing != stem, let files else {
            playing = nil
            return
        }
        #if DEBUG
            // UI tests have no sound device to play to.
            if UITestLibrary.isActive {
                playing = stem
                return
            }
        #endif
        do {
            let stemPlayer = try AVAudioPlayer(contentsOf: files.url(for: stem))
            stemPlayer.play()
            player = stemPlayer
            playing = stem
        } catch {
            player = nil
            playing = nil
            unreadable.insert(stem)
        }
    }

    func stop() {
        player?.stop()
        playing = nil
    }
}

/// The four instruments of an imported song, each with its waveform.
struct StemPreviewView: View {
    @State var model: StemPreviewModel
    let song: String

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
        }
        .task { await model.load() }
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
