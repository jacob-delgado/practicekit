# PracticeKit package (`Packages/PracticeKit/`)

All of the app's logic, as a Swift package that builds and tests from the
command line (`swift test --package-path Packages/PracticeKit`). The root
`CLAUDE.md` still applies; this holds the Swift rules for the package.

## The baseline, and where we depart from it

The [Swift API Design Guidelines](https://www.swift.org/documentation/api-design-guidelines/)
are the default. **Where they and this file disagree, this file wins only
because it describes what lint enforces here**; when a rule here fights
established Swift practice, change the rule. Departures worth naming:

- **No `@testable import`.** Common in Swift, refused here: tests use the
  public API, which keeps it honest (SwiftLint `no_testable_import`).
- **Arrange/Act/Assert markers** in every test (`Tools/TestShape`).

## Modules

- **One module per responsibility**, added when its first feature lands; the
  current set is whatever `Package.swift` declares (ARCHITECTURE.md has the
  plan). Never create an empty or speculative module.
- **Dependencies point one way**: feature modules (`Pipeline`, `AudioEngine`)
  depend on foundational ones (`Library`, `Analysis`, `Stretch`), never back.
  A cycle means a type is in the wrong module.
- **`public` is a decision.** Expose the smallest API the app needs; every
  `public` declaration has a doc comment (swift-format
  `AllPublicDeclarationsHaveDocumentation`). A seam only tests use (a
  looper driven with no device, `RigLooper.renderOffline`) is `package`:
  the test target, in this package, sees it, and the app doesn't.
- **Third-party code** (Signalsmith Stretch, LAME) enters through a small C
  or C++ target with a minimal C interface, wrapped by a Swift type that owns
  it. Vendored sources live in `ThirdParty/` at a pinned version with their
  checksum, and go in NOTICE.
- **LGPL code stays its own dynamic library.** LAME is a package of its own,
  `Packages/LAME`, and a target here depends on its `LAME` product, never on
  its `CLAME` target: a dynamic product of another package is linked as a
  library, while a target of this package that depended on LAME's would take
  LAME's code into every static target and test bundle above it
  (`MP3EncoderTests` checks).

## Swift style

- **Value types and enums first**; a class when identity or shared mutable
  state is the point.
- **Typed domain values**: semitones, playback rate, cents, decibels and stem
  names are types (`struct Semitones`, `enum Stem`), not bare numbers or
  strings. Units in names otherwise (`durationSeconds`).
- **Errors**: each module throws its own error enum, with cases a caller can
  act on. A failure every module meets alike is one shared enum, so the app
  handles it once: reading a file kept beside a song throws
  `SongFile.Failure` from Library, AudioEngine and Tabs. Typed throws
  (`throws(SomeError)`) only where callers switch over every case, as
  Swift's guidance advises; untyped `throws` otherwise. No `try!`, no
  `fatalError` for anything a user can cause.
- **Seams**: a dependency a test needs to replace is a small protocol
  declared beside its consumer, or a closure for a single operation; inject
  it through the initializer. File system and clock access go through seams
  in code that tests exercise.
- **Concurrency**: Swift 6 strict mode. Long work is `async` and cancellable
  (check `Task.isCancelled` / `try Task.checkCancellation()` in loops);
  shared mutable state is an `actor` or `Mutex`-guarded, except on the
  render and input threads: see
  [`Sources/AudioEngine/CLAUDE.md`](Sources/AudioEngine/CLAUDE.md). No
  `@unchecked Sendable` without a comment proving why it is safe.
- **No force unwraps** (`force_unwrapping` is lint-refused); use `guard let`
  or `#require` in tests.

## Tests

- `Tests/<Module>Tests/`, Swift Testing, one suite per type or behavior.
- Black-box through the public API, and the `package` seams made for
  tests; the test target imports the module plainly.
- A rule is unit tested here, never left to a UI test, which takes CI
  over half an hour and runs only on a pull request onto `main`; a UI
  test checks what the app adds (`App/CLAUDE.md`, *What a UI test is
  for*). A test double that copies the app's glue, as
  `ClickOwnersTwoWindowsTests`' `Owners` does, pins only this side of
  it.
- Audio fixtures are synthesized in the test (sine chords at a known pitch,
  clicks at a known tempo), never read from copyrighted recordings.
- File-system tests work in a fresh `FileManager.default.temporaryDirectory`
  subfolder and remove it with `defer`.
