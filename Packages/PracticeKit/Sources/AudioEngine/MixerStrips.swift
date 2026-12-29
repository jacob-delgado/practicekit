import Observation
import PracticeVocabulary

/// The mixer's strips as shown, one stored property a stem. A fader
/// dragged changes the mix about sixty times a second; a view reading its
/// strip from the whole mix would be drawn again for every stem's change,
/// each strip's controls laid out again with it. Here a view showing one
/// strip is told only as that strip changes: each is assigned whole from
/// the mix shown, and `@Observable` tells no view of an `Equatable` value
/// assigned whole and equal to what it was. A strip changed in place
/// would tell, equal or not.
@MainActor
@Observable
public final class MixerStrips {
    private var drums = StemSettings()
    private var bass = StemSettings()
    private var other = StemSettings()
    private var vocals = StemSettings()

    /// Every strip at its defaults.
    public init() {}

    /// `stem`'s strip, as shown.
    public subscript(stem: Stem) -> StemSettings {
        switch stem {
        case .drums: drums
        case .bass: bass
        case .other: other
        case .vocals: vocals
        }
    }

    /// Shows `mix`: each strip changed in it tells the views showing it.
    public func show(_ mix: MixSettings) {
        drums = mix[.drums]
        bass = mix[.bass]
        other = mix[.other]
        vocals = mix[.vocals]
    }
}
