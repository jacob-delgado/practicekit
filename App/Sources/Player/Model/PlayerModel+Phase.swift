import Audio
import AudioEngine
import Foundation
import Library
import PracticeVocabulary

/// Loading the song: whether it is loading, ready with its player or
/// unable to load, and the player its stems make.
extension PlayerModel {
    /// Loading the song's stems, ready with the player they make, or
    /// unable to load and why. One value, so there is a player exactly
    /// while the song is ready.
    enum Phase: Equatable {
        case loading
        case ready(PracticePlayer)
        case failed(LoadFailure)

        /// Whether the song has loaded, its player ready.
        var isReady: Bool {
            if case .ready = self { true } else { false }
        }

        static func == (lhs: Phase, rhs: Phase) -> Bool {
            switch (lhs, rhs) {
            case (.loading, .loading): true
            case (.ready(let left), .ready(let right)): left === right
            case (.failed(let left), .failed(let right)): left == right
            case (.loading, _), (.ready, _), (.failed, _): false
            }
        }
    }

    /// Whether the song failed to load: nothing to play or to mix.
    var cannotPlay: Bool {
        if case .failed = phase { true } else { false }
    }
}

extension PlayerModel {
    /// Why a song couldn't load.
    enum LoadFailure: Equatable {
        /// Its separated tracks are there but couldn't be read.
        case tracksUnreadable
        /// Its tracks were read, but the sound output wouldn't start.
        case soundUnavailable

        /// What happened and what to do, in a sentence or two.
        var message: String {
            switch self {
            case .tracksUnreadable:
                "This song's separated tracks couldn't be read. Check that your library's drive is "
                    + "connected and try again, or import the song again."
            case .soundUnavailable:
                "This song couldn't reach your speakers or headphones. Check Sound settings, "
                    + "then try again."
            }
        }
    }
}

extension PlayerModel {
    /// The player for `stems`, on `output`.
    static func makePlayer(_ stems: [Stem: AudioSamples]) throws -> PracticePlayer {
        #if DEBUG
            if UITestLibrary.soundUnavailable { throw NoSoundOutput() }
        #endif
        return try PracticePlayer(stems: stems, output: output)
    }

    #if DEBUG
        /// A UI test's stand-in for a sound output that won't start.
        private struct NoSoundOutput: Error {}
    #endif

    /// Speakers, except under UI test, where the player renders offline so
    /// tests never need a sound device.
    static var output: PracticePlayer.Output {
        #if DEBUG
            if UITestLibrary.isActive { return .offline }
        #endif
        return .speakers
    }
}
