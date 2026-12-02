import AVFoundation
import Foundation
import VocalIsolation

// Usage:
//   SeparationCompare separate <model.aimodel> <gpu|cpu> <verify|noverify> <out-dir> <clip.wav>...
//   SeparationCompare score <reference-dir> <candidate-dir>
//
// `score` compares stems by name ({track}/{stem}.wav in both trees) and prints
// SDR in dB against the reference (Python Demucs, shifts=0). Same weights, so
// a faithful port lands far above audible differences (> 40 dB).

enum Failure: Error { case usage, buffer, missing(String) }

func readStereo(_ url: URL) throws -> [[Float]] {
    let file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
    let frames = AVAudioFrameCount(file.length)
    guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frames),
        let data = buffer.floatChannelData
    else { throw Failure.buffer }
    try file.read(into: buffer)
    return (0..<Int(buffer.format.channelCount)).map {
        Array(UnsafeBufferPointer(start: data[$0], count: Int(buffer.frameLength)))
    }
}

func writeStereo(_ channels: [[Float]], to url: URL) throws {
    guard
        let format = AVAudioFormat(
            commonFormat: .pcmFormatFloat32, sampleRate: 44_100,
            channels: AVAudioChannelCount(channels.count), interleaved: false),
        let buffer = AVAudioPCMBuffer(
            pcmFormat: format, frameCapacity: AVAudioFrameCount(channels[0].count)),
        let data = buffer.floatChannelData
    else { throw Failure.buffer }
    buffer.frameLength = AVAudioFrameCount(channels[0].count)
    for (index, channel) in channels.enumerated() {
        channel.withUnsafeBufferPointer { data[index].update(from: $0.baseAddress!, count: $0.count) }
    }
    try AVAudioFile(forWriting: url, settings: format.settings).write(from: buffer)
}

func sdr(reference: [[Float]], estimate: [[Float]]) -> Double {
    var signal = 0.0, noise = 0.0
    for (ref, est) in zip(reference, estimate) {
        for (r, e) in zip(ref, est) {
            signal += Double(r) * Double(r)
            noise += Double(r - e) * Double(r - e)
        }
    }
    return 10 * log10(signal / max(noise, 1e-20))
}

func separate(_ args: [String]) async throws {
    guard args.count >= 5 else { throw Failure.usage }
    let unit: DemucsSeparator.ComputeUnit = args[1] == "cpu" ? .cpu : .gpu
    let separator = try await DemucsSeparator(
        contentsOf: URL(fileURLWithPath: args[0]), computeUnit: unit, verifying: args[2] == "verify")
    let outDir = URL(fileURLWithPath: args[3])
    for path in args.dropFirst(4) {
        let url = URL(fileURLWithPath: path)
        let track = url.deletingPathExtension().lastPathComponent
        let input = try readStereo(url)
        let clock = ContinuousClock()
        let start = clock.now
        let stems = try await separator.separate(input, sampleRate: 44_100)
        let elapsed = clock.now - start
        let seconds = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
        let trackDir = outDir.appendingPathComponent(track)
        try FileManager.default.createDirectory(at: trackDir, withIntermediateDirectories: true)
        for (name, audio) in zip(DemucsSeparator.sources, stems.stems) {
            try writeStereo(audio, to: trackDir.appendingPathComponent("\(name).wav"))
        }
        let audioSeconds = Double(input[0].count) / 44_100
        print(String(format: "%@\t%@\t%@\t%.1f s\t%.2fx realtime\trecomputed=%d",
                     track, args[1], args[2], seconds, audioSeconds / seconds,
                     separator.recomputedSegments))
    }
}

func score(_ args: [String]) throws {
    guard args.count == 2 else { throw Failure.usage }
    let reference = URL(fileURLWithPath: args[0]), candidate = URL(fileURLWithPath: args[1])
    let tracks = try FileManager.default.contentsOfDirectory(atPath: reference.path).sorted()
    for track in tracks where !track.hasPrefix(".") {
        var line = [track]
        for stem in DemucsSeparator.sources {
            let ref = try readStereo(reference.appendingPathComponent("\(track)/\(stem).wav"))
            let est = try readStereo(candidate.appendingPathComponent("\(track)/\(stem).wav"))
            line.append(String(format: "%@ %.1f dB", stem, sdr(reference: ref, estimate: est)))
        }
        print(line.joined(separator: "\t"))
    }
}

let arguments = Array(CommandLine.arguments.dropFirst())
switch arguments.first {
case "separate": try await separate(Array(arguments.dropFirst()))
case "score": try score(Array(arguments.dropFirst()))
default:
    print("usage: SeparationCompare separate|score ...")
    exit(2)
}
