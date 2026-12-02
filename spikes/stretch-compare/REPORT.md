# Spike: time-stretch / pitch-shift engine

Decides which engine slows down and transposes audio in the player and in exported
mixes, which in turn decides the project license (rubberband is GPL; the others are not).

## Candidates

| Engine | Version | License | Integration |
|---|---|---|---|
| Signalsmith Stretch | 1.4.0 (+ Signalsmith Linear 0.6.4) | MIT | header-only C++, vendored, behind a C shim |
| rubberband (R3 "finer" engine) | 4.0.0 | GPL-2.0-or-later (or paid commercial license) | C API; Homebrew build in this spike, vendored static lib if chosen |
| Apple `AVAudioUnitTimePitch` | macOS 27 | system framework | `AVAudioEngine` node |

Sources, pinned by tarball SHA-256:

- `signalsmith-stretch-1.4.0.tar.gz`: `077235709ecf2a358545e3ca7bdf32859f70f5c9afb4493e078bd753c9aff284`
- `linear-0.6.4.tar.gz`: `2cb10d84b96c626255ab46c4aa4c80f64ae532be487063cff6a08903c1445a56`

`Vendor/` keeps each tarball's headers, licenses and READMEs. The web demo (`web/`), the CLI
example (`cmd/`) and Linear's `tests/` were removed because nothing here builds them.

## Method

Each engine processed a 20-second excerpt (from 0:60) of three songs with different textures:
punk ("Warning"), synth-pop ("Sweet Disposition") and acoustic guitar with strings ("Good Riddance").
It ran five cases: 75% and 60% speed, +1 and −2 semitones, and +1 semitone at 75% speed.

| Metric | What it measures | Better |
|---|---|---|
| `lsd` | Round-trip log-spectral distance. The audio is processed, then the inverse is applied, and the result is compared with the original. Each 2-second segment is aligned on its own. | lower |
| `flux` | Round-trip correlation of the onset envelope, i.e. whether the rhythm survives | higher |
| `timbre` | Forward-only change in the long-term average spectrum, compensated for the pitch shift. Measures whether the sound keeps its tone color. | lower |
| `crest` | Transient sharpness of the forward render relative to the input. 1.0 means unchanged; lower means smeared attacks. | closer to 1 |
| `xRT` | Forward render speed, in multiples of real time, on one core of an M1 | higher |

A control engine (a pure 1000-sample delay) scores lsd 0.00, flux 1.000 and drift 0. This
confirms that the alignment and metric code is correct. Waveform SNR was dropped because every
phase-vocoder engine scrambles phase inaudibly, which drives SNR to about 0 dB for all of them.

**Caveat:** no objective metric is a full substitute for listening. The round-trip metrics also
penalize an engine twice, and at 1/0.6 ≈ 1.67× the inverse pass leaves Signalsmith's
documented sweet spot (0.75–1.5×).

## Results (mean over 3 songs × 5 cases)

| Engine | lsd ↓ | flux ↑ | timbre ↓ | crest (→1) | xRT ↑ |
|---|---|---|---|---|---|
| **Signalsmith** | **5.82** | **0.873** | **0.84** | 0.91 | 108 |
| rubberband, channels apart (default) | 8.58 | 0.743 | 1.28 | 0.84 | 16 |
| rubberband, `ChannelsTogether` | 6.91 | 0.808 | 0.95 | 0.84 | 16 |
| Apple, default (overlap 8) | 7.56 | 0.838 | 1.01 | 0.93 | **248** |
| Apple, overlap 32 | 8.96 | 0.811 | 1.05 | **0.99** | 71 |

By case:

- **Timbre on pure slow-downs** (75% / 60%): Signalsmith 0.19 / 0.18; Apple 0.32 / 0.40; rubberband together 0.37 / 0.42.
- **Transients at 60%**: Apple overlap-32 0.96; Apple 0.89; Signalsmith 0.76; rubberband 0.69.
- **Transposing at 100% speed** (lsd, +1 / −2 semitones): Signalsmith 4.51 / 5.31; Apple 6.08 / 7.74; rubberband together 6.25 / 7.19.

## Findings

1. rubberband doesn't lead on any metric. Its default channel handling also hurts mono compatibility. The GPL cost would buy nothing measurable.
2. Signalsmith is the most faithful overall: best spectral distance, onset correlation and timbre in every case. Its weakness is softer attacks at 60% speed.
3. Apple's unit keeps attacks sharpest, especially at overlap 32, and costs nothing to integrate. It colors the tone more, most of all when transposing.
4. All engines run far faster than real time; even rubberband manages 16×. CPU cost doesn't decide this.

## Recommendation (pending the listening test)

**Signalsmith Stretch, MIT.** It wins on most measures and keeps the project MIT. Under the
"prefer MIT on a close call" rule, rubberband isn't in contention. The one open question is
Signalsmith against Apple at 60% speed on strummed or percussive material. The blind listening
test decides that.

## Reproduce

```sh
cd spikes/stretch-compare
swift build -c release
.build/release/StretchCompare ../../tmp/stretch-renders <song.m4a>...   # ONE_CASE=1 for a quick run
```

The rendered audio is copyrighted, so it stays in the gitignored `tmp/`. The blind listening set
is built in `tmp/stretch-blind/` with its answer key in `KEY.md`.
