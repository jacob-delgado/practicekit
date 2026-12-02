import AVFoundation
import CRubberBand
import CSignalsmith
import Foundation

protocol StretchEngine {
    var name: String { get }
    /// `speed` < 1 slows down; output length is input length / speed.
    func render(_ clip: Clip, speed: Double, semitones: Double) throws -> Clip
}

func outputLength(_ clip: Clip, speed: Double) -> Int {
    Int((Double(clip.frames) / speed).rounded())
}

struct SignalsmithEngine: StretchEngine {
    let name = "signalsmith"

    func render(_ clip: Clip, speed: Double, semitones: Double) throws -> Clip {
        let input = PlanarBuffer(clip)
        let output = PlanarBuffer(
            channels: clip.channels.count, frames: outputLength(clip, speed: speed))
        ss_render(
            Int32(clip.channels.count), Float(clip.sampleRate),
            input.readable, Int32(input.frames),
            output.writable, Int32(output.frames), Float(semitones))
        return output.clip(sampleRate: clip.sampleRate)
    }
}

struct RubberBandEngine: StretchEngine {
    let realTime: Bool
    var together = false
    var name: String {
        (realTime ? "rubberband-rt" : "rubberband-offline") + (together ? "-together" : "")
    }

    func render(_ clip: Clip, speed: Double, semitones: Double) throws -> Clip {
        let mode = realTime ? RubberBandOptionProcessRealTime : RubberBandOptionProcessOffline
        let channels = together ? RubberBandOptionChannelsTogether.rawValue : 0
        let options = Int32(
            bitPattern: mode.rawValue | RubberBandOptionEngineFiner.rawValue | channels)
        guard
            let state = rubberband_new(
                UInt32(clip.sampleRate), UInt32(clip.channels.count), options,
                1 / speed, pow(2, semitones / 12))
        else { return clip }
        defer { rubberband_delete(state) }
        let input = PlanarBuffer(clip)
        var collected = [[Float]](repeating: [], count: clip.channels.count)
        if realTime {
            feedRealTime(state, input: input, into: &collected)
            let delay = Int(rubberband_get_start_delay(state))
            collected = collected.map { Array($0.dropFirst(delay)) }
        } else {
            feedOffline(state, input: input, into: &collected)
        }
        return Clip(channels: collected, sampleRate: clip.sampleRate)
            .fitted(to: outputLength(clip, speed: speed))
    }

    private func feedOffline(
        _ state: RubberBandState, input: PlanarBuffer, into collected: inout [[Float]]
    ) {
        rubberband_set_expected_input_duration(state, UInt32(input.frames))
        rubberband_study(state, input.readable, UInt32(input.frames), 1)
        process(state, input: input, block: 8192, into: &collected)
    }

    private func feedRealTime(
        _ state: RubberBandState, input: PlanarBuffer, into collected: inout [[Float]]
    ) {
        let pad = Int(rubberband_get_preferred_start_pad(state))
        if pad > 0 {
            let silence = PlanarBuffer(channels: input.pointers.count, frames: pad)
            rubberband_process(state, silence.readable, UInt32(pad), 0)
            drain(state, channels: input.pointers.count, into: &collected)
        }
        process(state, input: input, block: 512, into: &collected)
    }

    private func process(
        _ state: RubberBandState, input: PlanarBuffer, block: Int, into collected: inout [[Float]]
    ) {
        var offset = 0
        while offset < input.frames {
            let count = min(block, input.frames - offset)
            let pointers = input.pointers.map { UnsafePointer<Float>?($0 + offset) }
            let isFinal: Int32 = offset + count >= input.frames ? 1 : 0
            rubberband_process(state, pointers, UInt32(count), isFinal)
            drain(state, channels: input.pointers.count, into: &collected)
            offset += count
        }
        drain(state, channels: input.pointers.count, into: &collected)
    }

    private func drain(_ state: RubberBandState, channels: Int, into collected: inout [[Float]]) {
        while true {
            let available = Int(rubberband_available(state))
            if available <= 0 { return }
            let chunk = PlanarBuffer(channels: channels, frames: available)
            let got = Int(rubberband_retrieve(state, chunk.writable, UInt32(available)))
            for channel in 0..<channels {
                collected[channel].append(
                    contentsOf: UnsafeBufferPointer(start: chunk.pointers[channel], count: got))
            }
        }
    }
}

struct AppleTimePitchEngine: StretchEngine {
    let overlap: Float
    var name: String { overlap == 8 ? "apple" : "apple-overlap\(Int(overlap))" }

    func render(_ clip: Clip, speed: Double, semitones: Double) throws -> Clip {
        guard
            let format = AVAudioFormat(
                standardFormatWithSampleRate: clip.sampleRate,
                channels: AVAudioChannelCount(clip.channels.count)),
            let source = AVAudioPCMBuffer(
                pcmFormat: format, frameCapacity: AVAudioFrameCount(clip.frames))
        else { throw AudioIOError.bufferAllocation }
        source.frameLength = AVAudioFrameCount(clip.frames)
        for (index, channel) in clip.channels.enumerated() {
            channel.withUnsafeBufferPointer {
                source.floatChannelData![index].update(from: $0.baseAddress!, count: clip.frames)
            }
        }

        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        let timePitch = AVAudioUnitTimePitch()
        timePitch.rate = Float(speed)
        timePitch.pitch = Float(semitones * 100)
        timePitch.overlap = overlap
        engine.attach(player)
        engine.attach(timePitch)
        engine.connect(player, to: timePitch, format: format)
        engine.connect(timePitch, to: engine.mainMixerNode, format: format)
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4096)
        try engine.start()
        player.scheduleBuffer(source)
        player.play()

        let wanted = outputLength(clip, speed: speed)
        let latency = Int((timePitch.latency * clip.sampleRate).rounded())
        let total = wanted + latency + 8192
        var collected = [[Float]](repeating: [], count: clip.channels.count)
        guard
            let block = AVAudioPCMBuffer(
                pcmFormat: engine.manualRenderingFormat, frameCapacity: 4096)
        else { throw AudioIOError.bufferAllocation }
        while collected[0].count < total {
            let status = try engine.renderOffline(4096, to: block)
            guard status == .success else { break }
            for channel in collected.indices {
                collected[channel].append(
                    contentsOf: UnsafeBufferPointer(
                        start: block.floatChannelData![channel], count: Int(block.frameLength)))
            }
        }
        engine.stop()
        collected = collected.map { Array($0.dropFirst(latency)) }
        return Clip(channels: collected, sampleRate: clip.sampleRate).fitted(to: wanted)
    }
}

/// Control: plain resampling-free passthrough with a known 1000-frame delay.
/// Validates the alignment and metrics (expect lsd≈0, flux≈1, drift 0).
struct ControlEngine: StretchEngine {
    let name = "control-delay"

    func render(_ clip: Clip, speed: Double, semitones: Double) throws -> Clip {
        let delayed = clip.channels.map { [Float](repeating: 0, count: 1000) + $0 }
        return Clip(channels: delayed, sampleRate: clip.sampleRate)
            .fitted(to: clip.frames)
    }
}
