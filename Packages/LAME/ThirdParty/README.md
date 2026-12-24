# Third-party code

Copied verbatim at a pinned version, never edited. Lint, size and secret gates
skip this folder. Each component is listed in the repository's `NOTICE`.

| Component | Version | License | Source | Tarball SHA-256 |
| --- | --- | --- | --- | --- |
| LAME | 3.100 | LGPL-2.0-or-later | [lame-3.100.tar.gz](https://downloads.sourceforge.net/project/lame/lame/3.100/lame-3.100.tar.gz) | `ddfe36cab873794038ae2c1210557ad34857a4b6bdc515785d1da9e175b1da1e` |

LAME keeps only its encoder (`libmp3lame`, with the `vector` folder whose
header it includes), `include/lame.h`, and `COPYING`, `LICENSE` and `README`;
the front end, the decoder (`mpglib`), the x86 assembly, and the Windows and
autotools files were left out. Its `configure` script was not run:
`Config/config.h` is written by hand for macOS. Approved by the maintainer on
2026-12-03 for MP3 export.

It is a package of its own so that it builds only as its own dynamic library,
the package's `LAME` product: `libLAME.dylib` from SwiftPM, `LAME.framework`
from Xcode, which the app embeds in its Frameworks folder, where it can be
replaced, as the LGPL asks of a library other software uses. A target that
depends on the product links that library; LAME's code never enters it.

To update it: download the new tag's tarball, check its SHA-256, replace the
folder, prune the same directories, update this table and `NOTICE`, and say
why in the commit.
