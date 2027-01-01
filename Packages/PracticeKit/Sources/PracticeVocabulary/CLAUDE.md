# PracticeVocabulary (`Sources/PracticeVocabulary/`)

Values the journal stores and every module shares. The module exists so
the journal can name them without importing Practice, Quiz, Library or
AudioEngine: it depends on Theory alone, and a value the journal needs
moves here rather than the journal importing another module.

- **A raw value is a stored format.** The journal keeps these values by
  their raw values, reports carry some of them, and `Stem`'s raw values
  name each song's stem files, so a case is never renamed and a raw value
  never changes, `DayNumber`'s count of days from 2001-01-01 included: add
  a case instead. `scripts/check-journal-versions.sh` (`just lint`) checks
  the journal's columns; nothing yet checks the rest.
- **Values only.** No file I/O, no SwiftData, no audio: a type that needs
  any of them stays in its module, with an extension there if it must
  reach one of these (`MixSettings` in AudioEngine). SwiftLint's
  `swiftdata_in_journal` refuses SwiftData here.
- **`StemSettings` holds nothing on the heap** (no `String`, array or
  class): the audio thread copies it every block inside `MixSettings`.
  `PracticeRendererTests`' `aControlHoldsNothingOnTheHeap` checks it.
