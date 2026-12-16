import Foundation

/// Whether a rep was played with the song's guitar part in the mix.
public enum GuitarPart: Equatable, Sendable {
    /// In the mix, as recorded. A rep with the guitar left out and part
    /// of the band too (only the drums soloed) is kept as this: it isn't a
    /// run with the guitar off.
    case heard
    /// Left out (muted for playing along, or in the mixer) with drums, bass
    /// and vocals heard, so the person played the part themselves with the
    /// band.
    case silent
}
