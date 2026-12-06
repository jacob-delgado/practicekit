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
without changing its key, loop it until it sticks. Around the songs, it plans
your practice, keeps a journal of it, and shows whether you are getting better.

> **Status: early development.** Each release is a single signed download
> that keeps itself up to date; you will not need Homebrew, Python or the
> Terminal.

## What it does

### Songs

- **Separate any song** into four stems on your Mac, with no upload, using
  [Demucs](https://github.com/facebookresearch/demucs) running natively through
  Apple's Core AI. Import from audio or video (lesson videos, phone clips).
- **Mix live**: a fader, mute and solo for each instrument.
- **Slow down and transpose** without changing pitch or tempo, and **correct
  tuning** when a recording is a little sharp or flat.
- **Loop** any section, with a rest between passes or a set number of them;
  name the song's sections, or start from suggested ones.
- **A click on the song's own beats** that follows the band where it speeds up
  or slows down, in the time signature you choose, and a guess at the key.
- **Record yourself** playing along through your audio interface; each take is
  lined up with the song to the sample and kept beside it.
- **Export practice tracks** (drums and bass only, no guitar, slowed, and more)
  as AAC, Apple Lossless, FLAC, WAV or MP3, tagged with the title and artwork.

### Practice

- **Today**: say how long you have, and PracticeKit plans the session: tuning,
  a warm-up, scales, chord changes and the song's hard parts, with a coach that
  notices when you are stuck. A step that runs over counts below zero in red.
- **Journal and Progress**: every session, rated, in a calendar and in
  12-week blocks; charts and plain verdicts on whether you are getting better.
- **Theory and cards**: the circle of fifths, keys on the fretboard, and flash
  cards that come back when you are about to forget them.

### Playing

- **Tuner** and **metronome** (accents, subdivisions, a spoken count, a speed
  trainer).
- **Play** through a pedalboard and amp drawn as hardware, with four rigs that
  can switch by song section or with a footswitch; play along with a drone, a
  drum groove, the metronome or a song with its guitar part off.
- **MIDI pedals** for hands-free control, **practice reports** to share with a
  teacher, and a **backup** of your library, journal and rigs.
- **Updates** install themselves, from releases signed for this app only.

## Requirements

A Mac with Apple silicon, running the latest macOS (macOS 27).

## Installing

1. Download the disk image (`PracticeKit-<version>.dmg`) from the
   [latest release](https://github.com/jacob-delgado/practicekit/releases/latest).
2. Open it and drag PracticeKit to your Applications folder.
3. The first time only: PracticeKit is not yet signed with an Apple Developer
   ID, so macOS will refuse to open it. Allow it once, either way:
   - Open it and choose **Done** in the warning. Then go to
     **System Settings → Privacy & Security**, scroll to **Security**, click
     **Open Anyway** and confirm with your password.
   - Or, in Terminal: `xattr -dr com.apple.quarantine /Applications/PracticeKit.app`

   After that it opens normally, and updates install themselves.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) for setting up the project, the checks
every change passes, and how changes land. [ARCHITECTURE.md](ARCHITECTURE.md) is
the map of the code.

## License

[MIT](LICENSE). Third-party components and models are listed in [NOTICE](NOTICE).
