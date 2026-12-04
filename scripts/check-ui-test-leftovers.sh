#!/usr/bin/env bash
#
# Fails when UI tests leave their temporary libraries behind. Each UI-test
# launch writes a song library of about 45 MB to the temporary folder; until
# the app swept earlier launches' away, a day of runs left 3,439 of them and
# filled the disk (2026-12-04). After a run, only the last few launches'
# may remain.
#
# Usage:
#   scripts/check-ui-test-leftovers.sh [folder] [most]
#     folder  where to look (default: the temporary folder, $TMPDIR)
#     most    the most leftovers allowed (default: 5)
set -euo pipefail

folder="${1:-${TMPDIR:-/tmp}}"
most="${2:-5}"

count=0
for item in "${folder%/}"/PracticeKitUITest* "${folder%/}"/UITestReview-*; do
  [[ -e "${item}" ]] && count=$((count + 1))
done

if ((count > most)); then
  echo "check-ui-test-leftovers: ${count} UI-test leftovers in ${folder} (most ${most}): is the app's sweep of earlier launches broken?" >&2
  exit 1
fi
echo "check-ui-test-leftovers: ${count} UI-test leftovers (most ${most})"
