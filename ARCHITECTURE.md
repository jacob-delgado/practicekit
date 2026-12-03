# Architecture

## Shape

```text
App/ (SwiftUI, thin)  ──links──▶  Packages/PracticeKit (Swift package, all logic)
                                   └─ one module per responsibility, each tested from the CLI
```

The app target holds scenes, views and view models only. Everything that can
be tested without a window lives in the `PracticeKit` package, whose modules
are added as features land:

| Module | Responsibility | Status |
| --- | --- | --- |
| `Audio` | shared audio values: `AudioSamples`, `Semitones`, `Decibels` | started |
| `Library` | where the song library lives and what is in it | started |
| `Analysis` | tempo, tuning, loudness, waveform peaks (Accelerate) | started |
| `Separation` | Demucs `htdemucs_ft` on Core AI, model download and verification, writing stems | started |
| `Stretch` | time-stretch and pitch-shift (Signalsmith Stretch, MIT) | started |
| `AudioEngine` | live playback of four sample-locked stems, loops, speed trainer | planned |
| `Pipeline` | import (separate) and export (render practice mixes) | started |
| `Journal` | the practice journal in SwiftData: people, and what they practiced | started |
| `Navigation` | Back and Forward through the screens of a window | started |
| `Practice` | the method: its rules, session plans, the rep coach, the session clock | started |
| `Metronome` | metronome settings, synthesized click sounds, sample-accurate click track, tap tempo | started |
| `Tuner` | pitch detection (YIN) and what the tuner shows: note, cents, string, advice | started |

## The library on disk

The library (by default `~/Music/PracticeKit`) keeps the layout the original
Python script wrote, so an existing library opens as-is:

```text
<song>/
  stems/    drums, bass, other, vocals (.flac, 24-bit) + headroom.json
  mixes/    exported practice tracks
  info.json cached tempo and tuning
```

## Decisions and their evidence

- **Native Swift, not a web view**: playback, recording input, MIDI and a
  single downloadable app are all first-class on the platform.
- **Separation on Core AI**: matches Python Demucs at 55–123 dB SDR and runs
  about 7× faster on the GPU; its CPU backend currently crashes in macOS, so
  CPU-only mode waits for a fix. See `spikes/separation-compare/REPORT.md`.
- **Signalsmith Stretch**: best spectral fidelity of the three engines
  measured, and MIT, which keeps the app MIT. See
  `spikes/stretch-compare/REPORT.md`.
