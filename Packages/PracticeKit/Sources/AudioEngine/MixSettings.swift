import Audio
import Foundation
import Library

/// Where a stem sits between the speakers.
public enum Placement: String, Sendable, CaseIterable, Codable {
    /// Both speakers, as recorded.
    case center
    /// Folded to mono in the left speaker only.
    case left
    /// Folded to mono in the right speaker only.
    case right
}

/// One stem's fader strip.
public struct StemSettings: Equatable, Sendable, Codable {
    /// Linear gain, 0 (silent) to 1 (as separated); above 1 boosts.
    public var volume: Float = 1
    /// Left out of the mix unless another stem is soloed and this one is too.
    public var isMuted = false
    /// When any stem is soloed, only soloed stems play.
    public var isSoloed = false
    /// Where the stem sits between the speakers.
    public var placement = Placement.center

    /// Default settings: full volume, centered, neither muted nor soloed.
    public init() {}
}

/// Every stem's fader strip, plus the gain the stems were stored with.
///
/// One stored strip per stem rather than an array: the audio thread keeps a
/// copy of the mix from block to block, and an array's storage would be
/// freed there once the main thread replaced it.
public struct MixSettings: Equatable, Sendable {
    private var drums = StemSettings()
    private var bass = StemSettings()
    private var other = StemSettings()
    private var vocals = StemSettings()
    /// The gain applied when the stems were stored (`StemFiles.storedGain`),
    /// which the mix undoes.
    public var storedGain = Decibels(0)

    /// Every stem at its defaults.
    public init() {}

    /// One stem's strip.
    public subscript(stem: Stem) -> StemSettings {
        get {
            switch stem {
            case .drums: drums
            case .bass: bass
            case .other: other
            case .vocals: vocals
            }
        }
        set {
            switch stem {
            case .drums: drums = newValue
            case .bass: bass = newValue
            case .other: other = newValue
            case .vocals: vocals = newValue
            }
        }
    }

    /// The linear gain each stem plays at, after mute, solo, volume and the
    /// stored gain: what the mixer multiplies by.
    public func effectiveGain(of stem: Stem) -> Float {
        let anySoloed = drums.isSoloed || bass.isSoloed || other.isSoloed || vocals.isSoloed
        let strip = self[stem]
        let audible = anySoloed ? strip.isSoloed : !strip.isMuted
        guard audible else { return 0 }
        return strip.volume * Float(pow(10, -storedGain.value / 20))
    }
}

extension MixSettings {
    /// Whether `stem` alone is left out: it is silent, and every other stem
    /// is heard. With another stem soloed, muted or faded out, more than
    /// `stem` is gone, as with only the drums soloed.
    public func leavesOut(only stem: Stem) -> Bool {
        effectiveGain(of: stem) == 0
            && Stem.allCases.allSatisfy { $0 == stem || effectiveGain(of: $0) > 0 }
    }

    /// This mix with every stem but `stem` heard: no stem soloed, and the
    /// others unmuted and, if faded out, back up. `stem`'s own mute and
    /// fader stay as they are.
    public func hearingEvery(but stem: Stem) -> MixSettings {
        var heard = self
        for each in Stem.allCases {
            heard[each].isSoloed = false
            guard each != stem else { continue }
            heard[each].isMuted = false
            if heard[each].volume == 0 { heard[each].volume = 1 }
        }
        return heard
    }
}

extension MixSettings {
    /// What ``hearingEvery(but:)`` changes that is heard, as the coach
    /// says it: "vocals on, no part soloed", "drums up"; nil when every
    /// stem but `stem` is heard already.
    public func changesHearingEvery(but stem: Stem) -> String? {
        var changes: [String] = Stem.allCases.compactMap { each in
            guard each != stem else { return nil }
            if self[each].isMuted { return "\(each.spoken) on" }
            return self[each].volume == 0 ? "\(each.spoken) up" : nil
        }
        if Stem.allCases.contains(where: { self[$0].isSoloed }) {
            changes.append("no part soloed")
        }
        return changes.isEmpty ? nil : changes.joined(separator: ", ")
    }
}

/// The mix a run is played with: the song's saved mix, or the guitar part
/// off over it for this run only. An override leaves the saved mix as it
/// is; any change in the mixer ends it.
public enum RunMix: Equatable, Sendable {
    /// The song's mix as saved.
    case saved
    /// The guitar part (Guitar & Other) muted for playing it yourself,
    /// the rest as saved: No guitar.
    case guitarOff
    /// The guitar part muted with the rest of the band heard, as a run
    /// that tests the song is played: no stem soloed, and drums, bass and
    /// vocals unmuted and up (``MixSettings/hearingEvery(but:)``).
    case guitarOffForTheBand

    /// Whether the guitar part is off.
    public var guitarIsOff: Bool { self != .saved }

    /// `saved` as this run plays it.
    public func heard(_ saved: MixSettings) -> MixSettings {
        var heard =
            switch self {
            case .saved, .guitarOff: saved
            case .guitarOffForTheBand: saved.hearingEvery(but: .other)
            }
        if guitarIsOff { heard[.other].isMuted = true }
        return heard
    }
}

extension Stem {
    /// The stem as a sentence names it: "drums", "guitar and other".
    fileprivate var spoken: String {
        switch self {
        case .drums: "drums"
        case .bass: "bass"
        case .other: "guitar and other"
        case .vocals: "vocals"
        }
    }
}
