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

`licenses/` holds the license texts of the package dependencies the app
ships, copied verbatim at the versions `Package.resolved` pins: Sparkle 2.10.1
and swift-vocal-isolation 1.3.1, each in a folder named as SwiftPM names its
checkout. The app's build copies them into its bundle (`project.yml`), beside
the vendored components' own, and `just build-release` fails when one is no
longer the license of the version it built: after a version change, copy
that version's `LICENSE` over the one here.

To update one: download the new tag's tarball, check its SHA-256, replace the
folder, prune the same directories, update this table and `NOTICE`, and say
why in the commit.
