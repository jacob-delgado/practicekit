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
public struct MixSettings: Equatable, Sendable {
    private var strips: [StemSettings] = Array(
        repeating: StemSettings(), count: Stem.allCases.count)
    /// The gain applied when the stems were stored (`StemFiles.storedGain`),
    /// which the mix undoes.
    public var storedGain = Decibels(0)

    /// Every stem at its defaults.
    public init() {}

    /// One stem's strip.
    public subscript(stem: Stem) -> StemSettings {
        get { strips[Self.index(of: stem)] }
        set { strips[Self.index(of: stem)] = newValue }
    }

    /// The linear gain each stem plays at, after mute, solo, volume and the
    /// stored gain: what the mixer multiplies by.
    public func effectiveGain(of stem: Stem) -> Float {
        let anySoloed = strips.contains { $0.isSoloed }
        let strip = self[stem]
        let audible = anySoloed ? strip.isSoloed : !strip.isMuted
        guard audible else { return 0 }
        return strip.volume * Float(pow(10, -storedGain.value / 20))
    }

    private static func index(of stem: Stem) -> Int {
        switch stem {
        case .drums: 0
        case .bass: 1
        case .other: 2
        case .vocals: 3
        }
    }
}
