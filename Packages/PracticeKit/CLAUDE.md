# PracticeKit package (`Packages/PracticeKit/`)

All of the app's logic, as a Swift package that builds and tests from the
command line (`swift test --package-path Packages/PracticeKit`); the gate
runs its tests from the `Unit` test plan (`just test`). The root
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
- **Third-party code** (Signalsmith Stretch) enters through a small C or
  C++ target with a minimal C interface, wrapped by a Swift type that owns
  it. Vendored sources live in `ThirdParty/` at a pinned version with their
  checksum, and go in NOTICE.
- **LGPL code stays its own dynamic library.** LAME is a package of its own,
  `Packages/LAME` (its `ThirdParty/README.md` says how to update it). A
  target here that calls it depends on `.product(name: "LAME", package:
  "LAME")` and writes `internal import CLAME`, which keeps LAME's C types
  out of the target's public interface; a test target that imports `CLAME`
  depends on the product too. LAME's code would end up in a static target,
  and in the app's binary, if a target in `Packages/LAME` that depends on
  `CLAME` shipped in a product that isn't `.dynamic`, if `CLAME` joined a
  second product there, if LAME's sources were copied back into this
  package, or if the app's Release build merged its libraries
  (`MERGED_BINARY_TYPE`). `MP3EncoderTests` checks the test bundle, and
  `scripts/check-release-app.sh`, which `just build-release` runs, checks
  the app.

## Swift style

- **Value types and enums first**; a class when identity or shared mutable
  state is the point.
- **Typed domain values**: semitones, playback rate, cents, decibels and stem
  names are types (`struct Semitones`, `enum Stem`), not bare numbers or
  strings. Units in names otherwise (`durationSeconds`).
- **Errors**: each module throws its own error enum, with cases a caller can
  act on. A failure every module meets alike is one shared enum, so the app
  handles it once: a write through the journal throws `Journal.Failure`
  whichever module makes it, SongTempo's or the app's. Typed throws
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
- **A picture a person brings in is re-encoded, never copied**
  (`CoverArt.cover`, in `Sources/Library/CoverArt+Picture.swift`). Covers
  end up in mixes shared with others, and a file can carry what ImageIO
  doesn't show (location, comments, bytes after the image). Why: an
  automated security review found a keep-the-original path that trusted
  ImageIO's tags.

## Tests

- `Tests/<Module>Tests/`, Swift Testing, one suite per type or behavior.
- Black-box through the public API, and the `package` seams made for
  tests; the test target imports the module plainly.
- A rule is unit tested here, never left to a UI test, which takes CI
  over half an hour and runs only nightly or on a pull request labeled
  `ui-tests`; a UI test checks what the app adds (`App/CLAUDE.md`,
  *What a UI test is for*). A test double that copies the app's glue, as
  `ClickOwnersTwoWindowsTests`' `Owners` does, pins only this side of
  it.
- **A test whose code crosses threads** runs each side on a thread of
  its own, as the app does (`ThreadCrossingTests`, `RenderThreadTests`),
  and its target goes in `TestPlans/ThreadSanitizer.xctestplan`, which
  nightly CI runs under Thread Sanitizer. The sanitizer sees only code
  built with it, so the test reads what crossed by subscript in its own
  code, never through a standard library copy or iterator
  (`append(contentsOf:)`, `for sample in buffer`); its own flags and
  counts are relaxed atomics, which order nothing, so what the code
  under test hands over is ordered by that code alone.
- Audio fixtures are synthesized in the test (sine chords at a known pitch,
  clicks at a known tempo), never read from copyrighted recordings.
- File-system tests work in a fresh `FileManager.default.temporaryDirectory`
  subfolder and remove it with `defer`.
- **A test double never blocks a thread to wait for other work** (a
  semaphore, a group's wait, a sleep): it holds the work at an `await`,
  on an `AsyncStream`, a continuation, or PipelineTests' `Event`, which
  waits until it happens, or a limit at most, without holding a thread. Swift's cooperative
  pool is as wide as the Mac has cores, three on CI's runner, so each
  blocked double takes a third of it from every other test until its
  wait ends, and on a pool of one thread
  (`LIBDISPATCH_COOPERATIVE_POOL_STRICT=1`) hangs the run for good,
  while ten cores here hide both. A seam that holds the work is made
  `async` where it isn't (the importer's move, a take's save): a
  synchronous closure still passes for it, so the app is unchanged.
  SwiftLint's `no_blocking_wait_in_tests` refuses them; a wait on a
  thread of its own, never the pool's (`LibraryDriveTests`), says so
  after its `disable:next`.
- **Apple's async API can block a pool thread too.** AVAssetReader's
  `outputProvider(for:)` answers `next()` by calling the synchronous
  `copyNextSampleBuffer`, which waits for Core Media's reads on the
  cooperative thread; three readers at once filled CI's pool and never
  finished (macOS 27.0.1, 2026-12-30). A test reads a file's packets
  with AudioToolbox (`StoredAudio`, in `ExportRetagTests.swift`); SwiftLint's
  `no_asset_reader_output_provider` refuses the provider everywhere.
- **A time limit on a wait that might never end allows for the whole
  target's run**: Swift Testing by default starts every test of a
  target at once, and a limit counts from then, so it spans the run on
  CI's three cores, not the test's own work. The separation model's
  and the import runner's 41 tests take 4 seconds alone, yet, queued
  for the pool behind other tests' renders and imports, they passed a
  one-minute limit on CI once the target took about that long, nothing
  stuck. Which waits a limit may guard: the root `CLAUDE.md`, *Working
  through Xcode*.
