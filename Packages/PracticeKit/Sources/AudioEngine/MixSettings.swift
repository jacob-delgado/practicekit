import Audio
import Foundation
import Library
import PracticeVocabulary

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
    /// The gain applied when the stems were stored, which the mix undoes
    /// (`StemFiles.gainToUndo`).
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
    /// The least a fader may read, in the mixer's whole percent, for its
    /// part to count as the band in a run that tests the song: the
    /// method's floor, a quarter, about 12 dB down, which keeps a part
    /// present enough to play against, where a bass under it gets lost
    /// on a laptop's speakers. A part under it may still be heard; the
    /// run just doesn't count as one with the band (the four reviews of
    /// 2026-12-30).
    public static let leastPercentHeard = 25

    /// Whether `stem` alone is left out: it is silent, and every other stem
    /// is heard, its fader at ``leastPercentHeard`` or more. With another
    /// stem soloed, muted or turned down under it, more than `stem` is
    /// gone, as with only the drums soloed.
    public func leavesOut(only stem: Stem) -> Bool {
        effectiveGain(of: stem) == 0
            && Stem.allCases.allSatisfy { $0 == stem || isHeard($0) }
    }

    /// This mix with every stem but `stem` heard: no stem soloed, and the
    /// others unmuted and, if turned down under ``leastPercentHeard``,
    /// back up full. `stem`'s own mute and fader stay as they are.
    public func hearingEvery(but stem: Stem) -> MixSettings {
        var heard = self
        for each in Stem.allCases {
            heard[each].isSoloed = false
            guard each != stem else { continue }
            heard[each].isMuted = false
            if heard[each].isTurnedDownTooLow { heard[each].volume = 1 }
        }
        return heard
    }

    /// Whether `stem` plays, its fader at ``leastPercentHeard`` or more.
    private func isHeard(_ stem: Stem) -> Bool {
        effectiveGain(of: stem) > 0 && !self[stem].isTurnedDownTooLow
    }
}

extension StemSettings {
    /// The fader as the mixer shows it, in whole percent, which the floor
    /// a run's band needs is read in.
    public var percentShown: Int { Int((volume * 100).rounded()) }

    /// Whether the fader reads under ``MixSettings/leastPercentHeard``:
    /// at 0, or up only a little.
    fileprivate var isTurnedDownTooLow: Bool { percentShown < MixSettings.leastPercentHeard }
}

extension MixSettings {
    /// What ``hearingEvery(but:)`` changes that is heard, as the coach
    /// says it: "vocals on, nothing soloed", "drums up to full", as a
    /// fader under the floor goes; nil when every stem but `stem` is heard
    /// already.
    public func changesHearingEvery(but stem: Stem) -> String? {
        var changes: [String] = Stem.allCases.compactMap { each in
            guard each != stem else { return nil }
            if self[each].isMuted { return "\(each.spoken) on" }
            return self[each].isTurnedDownTooLow ? "\(each.spoken) up to full" : nil
        }
        if Stem.allCases.contains(where: { self[$0].isSoloed }) {
            changes.append("nothing soloed")
        }
        return changes.isEmpty ? nil : changes.joined(separator: ", ")
    }
}

extension MixSettings {
    /// What this mix leaves out of the band but `stem`, as the coach says
    /// it, each fader as the mixer shows it: "the vocals off and the bass
    /// soloed", "the drums all the way down, the bass at 2% and the
    /// vocals at 10%"; nil when every stem but `stem` is heard.
    public func bandLeftOutSaid(but stem: Stem) -> String? {
        let band = Stem.allCases.filter { $0 != stem }
        let soloed = band.filter { self[$0].isSoloed }
        var said: [String] = band.compactMap { each in
            let strip = self[each]
            if strip.isMuted { return "the \(each.spoken) off" }
            if strip.volume == 0 { return "the \(each.spoken) all the way down" }
            return strip.isTurnedDownTooLow ? "the \(each.spoken) at \(strip.percentShown)%" : nil
        }
        if !soloed.isEmpty, soloed.count < band.count {
            said.append("the \(Self.listed(soloed.map(\.spoken))) soloed")
        }
        return said.isEmpty ? nil : Self.listed(said)
    }

    /// What a run needs of the band but `stem` to count, as the coach says
    /// it after what this mix leaves out: the method's floor, where a
    /// fader is under it, or else the band heard, unmuted and unsoloed.
    public func bandNeededSaid(but stem: Stem) -> String {
        let band = Stem.allCases.filter { $0 != stem }
        let parts = Self.listed(band.map(\.spoken))
        let named = parts.prefix(1).uppercased() + parts.dropFirst()
        guard band.contains(where: { !self[$0].isMuted && self[$0].isTurnedDownTooLow }) else {
            return "\(named) all need to be heard for this run to count."
        }
        return "\(named) each need \(Self.leastPercentHeard)% or more for this run to count."
    }

    /// "the drums", "the drums and bass", "drums, bass and vocals": as the
    /// app's sentences list, with no comma before the "and".
    private static func listed(_ parts: [String]) -> String {
        guard let last = parts.last, parts.count > 1 else { return parts.last ?? "" }
        return parts.dropLast().joined(separator: ", ") + " and " + last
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
    /// played: no stem soloed, and drums, bass and vocals unmuted and at
    /// ``MixSettings/leastPercentHeard`` or more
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
