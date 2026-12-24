# Third-party code

Copied verbatim at a pinned version, never edited. Lint, size and secret gates
skip this folder. Each component is listed in the repository's `NOTICE`.

| Component | Version | License | Source | Tarball SHA-256 |
| --- | --- | --- | --- | --- |
| Signalsmith Stretch | 1.4.0 | MIT | [Signalsmith-Audio/signalsmith-stretch](https://github.com/Signalsmith-Audio/signalsmith-stretch/archive/refs/tags/1.4.0.tar.gz) | `077235709ecf2a358545e3ca7bdf32859f70f5c9afb4493e078bd753c9aff284` |
| Signalsmith Linear | 0.6.4 | MIT | [Signalsmith-Audio/linear](https://github.com/Signalsmith-Audio/linear/archive/refs/tags/0.6.4.tar.gz) | `2cb10d84b96c626255ab46c4aa4c80f64ae532be487063cff6a08903c1445a56` |

Stretch 1.4.0 pins Linear 0.6.4 in its own build. The web demo (`web/`), the
command-line example (`cmd/`) and Linear's `tests/` were left out of the copy;
nothing here builds them. Chosen by `spikes/stretch-compare/REPORT.md`.

LAME, under the LGPL, is a package of its own: `Packages/LAME`.

To update one: download the new tag's tarball, check its SHA-256, replace the
folder, prune the same directories, update this table and `NOTICE`, and say
why in the commit.
