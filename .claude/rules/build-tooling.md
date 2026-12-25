---
paths:
  - "justfile"
  - "mise.toml"
  - "mise.lock"
  - "lefthook.yml"
  - "project.yml"
  - ".xcode-version"
  - "scripts/**"
  - "Tools/**"
---

# Build tooling

- **mise pins every tool exactly**, behind `minimum_release_age = "7d"`, with
  a lockfile for the two CI platforms (`macos-arm64`, `linux-x64`). After
  changing a pin, run `mise install && mise lock` and commit both files.
  `mise lock` verifies each tool's build attestations against Sigstore, so it
  needs network access to `tuf-repo-cdn.sigstore.dev`.
- **Xcode is pinned in `.xcode-version`** because mise cannot install it.
  Moving it is its own `build:` commit, and swift-syntax (`Tools/TestShape`)
  moves with it: its major version tracks the Swift toolchain (604 = Swift
  6.4).
- **`project.yml` is the Xcode project.** Never commit or hand-edit
  `PracticeKit.xcodeproj`; change `project.yml` and run `just gen`. Info.plist
  keys are `INFOPLIST_KEY_*` build settings; a key with no such setting
  (Sparkle's) goes in `App/Resources/Info.plist`, which `project.yml`
  merges in. The folders it names are Xcode's synchronized folders
  (`defaultSourceDirectoryType: syncedFolder`): name a folder, never its
  files, but for `App/Sources/Testing/UITestQuitSignal.swift`, which the
  UI tests compile from the app's folder by a reference of its own.
  Xcode keeps no patterns, so `just gen` turns an `excludes`
  pattern into the files it matches then, and a file added since is built
  until the next `just gen`. A file outside those folders, like a license
  NOTICE names, is listed by its path.
- **Script phases stay in Xcode's script sandbox**
  (`ENABLE_USER_SCRIPT_SANDBOXING`), which lets a phase read only what it
  declares: the `Lint` target's phase lists its configurations and the
  Swift files `just gen` writes to `swift-files.xcfilelist`. A file it
  newly reads goes in its `inputFiles`, never a sandbox exception.
- **`just` is the command runner.** Recipe names mirror the other repos'
  go-task names with `-` for `:` (`setup`, `test`, `test-cover`, `lint-*`,
  `fmt`, `check`), since `just` cannot use colons. A new gate becomes a
  `lint-*` recipe, joins `lint`'s dependencies, and runs in lefthook if it is
  fast enough for a commit, otherwise pre-push. A gate that reads a build
  product runs instead in, or right after, the recipe that builds it,
  which `check` or a test recipe depends on (`build-release`; `check-launch`,
  after `build`): a `lint-*` recipe reads the sources, and a build is
  minutes, not a commit's seconds. `just lint-just` checks the justfile's
  own formatting.
- **lefthook and CI run the same checks**, so a hook bypass only defers a
  failure. A hook gets a glob so it runs only on relevant staged files.
- **Coverage floors** (`coverage_min_*` in `justfile`) are regression
  guards; raise one deliberately, never automatically.
