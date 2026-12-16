import Accelerate
import Audio
import Foundation
import Library
import PracticeVocabulary

/// Stores a song's four stems the way the library reads them: 24-bit FLAC in
/// the song's `stems` folder, with `headroom.json` recording the gain applied.
///
/// 24-bit FLAC cannot hold peaks above full scale, which separated stems can
/// have, so all four are scaled down together to stay half a decibel below
/// full scale, exactly as `make_practice_tracks.py` did. Playback undoes the
/// gain (``StemFiles/storedGain``).
public enum StemWriter {
    /// Why stems could not be written.
    public enum Failure: Error, Equatable {
        /// A stem was missing from the set.
        case missingStem(Stem)
        /// A stem's audio could not be put into a buffer.
        case unwritable(Stem)
    }

    /// The loudest a stored sample may be, in dB below full scale.
    public static let ceiling = Decibels(-0.5)

    /// Writes `stems` into `folder` and returns the gain applied. Files are
    /// written beside their final names and moved into place last, so a
    /// half-written set never looks complete. `written` hears each stem
    /// as its file is done, for an import to show them appearing.
    @discardableResult
    public static func write(
        _ stems: [Stem: AudioSamples], to folder: URL, written: (Stem) -> Void = { _ in }
    ) throws -> Decibels {
        let ordered = try Stem.allCases.map { stem in
            guard let audio = stems[stem] else { throw Failure.missingStem(stem) }
            return (stem, audio)
        }
        let gain = gain(for: ordered.map(\.1))
        let factor = Float(pow(10, gain.value / 20))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (stem, audio) in ordered {
            try writeFLAC(audio, scaledBy: factor, as: stem, to: partURL(stem, in: folder))
            written(stem)
        }
        let headroom = try JSONSerialization.data(withJSONObject: ["gain_db": gain.value])
        try headroom.write(to: folder.appending(path: "headroom.json"), options: .atomic)
        for (stem, _) in ordered {
            let final = folder.appending(path: "\(stem.rawValue).flac")
            _ = try FileManager.default.replaceItemAt(final, withItemAt: partURL(stem, in: folder))
            let wav = folder.appending(path: "\(stem.rawValue).wav")
            if FileManager.default.fileExists(atPath: wav.path(percentEncoded: false)) {
                try FileManager.default.removeItem(at: wav)
            }
        }
        return gain
    }

    /// The gain, rounded to a thousandth of a decibel, that keeps every
    /// sample of every stem at or below ``ceiling``; zero when none is needed.
    static func gain(for stems: [AudioSamples]) -> Decibels {
        let peak = stems.flatMap(\.channels).reduce(Float(0)) { max($0, vDSP.maximumMagnitude($1)) }
        guard peak > 0 else { return Decibels(0) }
        let peakDB = 20 * log10(Double(peak))
        let needed = min(0, ceiling.value - peakDB)
        return Decibels((needed * 1000).rounded(.down) / 1000)
    }

    private static func partURL(_ stem: Stem, in folder: URL) -> URL {
        folder.appending(path: "\(stem.rawValue).part.flac")
    }

    private static func writeFLAC(
        _ audio: AudioSamples, scaledBy factor: Float, as stem: Stem, to url: URL
    ) throws {
        let scaled = AudioSamples(
            channels: audio.channels.map { vDSP.multiply(factor, $0) }, sampleRate: audio.sampleRate
        )
        do {
            try AudioFile.write(scaled, to: url, as: .flac)
        } catch {
            throw Failure.unwritable(stem)
        }
    }
}
