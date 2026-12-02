---
paths:
  - "Taskfile.yml"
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
  `PracticeKit.xcodeproj`; change `project.yml` and run `task gen`. Info.plist
  keys are `INFOPLIST_KEY_*` build settings, not a plist file.
- **Taskfile task names match the other repos** (`setup`, `test`,
  `test:cover`, `lint:*`, `fmt`, `check`). A new gate becomes a `lint:*`
  task, joins `lint`'s `deps`, and runs in lefthook if it is fast enough for a
  commit, otherwise pre-push.
- **lefthook and CI run the same checks**, so a hook bypass only defers a
  failure. A hook gets a glob so it runs only on relevant staged files.
- **Coverage floors** (`COVERAGE_MIN_*` in `Taskfile.yml`) are regression
  guards; raise one deliberately, never automatically.
