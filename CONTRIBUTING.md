# Contributing to PracticeKit

## Setting up

1. **Xcode.** Install the version in `.xcode-version` from the Mac App Store or
   [Apple's developer downloads](https://developer.apple.com/download/all/), open
   it once, then run `xcodebuild -runFirstLaunch` to install its components.
2. **mise.** Install [mise](https://mise.jdx.dev), which provisions every other
   tool at the exact version `mise.toml` pins:

   ```sh
   mise trust && mise install
   ```

3. **Hooks.**

   ```sh
   just setup
   ```

   `just setup` installs the git hooks and `gh stack`, the GitHub CLI's
   extension for stacked pull requests, at its pinned version (it needs
   [gh](https://cli.github.com), signed in). `PracticeKit.xcodeproj` is
   committed: open it with `just xcode`, change it in Xcode or with
   `xcrun xcodeproj`, and leave Signing's Team and the project's
   Organization empty, as the repository is public.

## Day to day

| Command | Does |
| --- | --- |
| `just` | every recipe, with descriptions |
| `just run` | build and open the app |
| `just test` | unit tests (the packages and TestShape) and the gate scripts' tests |
| `just test-cover` | the packages' unit tests with the coverage floors |
| `just test-ui` | UI tests, including Apple's accessibility audit |
| `just test-ui-only LearnUITests` | the named UI test suites only |
| `just lint` | every linter |
| `just fmt` | format everything in place |
| `CI=true just check` | the full gate, as CI runs it, warnings failing (UI tests separately) |
| `just cloc` | lines of code by language, excluding what `.clocrc` lists |

In Xcode (`just xcode`), ⌘B builds the app and lints the Swift with
SwiftLint and swift-format, their findings in the Issue navigator beside
the compiler's. They are warnings, so ⌘R still runs the app, but `just
lint` and CI refuse them.

To clear a swift-format warning in Xcode, choose Editor ▸ Structure ▸
Format File (⌃⇧I), or run `just fmt`. Format File uses this repository's
`.swift-format`. Checked with Xcode 27.3: its source editor looks for a
`.swift-format` and passes it to the toolchain's swift-format, falling
back to the editor's own indentation only when there is none; and `xcrun
swift-format format` leaves a file in this tree as it is, but re-indents
the same file outside the tree to its default of two spaces.

⌘U runs the unit tests: the scheme's default test plan, `Unit`, holds
every test target of the packages, PracticeKit's and LAME's, with code
coverage, which the Report navigator shows. The UI tests are the `UI`
plan. Run them with `just test-ui-only`, which first checks that the app
settles after launch, rather than choosing the plan in Xcode: the whole
suite holds the screen for over an hour and a half.

If your clone is in `~/Desktop`, `~/Documents` or `~/Downloads`, macOS asks
"PracticeKitUITests-Runner would like to access files in your Desktop
folder" on every build, because the runner is re-signed each time. Keep the
build output outside those folders and the runner has nothing there to ask for:

```sh
export PRACTICEKIT_DERIVED_DATA="$HOME/Library/Developer/Xcode/DerivedData/PracticeKit"
```

Give each worktree a folder of its own (`…/PracticeKit-<worktree>`): a UI
run waits its turn only after its build, so two worktrees sharing one
folder would replace the app the other's run is testing.

Run `CI=true just check` before opening a pull request, and for a change a
user can see, the UI suites of the screens it touches (`just test-ui-only
LearnUITests`): CI runs the whole UI suite, which takes over an hour and a
half on one Mac, only nightly on `main` and on a pull request labeled
`ui-tests`, so these local runs are a pull request's UI check.

UI runs take the screen, so they take turns: `just test-ui-only` and
`just test-ui` build first, then wait until no other UI run on the Mac
holds the screen (one from this worktree, another worktree or another
clone), refuse to start on a locked screen, and keep each run's result
bundle in `tmp/ui-results/`. A waiting run says whose run it waits for,
and `scripts/with-ui-lock.sh --status` says who holds the screen. To
keep the screen for yourself a while, run `just hold-screen`: runs wait
until you press Return, or for 45 minutes.

## Working with Claude Code

Much of this project is built with [Claude Code](https://code.claude.com),
and the way it works here is in the repository, so a fresh clone works the
same way:

- **`CLAUDE.md` files** hold the rules: the root one for every session, one
  beside each area's code, and `.claude/rules/` for rules that load with the
  files they govern (Swift, the build, CI).
- **Skills** (`.claude/skills/`) hold the procedures: `land-batch` (a batch
  from plan to merged), `review-panel`, `ui-tests-local`, `xcode-mcp`,
  `release-prep` and `issues`. Claude loads one when the work calls for it,
  or you ask for it by name (`/land-batch`).
- **Reviewer agents** (`.claude/agents/review-*.md`): code, HIG,
  student, teacher, music, data engineer, DBA, cold-start, audio and
  architect, one agent a lens. Which of them review a change before its
  first push depends on what it changes (the `review-panel` skill's
  table).
- **Scripts** the workflow runs: the UI runs' lock (above), `just watch-pr
  <pr>`, which waits for a pull request's CI to fail, restart or end, and
  `just merge-when-green <pr> <sha>`, which merges by rebase only on a
  green `ci-gate` at that commit, current with `main`, and while the last
  nightly run is green or its cause is named as fixed.
- **Project settings** (`.claude/settings.json`) turn on the shared
  plugins and deny the commands that would publish a release, merge a
  pull request through the API, push a version tag, run the tag script
  or a release workflow, approve or change the `release` environment
  (REST or GraphQL), or make, read or set a signing key: releases are
  the maintainer's. They also deny `git stash`: worktrees share one stash,
  so a pop in one takes another's changes; set work aside in a commit. The rules fail closed: they name what an act
  touches, whatever its flags, so they stop some reads too. Most have a
  route of their own. The tag script: read it with Claude Code's Read
  tool or an editor, search it with the Grep tool, review it with `git
  diff <base> <tip> -- scripts/release/`, lint it with `just
  lint-shell`, stage it by its folder (`git add scripts/release`) or
  with `-A`, and commit a message that names it with `git commit -F
  <file>`. A ref: `git ls-remote`, or `gh api` on the singular `git/ref/`
  path. A release's date and its tag's commit: `scripts/release-date.sh`.
  Secrets and variables: `gh secret list`, `gh variable list`. An
  environment's settings have none but the web page. The deny list is a guardrail against a
  slip, not a lock: a rule matches a command as it is written, so the
  same action written another way gets through. What holds is the rule
  in `CLAUDE.md`, the tag ruleset (a `v*` tag can't move or go away, see
  *Releasing*), the check that a tag is release-please's release commit,
  the `release` environment's required reviewer, and `merge-when-green`'s
  refusal of the release pull request.

### First run, once a clone

1. Install Claude Code, then run `just agent-setup`. It installs the
   plugins the project settings turn on (`swift-lsp`, `clangd-lsp` for the
   vendored C and C++, and `code-review`, from Anthropic's official
   marketplace), and, if
   [xcode-build-server](https://github.com/SolaWing/xcode-build-server) is
   installed, points it at the checkout so `swift-lsp` understands `App/`
   (it reads Xcode's build log: build once through Xcode's MCP after). Run
   it again at any time; it does only what is missing.
2. Start Claude Code with `just claude` (arguments pass through, as `just
   claude --continue`). It loads Xcode's own plugin, its MCP server and
   skills, from the folder `xcrun agent plugin path --plugin-format claude`
   names for your Xcode, which changes with each Xcode build, so no path is
   kept. The first time Xcode's MCP opens the project, Xcode asks you to
   approve the agent and the folder.
3. Trust the folder when Claude Code asks. Project settings' deny rules
   apply before that; its plugins load after.

In a new worktree (`git worktree add tmp/wt-<name> …`), run `mise trust`
and, for `App/` code intelligence, `just agent-setup` there too: the
plugins are installed once a Mac, xcode-build-server once a checkout.

### What stays yours

Claude Code's memory of your sessions, your own settings
(`.claude/settings.local.json` and `~/.claude/`: an allow list, sounds,
hooks), the plugin installs and the trust prompt, which are one-time
steps on each Mac. Working notes go in `tmp/notes-<issue>/` (gitignored):
`RESUME.md`, dated "Now" lines newest first, is what a new session picks up
from, and plans and findings go in their issues.

## Code

- The app target (`App/`) is thin SwiftUI. Logic lives in the `PracticeKit`
  Swift package (`Packages/PracticeKit`), one module per responsibility, so it
  builds and tests from the command line with `swift test`. The gate runs
  the same tests from the `Unit` test plan, as Xcode's ⌘U does.
- Follow the [Swift API Design Guidelines](https://www.swift.org/documentation/api-design-guidelines/)
  and Apple's [Human Interface Guidelines](https://developer.apple.com/design/human-interface-guidelines/).
  `swift format` formats; SwiftLint enforces the rest.
- [CLAUDE.md](CLAUDE.md) holds the full conventions; they apply to every
  contributor, human or not.

## Tests

- Start from a failing test: for a bug, a test that reproduces it; for a
  feature, a test of the behavior a user relies on.
- Test the public interface only. `@testable import` is refused by lint.
- Mark every test's parts with `// Arrange`, `// Act` and `// Assert` comments;
  `just lint-testshape` checks them. Use `// Act & Assert` when the call sits
  inside its check, and labeled steps (`// Act: open the inspector`) for a
  flow whose intermediate states matter.
- Coverage floors live in `justfile`. They guard against regressions; they
  are not targets.

## Commit messages

[Conventional Commits](https://www.conventionalcommits.org): `type(scope)!: subject`,
with types `feat fix chore docs refactor test perf build ci revert style`.

- The subject is imperative, at most 72 characters, with no trailing period.
- The body explains why, wrapped at 72 characters.
- One logical change per commit; a pull request may hold several.
- A breaking change puts `!` in the subject and a `BREAKING CHANGE:` footer.
- Mark a change breaking only when it breaks something. To give a release a
  number of its own, add a `Release-As: 0.6.0` footer; the next release pull
  request takes that number (*Releasing*).
- Name issues in the pull request, not the commit message. release-please
  lists every issue a commit mentions as "closes" in its release pull
  request, so merging a release closes them all, finished or not.

The commit-msg hook and CI both run `scripts/check-commit-message.sh`.

## Pull requests

Every change lands through a pull request with a green `ci-gate`; `main` takes
no direct pushes. Name the branch for its main commit type (`feat/<slug>`,
`fix/<slug>`, `docs/<slug>`), keep it rebased on `main`, and expect it to be
merged by rebase, so every commit lands as written.

In a stack of pull requests, the macOS jobs (lint and unit tests) run on
the bottom one, which targets `main`, and on the top one once it is labeled
`full-ci`: the top holds every commit in the stack. The ones between run the
quick Linux checks only. The UI suite runs on a pull request only when it
is labeled `ui-tests`. GitHub gives a public repository five macOS runners
at once, and running every job on every pull request queued a 13-PR stack
for hours.

A stack lands whole, with `gh stack merge <top> --rebase`, which merges
every pull request up to the one named in one step, or none
(`merge-when-green` refuses each of them; skill `land-batch`). If a
stack's bottom is ever merged by hand, GitHub retargets the next onto
`main` without running anything, and `ci-gate` doesn't require it to be
current: rebase it on `origin/main`, push, and merge on that run.

## Dependencies

A new dependency, Swift package or vendored code alike, needs approval in the
pull request before it is added: name it and say why. Renovate proposes
updates in one pull request a month; skill `dependency-update` lands it.

No version younger than 7 days, unless it fixes a known vulnerability: the
commit names the advisory, or for Renovate's security pull request, which
skips the wait, its body does. A version's age is a date GitHub vouches
for:

- **An immutable release's** `published_at`: `scripts/release-date.sh
  <owner/repo> <tag>` exits 0. Its tag can't move, so the date dates the
  commit.
- **Otherwise, the first push that showed the version's exact commit** in
  a pull request here, which the pull request's timeline dates. An
  action's pin is a commit SHA, so the push that moves it shows it. A
  Swift package's commit is in `Package.resolved`: if Renovate's pull
  request leaves that file as it was, resolve it on the branch (`swift
  package resolve --package-path Packages/PracticeKit`) and push the
  change as a `build:` commit, and the count starts there.
- **A pull request that moves several pins** merges no sooner than 7 days
  after its last push that changed one, with `Package.resolved` still
  pinning the commits that push showed. mise holds its own tools to the
  week (`minimum_release_age`).

## Releasing

Only the maintainer releases. release-please keeps a release pull request
open from the Conventional Commits on main; merging it is the decision to
release. Then `release-please.yml` runs the gate, tags the commit and
dispatches `release.yml`, which builds the app, waits for the maintainer's
approval in the `release` environment, signs the update, attests the build,
publishes the GitHub release (disk image, update zip, SBOM, provenance,
SHA256SUMS) and adds the update to the appcast. Pre-releases (`v1.2.0-rc.1`)
are published as pre-releases and never offered as updates.

Before 1.0, release-please raises the patch for a feature and the minor for
a breaking change (`bump-patch-for-minor-pre-major` in
`release-please-config.json`). Each big feature gets a minor release of its
own (0.6, 0.7, …): the last commit of its pull request carries a
`Release-As: 0.6.0` footer, which sets the next release's number whatever
the commits since the last release would give.

Each minor release has a patch after it. Follow-up issues and nits written
while 0.x.0 is built go in 0.x.1's milestone, nits on its tracker issue,
and 0.x.1 is released when every one is fixed; one written during a patch
is fixed before that patch ships. A follow-up that changes stored data is
a breaking change, so it waits for the next minor release.

What only a person can check, such as a keyboard setting or how a mix
sounds on earbuds, is listed on the release's tracker as it's found, and
checked by hand on the release build before the patch's release pull
request merges.

One-time setup, in the repository's settings:

1. Make the update signing key with Sparkle 2's `generate_keys` (in Sparkle's
   release download, `bin/generate_keys`); it keeps the key in your login
   keychain. `generate_keys -p` prints the public key; `generate_keys -x
   sparkle-private-key.txt` exports the private key, to paste into GitHub
   and then delete. Claude Code's project settings deny reading a file of
   that name (or `key.txt`) anywhere on the Mac.
2. **Variables**: `SPARKLE_PUBLIC_KEY`, the public key. It is built into the
   app; without it the release build stops, because the app could never
   update.
3. **Environments**: a `release` environment with yourself as a required
   reviewer and the secret `SPARKLE_PRIVATE_KEY`, the exported private key.
   Only the job that signs updates can read it, and only after you approve.
4. **Pages**: deploy from the `gh-pages` branch; the first release creates it.
   The app checks `https://jacob-delgado.github.io/practicekit/appcast.xml`.
5. **Actions**: allow GitHub Actions to create and approve pull requests, so
   release-please can open its release pull request.
6. **Releases**: turn on release immutability (General › Releases). A
   published release's assets and tag can then never change, so a stolen
   token can't swap the disk image or move the tag to other code; a
   release that goes out wrong is withdrawn and the next version ships.
   As soon as a release is published, and before the appcast offers it,
   `release.yml` checks that GitHub locked it, with the assets the run
   built (`scripts/release/check-locked-release.sh`). When that check
   fails, nobody has been offered the release, and the run says what to
   do:
   - **Not locked** (the setting was off): first read the lock again.
     Re-run the run's `check-locked` job, and go on only once `gh api
     repos/{owner}/{repo}/releases/tags/vX.Y.Z --jq .immutable` prints
     `false`: deleting a release that is locked after all leaves a tag
     no release can use again, and spends the version. Then turn the
     setting on, delete the release, which keeps its tag (`gh release
     delete vX.Y.Z --yes`), and re-run the run's `publish` job. It
     publishes the release again, locked, from the files the run
     verified, and re-runs the jobs after it, which check it and offer
     it.
   - **Locked with other assets**: something changed the release between
     its upload and the check, and its tag can't move. Delete the
     release, find out how its assets changed, and ship the fix as the
     next version.
7. **Rules**: a tag ruleset for `v*`, "release tags", that restricts
   updates and deletions and blocks force pushes, with no bypass: no one,
   the workflows included, can move a release's tag or delete it.
   Creations stay open, because `scripts/release/push-release-tag.sh`
   creates the tag with the workflow's token, and a ruleset of a personal
   account can't name GitHub Actions as its bypass (GitHub answers 422,
   "Actor GitHub Actions integration must be part of the ruleset source
   or owner organization").
   - **What open creations reach**: anyone with write access, or a
     workflow run's token with `contents: write`, can push a new `v*`
     tag. `verify-release-ref.sh` refuses to release one that isn't
     release-please's release commit on `main`, unless its commit edits
     release.yml, and the `release` environment still waits for your
     approval before anything is signed for Sparkle.
   - **A tag on the next version that release-please didn't make**: it
     can't be removed, so that version is taken. The tag job fails,
     saying so. Ship the next version instead: a `Release-As:` footer on
     a commit to `main` names it, and its body says why the version was
     skipped.
   - **A tag job that failed after pushing the tag**, before release.yml
     ran: re-run the tag job. It finds the tag at the release commit
     with no release, and dispatches release.yml as a fresh run would.
     With the release published, or release.yml running for the tag, it
     does nothing. A draft release isn't published: gh leaves one when
     an asset fails to upload, as it publishes a release only once its
     assets are up, so the job releases the tag then too. Delete the
     draft on the Releases page once the release is out.
   - **If creations must close too**: a deploy key, or a GitHub App of
     the repository's own, held in the `release` environment, as the
     ruleset's bypass in place of GitHub Actions, with
     `push-release-tag.sh` pushing as it, and the creation rule added.
     Untried: confirm GitHub accepts the bypass before adding the rule.
   - **Check it** by reading it back: `gh api
     repos/{owner}/{repo}/rulesets --jq '.[] | select(.target == "tag")
     | .id'`, then `gh api repos/{owner}/{repo}/rulesets/<id> --jq
     '{enforcement, conditions, rules: [.rules[].type], bypass_actors}'`
     shows it active on `refs/tags/v*`, with update, deletion and
     non_fast_forward and no bypass. Never test it by pushing a `v*` tag:
     that tag could never be removed.
   - **What it costs**: a release's tag can't move or go away. A run
     that failed for a reason outside its commit (a runner, the network,
     an approval that timed out) re-runs on the same tag, which nothing
     moved. Only a fix to the code or to release.yml, which the tag's
     commit carries, ships as the next version, as an immutable
     release's must anyway.

Releases are signed ad hoc until a Developer ID is set up (#14), so the first
launch needs Open Anyway in System Settings > Privacy & Security.

## Security

Report security problems privately through
[GitHub security advisories](https://github.com/jacob-delgado/practicekit/security/advisories/new),
never in a public issue. See [SECURITY.md](SECURITY.md).
