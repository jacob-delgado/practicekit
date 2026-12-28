@preconcurrency import AVFoundation

/// A rig as a chain of Apple's audio units in an engine: the input the
/// guitar comes in on, alone, as an amp plays one input; then gate, drive,
/// amp (gain and a three-band EQ), cabinet, then echo and room after the
/// amp, whatever their place on the board (docs/design.md, *Play*). The
/// room plays it in both ears. Knob values 0 to 10 are mapped to each
/// unit's own range here.
@MainActor
public final class RigChain {
    /// Takes the guitar's input alone: a converter, whose channel map
    /// reads that input. It refuses to render a map of one input to two
    /// sides, so the chain is mono up to the room.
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

    /// The chain's units, first to last, after the guitar's input is
    /// taken alone.
    var units: [AVAudioNode] { [gate, drive, driveTone, ampGain, ampTone, cabinet, echo, room] }

    /// The node the source plays into: a capture of the guitar as it
    /// comes in is connected beside it.
    var entry: AVAudioNode { pick }

    /// A chain; nothing is connected until
    /// ``connect(from:heardOn:to:in:format:)``.
    public init() {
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
    /// `source`, at `format`, through them to `destination`, its input
    /// `channel` alone, as an amp plays one input, breaking the
    /// connections made before: again, at another format or input, as the
    /// devices or Settings change. Throws when the engine refuses a connection, as
    /// for a source or a destination it doesn't hold.
    public func connect(
        from source: AVAudioNode, heardOn channel: InputChannel, to destination: AVAudioNode,
        in engine: AVAudioEngine, format: AVAudioFormat
    ) throws {
        for unit in [pick] + units where unit.engine == nil { engine.attach(unit) }
        try engine.connectNode(source, to: pick, format: format)
        let heard = NSNumber(value: channel.index(among: Int(format.channelCount)))
        pick.withAUAudioUnit { $0.channelMap = [heard] }
        let alone = Self.format(format.sampleRate, kAudioChannelLayoutTag_Mono)
        var previous: AVAudioNode = pick
        for unit in units {
            try engine.connectNode(previous, to: unit, format: alone)
            previous = unit
        }
        // The room, last, plays the guitar in both ears: Apple's reverb
        // renders silence from one channel to one, even bypassed.
        try engine.connectNode(
            previous, to: destination,
            format: Self.format(format.sampleRate, kAudioChannelLayoutTag_Stereo))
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
    public func apply(_ rig: Rig) {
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
    public func passThrough(_ isOn: Bool, otherwise rig: Rig) {
        if isOn {
            units.compactMap { $0 as? AVAudioUnitEffect }.forEach { $0.bypass = true }
        } else {
            units.compactMap { $0 as? AVAudioUnitEffect }.forEach { $0.bypass = false }
            apply(rig)
        }
    }
}
