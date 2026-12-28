@preconcurrency import AVFoundation
import PracticeVocabulary

/// A rig as a chain of Apple's audio units in an engine: the input the
/// guitar comes in on, alone, or a stereo pedal's two folded to one, as a
/// mono amp hears them; then gate, drive, amp (gain and a three-band EQ),
/// cabinet, then echo and room after the amp, whatever their place on the
/// board (docs/design.md, *Play*). It plays the guitar centered, as a
/// guitar amp is mono; the room adds the stereo. Passing a stereo pedal's
/// sound through, it plays the pedal's left and right as they come. Knob
/// values 0 to 10 are mapped to each unit's own range here.
@MainActor
package final class RigChain {
    /// How the chain plays the input it hears.
    package enum Route: Equatable, Sendable {
        /// One input alone, centered, as a mono amp plays it: 0 for
        /// input 1.
        case alone(Int)
        /// A stereo pedal's two sides, inputs 1 and 2, folded to one,
        /// their average, for the amp, then centered.
        case folded
        /// A stereo pedal's left and right as they come, through units
        /// that pass them as they come: the pedal's own sound.
        case stereo

        /// How `channel` is played among the `count` inputs there are,
        /// through the rig, or passed through as it comes in
        /// (`passingThrough`).
        package init(_ channel: InputChannel, among count: Int, passingThrough: Bool) {
            let inputs = channel.inputs(among: count)
            if inputs.second == nil {
                self = .alone(inputs.first)
            } else {
                self = passingThrough ? .stereo : .folded
            }
        }
    }

    /// Takes the guitar's input alone, or a pair's two: a converter,
    /// whose channel map reads them. It refuses to render a map of one
    /// input to two sides, and sums none, so the chain is mono up to the
    /// room, but for a pair passed through.
    private let pick = AVAudioUnitTimeEffect(
        audioComponentDescription: AudioComponentDescription(
            componentType: kAudioUnitType_FormatConverter,
            componentSubType: kAudioUnitSubType_AUConverter,
            componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0,
            componentFlagsMask: 0))
    private let gate: AVAudioUnitEffect
    private let drive = AVAudioUnitDistortion()
    private let driveTone = AVAudioUnitEQ(numberOfBands: 1)
    private let ampGain = AVAudioUnitDistortion()
    private let ampTone = AVAudioUnitEQ(numberOfBands: 3)
    private let cabinet = AVAudioUnitEQ(numberOfBands: 2)
    private let echo = AVAudioUnitDelay()
    private let room = AVAudioUnitReverb()
    /// Folds a pair to one: a mixer folds two channels to one at −3 dB
    /// each, their sum over √2 (``foldedVolume``).
    private let fold = AVAudioMixerNode()
    /// The volume the fold plays at, their average, as loud as one side
    /// when both play the same: set as it's connected, as a volume set
    /// before it's in the engine isn't kept.
    private static let foldedVolume = 1 / Float(2).squareRoot()

    /// The chain's units, first to last, after the guitar's input is
    /// taken alone.
    var units: [AVAudioNode] { [gate, drive, driveTone, ampGain, ampTone, cabinet, echo, room] }

    /// The node the source plays into: a capture of the guitar as it
    /// comes in is connected beside it.
    var entry: AVAudioNode { pick }

    /// A chain; nothing is connected until
    /// ``connect(from:playing:to:in:format:)``.
    package init() {
        gate = AVAudioUnitEffect(
            audioComponentDescription: AudioComponentDescription(
                componentType: kAudioUnitType_Effect,
                componentSubType: kAudioUnitSubType_DynamicsProcessor,
                componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0,
                componentFlagsMask: 0))
        // Measured on a 220 Hz tone: "squared" adds about seven times the
        // harmonics of a clean tone, an overdrive's crunch; "cubed" is
        // gentler, an amp breaking up. Harsher presets read as broken, not
        // as guitar tone.
        drive.loadFactoryPreset(.multiDistortedSquared)
        ampGain.loadFactoryPreset(.multiDistortedCubed)
        room.loadFactoryPreset(.mediumRoom)
    }

    /// Attaches the units to `engine`, if they aren't, and connects
    /// `source`, at `format`, through them to `destination`, played as
    /// `route` says, breaking the connections made before: again, at
    /// another format or input, as the devices or Settings change, or as
    /// a stereo pedal's sound is passed through or not. Throws when the
    /// engine refuses a connection, as for a source or a destination it
    /// doesn't hold.
    package func connect(
        from source: AVAudioNode, playing route: Route, to destination: AVAudioNode,
        in engine: AVAudioEngine, format: AVAudioFormat
    ) throws {
        for unit in [pick, fold] + units where unit.engine == nil { engine.attach(unit) }
        try engine.connectNode(source, to: pick, format: format)
        let mono = Self.format(format.sampleRate, kAudioChannelLayoutTag_Mono)
        let stereo = Self.format(format.sampleRate, kAudioChannelLayoutTag_Stereo)
        var previous: AVAudioNode = pick
        var through = mono
        switch route {
        case .alone(let input):
            pick.withAUAudioUnit { $0.channelMap = [NSNumber(value: input)] }
        case .folded:
            pick.withAUAudioUnit { $0.channelMap = [0, 1] }
            try engine.connectNode(pick, to: fold, fromBus: 0, toBus: 0, format: stereo)
            fold.outputVolume = Self.foldedVolume
            previous = fold
        case .stereo:
            pick.withAUAudioUnit { $0.channelMap = [0, 1] }
            through = stereo
        }
        for unit in units {
            try engine.connectNode(previous, to: unit, format: through)
            previous = unit
        }
        // The room, last, plays the guitar centered: Apple's reverb
        // renders silence from one channel to one, even bypassed.
        try engine.connectNode(previous, to: destination, format: stereo)
    }

    /// Samples at `rate` in the channels `layout` names.
    private static func format(_ rate: Double, _ layout: AudioChannelLayoutTag) -> AVAudioFormat {
        var channels = AudioChannelLayout()
        channels.mChannelLayoutTag = layout
        return AVAudioFormat(
            standardFormatWithSampleRate: rate,
            channelLayout: AVAudioChannelLayout(layout: &channels))
    }

    /// Sets every unit from `rig`.
    package func apply(_ rig: Rig) {
        applyGate(rig.gate)
        drive.bypass = !rig.drive.isOn
        drive.preGain = Float(-20 + rig.drive.drive * 4)
        drive.wetDryMix = Float(40 + rig.drive.drive * 6)
        let tone = driveTone.bands[0]
        tone.filterType = .highShelf
        tone.frequency = 2_500
        tone.gain = Float((rig.drive.tone - 5) * 2.4)
        tone.bypass = !rig.drive.isOn
        driveTone.globalGain = rig.drive.isOn ? Float((rig.drive.level - 5) * 2) : 0
        ampGain.bypass = rig.amp.gain <= 0
        ampGain.preGain = Float(-30 + rig.amp.gain * 4)
        ampGain.wetDryMix = Float(rig.amp.gain * 10)
        applyAmpTone(rig.amp)
        applyCabinet(rig.cabinet)
        echo.bypass = !rig.echo.isOn
        echo.delayTime = 0.05 + rig.echo.time / 10 * 0.75
        echo.feedback = Float(rig.echo.feedback * 9)
        echo.wetDryMix = Float(rig.echo.mix * 8)
        room.bypass = !rig.room.isOn
        room.loadFactoryPreset(
            rig.room.size < 4 ? .smallRoom : rig.room.size < 7 ? .mediumHall : .largeHall)
        room.wetDryMix = Float(rig.room.mix * 8)
        ampTone.globalGain = Float((rig.guitarVolume - 7) * 2)
    }

    private func applyGate(_ settings: Rig.Gate) {
        gate.bypass = !settings.isOn
        gate.withAUAudioUnit { unit in
            guard let parameters = unit.parameterTree else { return }
            // Below the threshold the expander shuts the sound off; 0 to 10
            // is -80 dB (only true silence) to -30 dB (quiet playing too).
            parameters.parameter(
                withAddress: AUParameterAddress(kDynamicsProcessorParam_ExpansionThreshold))?
                .value = AUValue(-80 + settings.threshold * 5)
            parameters.parameter(
                withAddress: AUParameterAddress(kDynamicsProcessorParam_ExpansionRatio))?
                .value = 50
        }
    }

    private func applyAmpTone(_ amp: Rig.Amp) {
        shape(ampTone.bands[0], .lowShelf, at: 120, knob: amp.bass)
        shape(ampTone.bands[1], .parametric, at: 800, knob: amp.middle)
        shape(ampTone.bands[2], .highShelf, at: 3_200, knob: amp.treble)
    }

    /// A tone control: 5 is flat; 0 and 10 cut and boost by 12 dB.
    private func shape(
        _ band: AVAudioUnitEQFilterParameters, _ type: AVAudioUnitEQFilterType, at frequency: Float,
        knob: Double
    ) {
        band.filterType = type
        band.frequency = frequency
        band.bandwidth = 1
        band.gain = Float((knob - 5) * 2.4)
        band.bypass = false
    }

    private func applyCabinet(_ choice: Rig.Cabinet) {
        let (low, high): (Float, Float) =
            switch choice {
            case .open1x12: (90, 6_500)
            case .closed4x12: (70, 4_800)
            case .direct: (20, 20_000)
            }
        cabinet.bands[0].filterType = .highPass
        cabinet.bands[0].frequency = low
        cabinet.bands[1].filterType = .lowPass
        cabinet.bands[1].frequency = high
        cabinet.bands.forEach { $0.bypass = choice == .direct }
    }
}

extension RigChain {
    /// Passes the sound straight through every unit, for a hardware modeler
    /// in front of the computer ("My pedal's sound"), or back to the rig.
    package func passThrough(_ isOn: Bool, otherwise rig: Rig) {
        if isOn {
            units.compactMap { $0 as? AVAudioUnitEffect }.forEach { $0.bypass = true }
        } else {
            units.compactMap { $0 as? AVAudioUnitEffect }.forEach { $0.bypass = false }
            apply(rig)
        }
    }
}
