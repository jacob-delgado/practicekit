import Foundation

/// A pitch interval in semitones (100 cents). Fractions are allowed: a tuning
/// offset of `Semitones(0.17)` is 17 cents sharp.
public struct Semitones: Hashable, Sendable, CustomStringConvertible {
    /// The interval; negative is down.
    public let value: Double

    /// An interval of `value` semitones.
    public init(_ value: Double) {
        self.value = value
    }

    /// `+1 semitone`, `-2 semitones`, as the script's file names spell it.
    public var description: String {
        let number = value.formatted(.number.sign(strategy: .always()))
        return abs(value) == 1 ? "\(number) semitone" : "\(number) semitones"
    }
}

/// A gain in decibels.
public struct Decibels: Hashable, Sendable {
    /// The gain; negative attenuates.
    public let value: Double

    /// A gain of `value` dB.
    public init(_ value: Double) {
        self.value = value
    }
}
