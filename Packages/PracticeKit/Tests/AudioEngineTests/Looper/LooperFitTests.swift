import AudioEngine
import Testing

struct LooperFitTests {
    /// A looper at `looperRate` (none yet when nil) with `layers` kept,
    /// meeting an input at `inputRate`, and its fit.
    struct Case: Sendable, CustomTestStringConvertible {
        var looperRate: Double?
        var layers: Int
        var inputRate: Double
        var fit: LooperFit

        var testDescription: String {
            "\(looperRate.map { "\($0)" } ?? "none") with \(layers) layers, input \(inputRate)"
        }
    }

    @Test(arguments: [
        Case(looperRate: nil, layers: 0, inputRate: 48_000, fit: .makesAnew(layersLost: false)),
        Case(looperRate: 48_000, layers: 2, inputRate: 48_000, fit: .keeps),
        Case(looperRate: 48_000, layers: 0, inputRate: 48_000, fit: .keeps),
        Case(looperRate: 48_000, layers: 2, inputRate: 44_100, fit: .makesAnew(layersLost: true)),
        Case(looperRate: 44_100, layers: 0, inputRate: 48_000, fit: .makesAnew(layersLost: false)),
    ])
    func aLooperGoesOnOnlyAtTheInputsRate(_ meeting: Case) {
        // Act
        let fit = LooperFit(
            looperRate: meeting.looperRate, layers: meeting.layers, inputRate: meeting.inputRate)

        // Assert
        #expect(fit == meeting.fit)
    }
}
