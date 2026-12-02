# Spike: native Demucs separation (no Python)

Goal: find the engine that runs Demucs `htdemucs_ft` inside the app, with nothing for the user to
install. The default should use the GPU, and a "CPU only" setting is requested. All
measurements below were taken on an M1 Mac running macOS 27.2.1 with Xcode 27.2.

## Candidates

| Engine | Pin | License | Runtime |
|---|---|---|---|
| Core AI `.aimodel` + swift-vocal-isolation | library v1.3.1 (`18e85c6`); weights `arraypress/stems-demucs@fa4fdc9`, `stems-htdemucs_ft-float32.aimodel` (673 MB, `main.mlirb` sha256 `ae30bcb2…8079`) | MIT (code and weights) | Apple Core AI (macOS 27), GPU or CPU |
| demucs.cpp | `4edae49` (2026-11-06); weights `Retrobear/demucs.cpp@8f58ac0`, 4 × 84 MB f16 ggml | MIT | C++17 + Eigen, BLAS from Accelerate |
| demucs-mlx-swift | `8d97432` (2026-11-05) | MIT | MLX (GPU) |
| slaughters85j Core ML | `a914c07` | MIT | Core ML; **`htdemucs` only, not `_ft`** |

The reference is Python Demucs 4 `htdemucs_ft` run with `--shifts 0` (deterministic), `-d cpu`
and `--float32`, on 30-second clips of "Warning" (punk) and "Good Riddance" (acoustic). The
score is SDR in dB against that reference, using the same weights. Above about 40 dB the
difference is inaudible.

## Results

| Engine / mode | Speed (× real time) | SDR vs Python (drums / bass / other / vocals) |
|---|---|---|
| Python Demucs, CPU (reference) | 0.57 | — |
| **Core AI `htdemucs_ft`, GPU** | **4.2** | Warning 55 / 120 / 103 / 123; Riddance 86 / 117 / 103 / 99 |
| Core AI `htdemucs_ft`, GPU, verifying | 1.6–2.1 | identical to unverified; 0 segments recomputed |
| Core AI `htdemucs` (single model), GPU | 14.4 | not scored; it is a different model |
| Core AI, CPU (`_ft` and plain) | **crashes** | — |
| demucs.cpp `htdemucs_ft`, CPU, 8 threads | 0.27 | Warning 18 / 16 / 17 / 20; Riddance 0 / 13 / 24 / 26 |
| demucs-mlx-swift | not run | — |

The project's own benchmark for demucs-mlx-swift is `htdemucs_ft` on a 3:19 track in 96 s
on an M1 Pro, about 2× real time.

## Findings

1. **Core AI on the GPU is effectively identical to Python and about 7× faster.** It needs no
   third-party dependency beyond a small MIT Swift library, which could be vendored, and it uses
   the OS framework our macOS-27 target already has. A 3½-minute song takes about 50 s, compared
   with about 6 minutes in Python on the CPU.
2. **Core AI's CPU backend crashes on this OS build.** It segfaults in Apple's
   `libBNNS` (`BNNSGraphCompileMLIR`) while specializing either Demucs model for the CPU, which is
   an OS bug. Crash report: `~/Library/Logs/DiagnosticReports/SeparationCompare-2026-12-02-161842.ips`.
   Worth filing with Feedback Assistant.
3. **demucs.cpp works on the CPU but is the weakest option.** It runs at half the speed of Python,
   so a 3½-minute song takes about 13 minutes. It is 13–26 dB from the reference, which is
   audible, probably because of its f16 weights and different segmenting. It would also mean
   vendoring Eigen and the C++ sources.
4. **demucs-mlx-swift was not run.** Its build needs Xcode's optional Metal Toolchain download,
   and it pulls in about 30 packages through swift-transformers (swift-nio, async-http-client,
   swift-crypto and others). It is GPU-only, so it would not cover the CPU setting either.
5. **Verification on the GPU caught nothing on these clips.** The library's author reports an
   occasional bad GPU segment on long mixes, so the app keeps verification on by default, at
   twice the GPU time (still about 3× faster than Python).

## Recommendation

**Use Core AI with `htdemucs_ft` on the GPU, verifying, as the default and only engine for
phase 1.** The "CPU only" setting stays hidden until Apple fixes the Core AI CPU backend. The
app re-checks on each OS update, and an issue tracks the fix. demucs.cpp is the fallback if a
CPU path is needed sooner, at the cost of quality and speed described above. Weights download
on first import from the pinned revision, checked against the SHA-256 above.

## Reproduce

```sh
cd spikes/separation-compare && swift build -c release
.build/release/SeparationCompare separate <model.aimodel> gpu verify <out> <clip.wav>...
.build/release/SeparationCompare score <reference-dir> <out>
```

Reference stems come from `demucs -n htdemucs_ft -d cpu --shifts 0 --float32 --clip-mode none`.
The clips, stems and models are copyrighted or large, so they stay in the gitignored `tmp/sep/`.
