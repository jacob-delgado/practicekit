import Foundation

// Usage: StretchCompare <out-dir> <audio-file>...
// Renders every engine × case for a 20 s excerpt of each file, then measures:
//   lsd    round-trip log-spectral distance in dB (lower is better)
//   flux   round-trip onset-envelope correlation (higher is better)
//   drift  round-trip timing drift across 2 s segments in ms (lower is better)
//   timbre forward long-term spectrum deviation in dB, pitch-compensated (lower is better)
//   crest  forward transient sharpness relative to the input (1.0 = unchanged)
//   xrt    forward render speed in multiples of real time (higher is better)

struct Case {
    let speed: Double
    let semitones: Double
    var label: String { "speed\(Int(speed * 100))_semi\(semitones >= 0 ? "+" : "")\(Int(semitones))" }
}

let cases = ProcessInfo.processInfo.environment["ONE_CASE"] != nil ? [Case(speed: 0.75, semitones: 0)] : [
    Case(speed: 0.75, semitones: 0), Case(speed: 0.6, semitones: 0),
    Case(speed: 1, semitones: 1), Case(speed: 1, semitones: -2),
    Case(speed: 0.75, semitones: 1),
]
let engines: [any StretchEngine] = [
    ControlEngine(),
    SignalsmithEngine(), RubberBandEngine(realTime: false), RubberBandEngine(realTime: true),
    RubberBandEngine(realTime: false, together: true), RubberBandEngine(realTime: true, together: true),
    AppleTimePitchEngine(overlap: 8), AppleTimePitchEngine(overlap: 32),
]

let arguments = CommandLine.arguments.dropFirst()
guard let outPath = arguments.first, arguments.count > 1 else {
    print("usage: StretchCompare <out-dir> <audio-file>...")
    exit(2)
}
let outDir = URL(fileURLWithPath: outPath)
var csv = ["clip,case,engine,lsd,flux,drift,timbre,crest,xrt"]

for path in arguments.dropFirst() {
    let url = URL(fileURLWithPath: path)
    let clipName = url.deletingPathExtension().lastPathComponent
    let clip = try AudioIO.load(url, start: 60, duration: 20)
    let clipDir = outDir.appendingPathComponent(clipName)
    try FileManager.default.createDirectory(at: clipDir, withIntermediateDirectories: true)
    try AudioIO.save(clip, to: clipDir.appendingPathComponent("original.wav"))
    let originalMono = clip.mono
    let originalCrest = Metrics.onsetCrest(originalMono, sampleRate: clip.sampleRate)

    for testCase in cases {
        let caseDir = clipDir.appendingPathComponent(testCase.label)
        try FileManager.default.createDirectory(at: caseDir, withIntermediateDirectories: true)
        for engine in engines {
            let started = Date()
            let forward = try engine.render(
                clip, speed: testCase.speed, semitones: testCase.semitones)
            let elapsed = Date().timeIntervalSince(started)
            try AudioIO.save(forward, to: caseDir.appendingPathComponent("\(engine.name).wav"))
            let back = try engine.render(
                forward, speed: 1 / testCase.speed, semitones: -testCase.semitones
            ).fitted(to: clip.frames)
            let trip = Metrics.roundTrip(
                reference: originalMono, test: back.mono, sampleRate: clip.sampleRate)
            let timbre = Metrics.timbreDeviation(
                original: originalMono, render: forward.mono, semitones: testCase.semitones,
                sampleRate: clip.sampleRate)
            let crest = Metrics.onsetCrest(forward.mono, sampleRate: clip.sampleRate) / originalCrest
            let row = [
                clipName, testCase.label, engine.name,
                String(format: "%.2f", trip.logSpectralDistance),
                String(format: "%.3f", trip.fluxCorrelation),
                String(format: "%.1f", trip.driftMilliseconds),
                String(format: "%.2f", timbre),
                String(format: "%.2f", crest),
                String(format: "%.1f", forward.duration / elapsed),
            ]
            csv.append(row.joined(separator: ","))
            print(row.joined(separator: "\t"))
        }
    }
}

try csv.joined(separator: "\n").write(
    to: outDir.appendingPathComponent("results.csv"), atomically: true, encoding: .utf8)
print("wrote \(outDir.path)/results.csv")
