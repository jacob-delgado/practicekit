---
name: xcode-mcp
description: Work on PracticeKit through Xcode's MCP server - open the project, change the project file with Xcode's own tools, build and read warnings after each change, render previews, run the unit test plans, and close the workspace before a worktree goes. Use whenever Xcode's MCP tools are connected and code, the project, a view or a test is changing.
---

# Working through Xcode's MCP

Xcode's server answers with structured errors and a picture of the view
instead of a build log; `just` stays the gate. The tool names here are
those Xcode 27.3's headless server lists: check a name against the
server's tool list before relying on it.

## Open the project

- `XcodeOpenWorkspace` with the absolute path of the checkout's
  `PracticeKit.xcodeproj`, then pass its `workspaceIdentifier`
  (`XcodeListWorkspaces` lists it again) to each tool that takes one. Keep
  only this project open.
- With Xcode's headless server running (`xcrun mcp-server status`), the
  first call asks the person to approve the agent and the folder; until
  then the other tools refuse, saying so. If a tool hangs or refuses as a
  session starts, say so instead of retrying. `just xcode` opens the
  project without approving anything. Without the headless server the
  tools work on Xcode's windows (`XcodeListWindows`, a `tabIdentifier`).
- "Multiple project definition files": an older branch's `just gen` left
  `project.pbxproj` beside the project; `scripts/remove-generated-project.sh`
  removes it.

## Change the project with Xcode's tools

`PracticeKit.xcodeproj` is committed in Xcode's JSON format, and Xcode
writes it (`.claude/rules/build-tooling.md` says why each setting is so).
Source files are created, moved and edited with the ordinary file tools:
`App/Sources`, `App/Resources` and `App/UITests` are synchronized folders,
built with no change to the project.

- **A target's build setting:** `UpdateTargetBuildSetting` (every
  configuration). One configuration, or the whole project: `xcrun
  xcodeproj setting set` with `--config`, or without `--target`.
- **An Info.plist key:** `AddInfoPlist`. It rewrites
  `App/Resources/Info.plist` without its comments; the keys' reasons are in
  build-tooling.md.
- **An entitlement, a file's compiler flags, a file out of a target:**
  `AddEntitlement`, `UpdateFileCompilerFlags`, `XcodeRM` (to the Trash).
- **A new target:** `XcodeNewTarget` with `organizationIdentifier:
  io.github.jacob-delgado`; then unset on it, with `UpdateTargetBuildSetting`
  and no value, `MARKETING_VERSION`, `CURRENT_PROJECT_VERSION`,
  `MACOSX_DEPLOYMENT_TARGET`, `SWIFT_VERSION` (`just lint-targets` refuses
  them), `CODE_SIGN_STYLE`, `SDKROOT` and `SUPPORTED_PLATFORMS`; move its
  folder into `App/`; `XcodeSwitchScheme` back to `PracticeKit` if it took
  the active scheme. A UI test target goes in `TestPlans/UI.xctestplan`; a
  package's test target in `TestPlans/Unit.xctestplan` (`just
  lint-testplan`).
- **A build phase, or a file outside the synchronized folders:** `xcrun
  xcodeproj` (`--help`).
- **A synchronized folder's file in a second target:** Xcode's Target
  Membership box; unattended, edit `membership-exceptions` by hand in the
  existing one's form.
- **The scheme and the test plans:** Xcode's editors; unattended, edit the
  file by hand.
- **After a hand edit** of `project.xcproj`, let Xcode save it once (set a
  setting and unset it again) so the committed file is in Xcode's form.
- **Read `git diff PracticeKit.xcodeproj` after each change:** it holds the
  change and nothing else. A tool called while Xcode reloads the file can
  answer `{}` and change nothing. Leave Signing's Team and the project's
  Organization empty: the repository is public (`just lint-privacy`).

## After each change

- `BuildProject`, then `GetBuildLog` with `severity: warning`; fix every
  error and new warning before the next change. A Debug build runs
  SwiftLint and swift-format too (the `Lint` target), as warnings at their
  lines; `just lint` stays the strict gate. `XcodeRefreshCodeIssuesInFile`
  reads one file's diagnostics without a build.
- **A view change is looked at:** `RenderPreview` its previews
  (`App/CLAUDE.md`, *Previews*), open the image, and check it against the
  HIG. Not while a UI run holds the screen: `scripts/with-ui-lock.sh
  --status` exits 0 when none does (skill `ui-tests-local`).
- **2027 SDK APIs postdate most training data:** load Apple's
  `xcode-integration:swiftui-whats-new-27` and
  `xcode-integration:swiftui-specialist` skills before using a new API, or
  check it with `DocumentationSearch`.

## Tests

- **`Unit`**, the default plan, holds every package test target, with
  coverage: ⌘U, `RunAllTests` and `RunSomeTests` run it. Check with
  `XcodeListTestPlans` that `Unit` is active before `RunAllTests`.
  `GetCodeCoverage` reads the last run's; ask it about one file (`files:`),
  as its overall figure counts test files too. `GetTestList` lists tests
  once a `BuildProject` with `buildForTesting` has built them.
- **The gate runs the same plan:** `just test` and `just test-cover` build
  it with `xcodebuild`, the bundle in `tmp/unit-tests.xcresult`; `xcrun
  xcresulttool get test-results summary --path tmp/unit-tests.xcresult | jq
  .testFailures` says why one failed. A test that fails only in a full run:
  read what its time limit guards (`Packages/PracticeKit/CLAUDE.md`,
  *Tests*).
- **`ThreadSanitizer`** runs through `just test-tsan`; switch to it in
  Xcode only to chase a report, then switch back to `Unit`.
- **`UI` runs only through `just test-ui-only`**, never `RunAllTests` or
  `RunSomeTests`: the recipe takes the UI lock and checks the app settles
  first (skill `ui-tests-local`).
- Xcode builds into its own DerivedData and lints only Swift: a green build
  here is not `just check`.

## Before removing a worktree

`XcodeCloseWorkspace` on its project first: a folder Xcode's server still
holds hangs the server when it goes. If a fresh workspace then answers
"Missing package product" while older ones build, stop the server (`xcrun
mcp-server stop`) when no agent is mid-call, and reopen.
