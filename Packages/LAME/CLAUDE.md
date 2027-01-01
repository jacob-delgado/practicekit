# Packages/LAME

LAME (LGPL), vendored in `ThirdParty/` (its `README.md` says how to update
it) and built as the app's own dynamic library. PracticeKit's one change to
it is `AccelerateFFT/fft_accelerate.c`, in place of `fft.c` (NOTICE).

- **`ThirdParty/` is never edited.** A change to LAME goes in a file of
  PracticeKit's beside it, as `AccelerateFFT/` does, under the LGPL, version 2
  or later, as the rest of LAME is, and is published in this repository: LAME's
  `LICENSE` asks that changes go back under the LGPL.
- **Every change to LAME is dated.** A change to `fft_accelerate.c` adds a
  line, with the date, what changed and its issue, to the list in its header
  and to NOTICE's LAME entry, and keeps the lines before it. The LGPL asks
  that a modified library's files carry the date of any change (section
  2(b)).
- **`fft.c` and `vector/xmm_quantize_sub.c` stay out of `CLAME`**: `fft.c`
  may fall under the GPL, and `fht_SSE2`, in the other, is its transform in
  SSE. `scripts/check-release-app.sh` checks the Release build, and sees
  `fht_SSE2` only while LAME's symbols aren't hidden (an exports list or
  hidden visibility would strip it).
- **Only the `LAME` product ships LAME's code.** A target here that depends
  on `CLAME` or `AccelerateFFT` stays in the tests and in no product, as
  `FFTComparison` does. `MP3EncoderTests` and `check-release-app.sh` find
  LAME's `lame_*` functions outside its library, but not `AccelerateFFT`'s:
  after a change to the targets, check what the build links.
