# Third-party code

Copied verbatim at a pinned version, never edited. Lint, size and secret gates
skip this folder. Each component is listed in the repository's `NOTICE`.

| Component | Version | License | Source | Tarball SHA-256 |
| --- | --- | --- | --- | --- |
| Signalsmith Stretch | 1.4.0 | MIT | [Signalsmith-Audio/signalsmith-stretch](https://github.com/Signalsmith-Audio/signalsmith-stretch/archive/refs/tags/1.4.0.tar.gz) | `077235709ecf2a358545e3ca7bdf32859f70f5c9afb4493e078bd753c9aff284` |
| Signalsmith Linear | 0.6.4 | MIT | [Signalsmith-Audio/linear](https://github.com/Signalsmith-Audio/linear/archive/refs/tags/0.6.4.tar.gz) | `2cb10d84b96c626255ab46c4aa4c80f64ae532be487063cff6a08903c1445a56` |
| LAME | 3.100 | LGPL-2.0-or-later | [lame-3.100.tar.gz](https://downloads.sourceforge.net/project/lame/lame/3.100/lame-3.100.tar.gz) | `ddfe36cab873794038ae2c1210557ad34857a4b6bdc515785d1da9e175b1da1e` |

Stretch 1.4.0 pins Linear 0.6.4 in its own build. The web demo (`web/`), the
command-line example (`cmd/`) and Linear's `tests/` were left out of the copy;
nothing here builds them. Chosen by `spikes/stretch-compare/REPORT.md`.

LAME keeps only its encoder (`libmp3lame`, with the `vector` folder whose
header it includes), `include/lame.h`, and `COPYING`, `LICENSE` and `README`;
the front end, the decoder (`mpglib`), the x86 assembly, and the Windows and
autotools files were left out. Its `configure` script was not run:
`Config/lame/config.h` is written by hand for macOS. It builds as its own
dynamic library (`libLAME.dylib`, the package's `LAME` product), embedded in
the app and replaceable there, which the LGPL asks of a library used by
other software. Approved by the maintainer on 2026-12-03 for MP3 export.

To update one: download the new tag's tarball, check its SHA-256, replace the
folder, prune the same directories, update this table and `NOTICE`, and say
why in the commit.
