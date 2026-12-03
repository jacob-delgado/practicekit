# PracticeKit

[![CI](https://github.com/jacob-delgado/practicekit/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/jacob-delgado/practicekit/actions/workflows/ci.yml)
[![CodeQL](https://github.com/jacob-delgado/practicekit/actions/workflows/codeql.yml/badge.svg?branch=main)](https://github.com/jacob-delgado/practicekit/actions/workflows/codeql.yml)
[![OpenSSF Scorecard](https://api.scorecard.dev/projects/github.com/jacob-delgado/practicekit/badge)](https://scorecard.dev/viewer/?uri=github.com/jacob-delgado/practicekit)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)
[![macOS 27](https://img.shields.io/badge/macOS-27-black?logo=apple)](#requirements)
[![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)](https://www.swift.org)
[![Conventional Commits](https://img.shields.io/badge/Conventional%20Commits-1.0.0-fe5196)](https://www.conventionalcommits.org)

A Mac app for practicing guitar along with the songs you love. PracticeKit
splits a song into drums, bass, vocals and the rest, then lets you play along
with any mix of them: mute the guitar and take its place, slow a hard part down
without changing its key, loop it until it sticks.

> **Status: early development.** Nothing is released yet. The first release
> will be a single download; you will not need Homebrew, Python or the Terminal.

## What it will do

- **Separate any song** into four stems on your Mac, with no upload, using
  [Demucs](https://github.com/facebookresearch/demucs) running natively through
  Apple's Core AI.
- **Mix live**: a fader, mute and solo for each instrument.
- **Slow down and transpose** without changing pitch or tempo, for learning a
  part, or matching a song recorded in a lower tuning.
- **Loop** any section, with a speed trainer that starts slow and speeds up a
  step each pass.
- **Correct tuning** automatically when a recording is a little sharp or flat,
  so a guitar tuned with a tuner sounds right with it.
- **Export practice tracks** (drums and bass only, no guitar, slowed, and more)
  for your phone or another player, tagged with the song's title and artwork.
- **Import from video**: lesson videos and phone clips (MOV, MP4) work too.

## Coming from `make_practice_tracks.py`

PracticeKit replaces the Python script. It separates with the same Demucs
model (`htdemucs_ft`), keeps the script's library layout, and exports the
same practice mixes under the same names, matched to the same loudness. It
does all of this without Python, ffmpeg, rubberband or the Terminal.

- **Your existing library opens as-is.** Move the script's `practice` folder
  to `~/Music/PracticeKit`, or choose its folder in Settings once that lands
  (#59). Stems, `info.json` and `transpose.txt` are read as the script wrote
  them.
- **Import** replaces running the script on new songs: drop them on the
  window or choose **File › Import Songs…**.
- **Export Practice Mixes…** (**File** menu, ⌘E) replaces its mix
  rendering, with the same options: format, 75% copies, loudness matching,
  and remaking files.
- **Not carried over:** adding mixes to Apple Music (dropped on purpose), and
  MP3 export, which follows in #74.

## Requirements

A Mac with Apple silicon, running the latest macOS (macOS 27).

## Installing (once the first release is out)

1. Download `PracticeKit.dmg` from the
   [latest release](https://github.com/jacob-delgado/practicekit/releases/latest).
2. Open it and drag PracticeKit to your Applications folder.
3. The first time only: PracticeKit is not yet signed with an Apple Developer
   ID, so macOS will refuse to open it. Open it once, then go to
   **System Settings → Privacy & Security**, scroll to **Security**, click
   **Open Anyway** and confirm. After that it opens normally, and updates
   install themselves.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) for setting up the project, the checks
every change passes, and how changes land. [ARCHITECTURE.md](ARCHITECTURE.md) is
the map of the code.

## License

[MIT](LICENSE). Third-party components and models are listed in [NOTICE](NOTICE).
