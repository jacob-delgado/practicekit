# Package-size budget history

One row per change to `scripts/package-size-budgets.txt`: what moved, from
what to what, and why. The budgets file says why each number is that number
now; this file says how it got there.

| Date | Directory | Change | Why |
| --- | --- | --- | --- |
| 2026-12-03 | App/UITests | default 12 → 30 cohesive | The tuner made it 13: one UI test file per screen, as App/CLAUDE.md asks, plus the shared helpers. A cohesive ceiling, since every file has the same job. |
