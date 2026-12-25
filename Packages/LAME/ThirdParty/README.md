# Third-party code

Copied verbatim at a pinned version, never edited. Lint, size and secret gates
skip this folder. Each component is listed in the repository's `NOTICE`.

| Component | Version | License | Source | Tarball SHA-256 |
| --- | --- | --- | --- | --- |
| LAME | 3.100 | LGPL-2.0-or-later AND LGPL-2.1-or-later, as the app builds it (below) | [lame-3.100.tar.gz](https://downloads.sourceforge.net/project/lame/lame/3.100/lame-3.100.tar.gz) | `ddfe36cab873794038ae2c1210557ad34857a4b6bdc515785d1da9e175b1da1e` |

The License column is that of the files the app builds. Two source files
`lame/` keeps aren't built: `libmp3lame/fft.c`, which grants no license and may
fall under the GPL, and `libmp3lame/vector/xmm_quantize_sub.c`, which grants
the LGPL, version 2 or later, but holds `fft.c`'s transform in SSE (below).

`lame/` keeps only these files from the tarball, as released:

- `COPYING`, `LICENSE` and `README`;
- `include/lame.h`;
- every `.c` and `.h` file at the top of `libmp3lame/`;
- `libmp3lame/vector/` whole, whose `lame_intrin.h` the encoder includes
  (its `Makefile.am`, `Makefile.in` and the x86-only `xmm_quantize_sub.c`
  are kept too, and `Package.swift` excludes them from the build;
  `xmm_quantize_sub.c`'s `fht_SSE2` is `fft.c`'s transform in SSE, so it
  stays out for `fft.c`'s reason too).

The front end, the decoder (`mpglib`), the x86 assembly, and the Windows and
autotools files were left out.

LAME's README and LICENSE put the whole library under the LGPL, whose version
2 text is `COPYING`. Every compiled file that grants a license grants version
2 or later, but for `libmp3lame/gain_analysis.c` and `gain_analysis.h`:
version 2.1 or later. Three compiled headers, `libmp3lame/id3tag.h`,
`lameerror.h` and `lame_global_flags.h`, carry no notice, so the README and
LICENSE are their terms. LAME's tarball holds no 2.1 text, so `LGPL-2.1.txt`,
beside `lame/`, is gnu.org's, unchanged
(<https://www.gnu.org/licenses/old-licenses/lgpl-2.1.txt>, SHA-256
`20e50fe7aae3e56378ebf0417d9de904f55a0e61e4df315333e632a4d3555d95`). The app
ships both (a copy phase of `PracticeKit.xcodeproj`). `libmp3lame/fft.c` grants
none: its header says it "is kind of a derivative of a routine I once authored
and released under the GPL, so it may fall under the free software
foundation's restrictions". So the app doesn't build it (#564):
`Packages/LAME/AccelerateFFT/` implements its header, `fft.h`, on Apple's
Accelerate, PracticeKit's change to LAME, under the LGPL as the rest of LAME
is (`NOTICE`). `fft.c` stays here as released,
and only LAME's tests use it: `Tests/FFTComparison` builds it under other
names, to check it and its replacement against the exact transform. LAME's
`LICENSE` asks that changes to LAME go back to the LAME project under the
LGPL: this one is published here, in this repository, under the LGPL. Asked
whether to offer it to the LAME project too, the maintainer chose to keep it
here (2026-12-24). `Packages/LAME/CLAUDE.md` says how a later change is
recorded.

LAME's `configure` script was not run:
`Packages/LAME/Config/config.h` is written by hand for macOS. Approved by the
maintainer on 2026-12-03 for MP3 export.

It is a package of its own so that it builds only as its own dynamic library,
the package's `LAME` product: `libLAME.dylib` from SwiftPM, `LAME.framework`
from Xcode, which the app embeds in its Frameworks folder, where it can be
replaced, as the LGPL asks of a library other software uses. A target that
depends on the product links that library; LAME's code never enters it.

To update LAME:

1. Download the new release's tarball from SourceForge, where LAME publishes
   its releases (`lame/<version>/lame-<version>.tar.gz`), and record its
   SHA-256 in the table.
2. Replace `lame/` with the same files from the new release, as listed above,
   and read each file's license grant: a file under a license whose text
   isn't here gets that text beside `lame/`, in `NOTICE`, in the app
   target's copy phase for LAME's licenses (`PracticeKit.xcodeproj`), and in
   `scripts/check-release-app.sh`.
3. In `Packages/LAME/Package.swift`, update the version in the comment above
   `CLAME`, the `exclude:` list (files the new `libmp3lame/vector/` adds,
   renames or drops; `libmp3lame/fft.c` stays in it, and so does
   `vector/xmm_quantize_sub.c`, for its `fht_SSE2`, whatever the
   architectures), and the defines and header search paths, if the release
   changes what its build passes.
4. Compare the new `fft.h` and `fft.c` with the old. If `fft.h` declares
   other functions, or `fft.c` computes something else (its windows, or the
   order, scale or kind of its transforms), change
   `Packages/LAME/AccelerateFFT/fft_accelerate.c` to match, and add a dated
   line for the change to its header and to `NOTICE`, keeping the earlier
   ones. A function `fft.h` adds is renamed in `Tests/FFTComparison/lame_fft.c`
   too, as the others are, or the tests define it twice. `just test-lame`
   checks both against the exact transform, building the new `fft.c` as
   released. If the release moves `fft.c`'s functions into another file,
   leave that file out of `CLAME` too, or the library defines them twice.
5. Check `Packages/LAME/Config/config.h` against the new release's
   `config.h.in` and `configure.ac`: a macro the encoder now reads goes in,
   and its first line names the new version.
6. Update the version and LAME's copyright lines in `NOTICE`, from the
   README's and the source files' own, and the years and names in
   `App/Resources/Credits.html`, from LAME's README and the files the app
   builds.
7. Run `just test`, whose `MP3EncoderTests` encode through the new LAME, and
   `just build-release`, whose `scripts/check-release-app.sh` checks the app
   still ships it as a library of its own, every slice of it computing its
   FFTs with Accelerate's `vDSP_DFT_Execute` and none defining `fht_SSE2`,
   with its license texts, and that the About window's credits give its
   copyright notice.
8. Say why in the commit.
