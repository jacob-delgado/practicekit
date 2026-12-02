#!/usr/bin/env bash
#
# Fail if a GitHub Action is not pinned to a full commit SHA with its version.
#
# Usage:
#   scripts/check-action-pins.sh
#
# A tag (`actions/checkout@v7`) can be re-pointed at any commit by whoever
# controls the action's repository, so a tag pin trusts the action's whole
# future. Every external `uses:` is therefore pinned to a 40-character SHA and
# carries a `# vX.Y.Z` comment naming the release, which is what Renovate reads
# and rewrites (ported from sound-barrier/recall). Local actions (./...) live
# in this repository and are exempt; what they `uses:` is not.
set -euo pipefail

# ACTION_PINS_ROOT is a seam for the test; unset, the gate checks this repo.
root="${ACTION_PINS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
readonly root
readonly sha_pin='^[^@[:space:]]+@[0-9a-f]{40}[[:space:]]+#[[:space:]]+v[0-9]'

if [[ ! -d "${root}/.github" ]]; then
  echo "check-action-pins: no .github directory under ${root}" >&2
  exit 2
fi

bad=0
while IFS=: read -r file number line; do
  ref="$(sed -E 's/^[[:space:]]*-?[[:space:]]*uses:[[:space:]]*//' <<<"${line}")"
  [[ "${ref}" == ./* ]] && continue
  if ! grep -qE "${sha_pin}" <<<"${ref}"; then
    echo "${file#"${root}/"}:${number}: ${ref}" >&2
    bad=$((bad + 1))
  fi
done < <(grep -rnE '^[[:space:]]*-?[[:space:]]*uses:[[:space:]]' "${root}/.github" --include='*.yml' --include='*.yaml' || true)

if ((bad > 0)); then
  echo >&2
  echo "check-action-pins: ${bad} action(s) not pinned as owner/repo@<40-char SHA> # vX.Y.Z" >&2
  exit 1
fi
echo "check-action-pins: every external action is pinned to a commit SHA."
