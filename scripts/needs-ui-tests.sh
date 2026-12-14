#!/usr/bin/env bash
#
# Says whether a change needs the UI suite: prints `true`, or `false` when
# every file it changes is a document (Markdown anywhere, or anything under
# docs/). The app bundles none of them; the files in docs/ that code writes
# are checked against it by the unit tests, which still run. The UI suite
# holds four macOS runners for some forty minutes, so a change to the words
# alone should not wait on it.
#
# Usage:
#   git diff --name-only main... | scripts/needs-ui-tests.sh
#     reads the changed files' paths, one a line, from standard input
set -euo pipefail

usage() {
  sed -n '/^# Usage:/,/^set /{/^set /d;s/^# \{0,1\}//;p;}' "$0"
}

if (($# > 0)); then
  usage >&2
  exit 2
fi

count=0
while IFS= read -r path; do
  [[ -z "${path}" ]] && continue
  count=$((count + 1))
  case "${path}" in
    *.md | docs/*) ;;
    *)
      echo true
      exit 0
      ;;
  esac
done

# Nothing measured is no reason to skip: run them.
if ((count == 0)); then
  echo "needs-ui-tests: no changed files listed, so the UI suite runs" >&2
  echo true
  exit 0
fi
echo false
