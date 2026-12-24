## What this changes

<!-- One or two sentences: what changed and why. -->

## Related issue

<!-- Closes #123, or "none". -->

## Checklist

- [ ] `just check` passes locally, and `just test-ui-only` for the screens a UI change touches (CI runs the UI suite only nightly; name the suites that ran)
- [ ] Labeled `ui-tests` if its screens may differ on CI's macOS 27.0.x (the journal's rollbacks, a layout near 1024 points)
- [ ] New behavior starts from a failing test
- [ ] UI follows the Human Interface Guidelines and passes the accessibility audit
- [ ] Commit subjects follow Conventional Commits; one logical change per commit
- [ ] No new dependency without approval in the PR description
