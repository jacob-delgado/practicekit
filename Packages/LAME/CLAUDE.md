# Packages/LAME

LAME 3.100, vendored unchanged in `ThirdParty/` (its `README.md` says how to
update it), built as the app's own dynamic library, with one change of
PracticeKit's: `AccelerateFFT/fft_accelerate.c`, which computes `fft.h`'s
transforms on Accelerate in place of `fft.c` (NOTICE).

- **`ThirdParty/` is never edited.** A change to LAME goes in a file of
  PracticeKit's beside it, as `AccelerateFFT/` does, under the LGPL, version 2
  or later, as the rest of LAME is, and is published in this repository: LAME's
  `LICENSE` asks that changes go back under the LGPL.
- **Every change to LAME is dated.** A change to `fft_accelerate.c` adds a
  line, with the date, what changed and its issue, to the list in its header
  and to NOTICE's LAME entry, and keeps the lines before it. The LGPL asks
  that a modified library's files carry the date of any change (section
  2(b)).
- **`fft.c` and `vector/xmm_quantize_sub.c` stay out of `CLAME`.** `fft.c`
  may fall under the GPL, and `fht_SSE2`, in the other, is its transform in
  SSE. `scripts/check-release-app.sh` refuses an app whose LAME, in any of
  its slices, doesn't call `vDSP_DFT_Execute` or defines `fht_SSE2`. It
  reads symbols a strip keeps; were LAME to export only `lame.h`'s
  functions (an exports list, hidden visibility), `fht_SSE2` would be
  stripped, and that half of the check would need another way to see it.
- **The vDSP setups are made once, under `pthread_once`, and only read
  after.** Encoders run on several threads at once; everything else is on the
  caller's stack.
- **`just test-lame` checks the change against the exact transform, and
  `fft.c` too** (`Tests/`), as ⌘U does: the Unit plan runs LAME's tests.
  `FFTComparison` builds `fft.c` under other names: a target only the tests
  use, in no product. Xcode's Debug build for testing links `AccelerateFFT`
  into `LAME.framework` and into the test bundle as an object, not as a
  framework of its own (checked 2026-12-24); a target outside the tests that
  used `AccelerateFFT` or `CLAME` directly could change that
  (ARCHITECTURE.md, the LAME entry), so check the products again.
