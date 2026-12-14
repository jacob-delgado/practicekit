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
    /// says it: "vocals on, nothing soloed", "drums up"; nil when every
    /// stem but `stem` is heard already.
    public func changesHearingEvery(but stem: Stem) -> String? {
        var changes: [String] = Stem.allCases.compactMap { each in
            guard each != stem else { return nil }
            if self[each].isMuted { return "\(each.spoken) on" }
            return self[each].volume == 0 ? "\(each.spoken) up" : nil
        }
        if Stem.allCases.contains(where: { self[$0].isSoloed }) {
            changes.append("nothing soloed")
        }
        return changes.isEmpty ? nil : changes.joined(separator: ", ")
    }
}

extension MixSettings {
    /// What this mix leaves out of the band but `stem`, as the coach says
    /// it: "the vocals off and the bass soloed", "the drums down"; nil
    /// when every stem but `stem` is heard.
    public func bandLeftOutSaid(but stem: Stem) -> String? {
        let band = Stem.allCases.filter { $0 != stem }
        let soloed = band.filter { self[$0].isSoloed }
        var said: [String] = band.compactMap { each in
            if self[each].isMuted { return "the \(each.spoken) off" }
            return self[each].volume == 0 ? "the \(each.spoken) down" : nil
        }
        if !soloed.isEmpty, soloed.count < band.count {
            said.append("the \(soloed.map(\.spoken).formatted(.list(type: .and))) soloed")
        }
        return said.isEmpty ? nil : said.formatted(.list(type: .and))
    }
}

/// The mix a run is played with: the song's saved mix, or the guitar part
/// off over it for this run only. An override leaves the saved mix as it
/// is.
public enum RunMix: Equatable, Sendable {
    /// The song's mix as saved.
    case saved
    /// No guitar: the guitar part (Guitar & Other) muted for playing it
    /// yourself, the rest as saved. Any change in the mixer ends it.
    case guitarOff
    /// The guitar part muted for a run that tests the song, held by the
    /// session's step until the run is played or the step left; with
    /// `bandHeard`, the rest of the band heard too, as such a run is
    /// played: no stem soloed, and drums, bass and vocals unmuted and up
    /// (``MixSettings/hearingEvery(but:)``). A change in the mixer ends
    /// the band's part of it, never the guitar's.
    case guitarOffForTheTest(bandHeard: Bool)

    /// Whether the guitar part is off.
    public var guitarIsOff: Bool { self != .saved }

    /// `saved` with the person's change to `stem`'s strip, made in the
    /// mixer on the strip it shows (``shown(_:)``): only the control they
    /// changed, so what the run alone changes of the strip is never saved.
    public func savedMix(
        _ saved: MixSettings, changing stem: Stem, to strip: StemSettings
    )
        -> MixSettings
    {
        let before = shown(saved)[stem]
        var mix = saved
        func applyIfChanged<Control: Equatable>(_ control: WritableKeyPath<StemSettings, Control>) {
            if strip[keyPath: control] != before[keyPath: control] {
                mix[stem][keyPath: control] = strip[keyPath: control]
            }
        }
        applyIfChanged(\.volume)
        applyIfChanged(\.isMuted)
        applyIfChanged(\.isSoloed)
        applyIfChanged(\.placement)
        return mix
    }

    /// What is left of it after a change in the mixer: No guitar ends,
    /// and a test's band is no longer brought back, its guitar still off.
    public var afterAMixerChange: RunMix {
        switch self {
        case .saved, .guitarOff: .saved
        case .guitarOffForTheTest: .guitarOffForTheTest(bandHeard: false)
        }
    }

    /// What is left of it once the run that tests the song is over, or
    /// its step left: the person's own mix, the guitar still off.
    public var afterTheTest: RunMix {
        if case .guitarOffForTheTest = self { .guitarOff } else { self }
    }

    /// `saved` as the mixer shows it: for a test, the band as it is heard;
    /// the guitar's own strip as saved, whose No guitar says it's off, its
    /// solo too, though the band plays, so a solo saved can be taken off.
    public func shown(_ saved: MixSettings) -> MixSettings {
        guard self == .guitarOffForTheTest(bandHeard: true) else { return saved }
        var shown = saved.hearingEvery(but: .other)
        shown[.other].isSoloed = saved[.other].isSoloed
        return shown
    }

    /// `saved` as this run plays it: with the guitar off, Guitar & Other
    /// muted and its solo dropped, as a solo keeps a muted part heard, and
    /// the band plays.
    public func heard(_ saved: MixSettings) -> MixSettings {
        var heard = shown(saved)
        if guitarIsOff {
            heard[.other].isMuted = true
            heard[.other].isSoloed = false
        }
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
