#!/usr/bin/env bash
#
# Prints the warnings a UI test part's hang samples call for, as GitHub
# annotations naming the artifact the folder is uploaded as: "A UI test
# hung" for a sample of the app a hung test left stuck
# (sample-hung-app.sh's PracticeKit-<pid>.txt), and where the window
# server's spindump is when the watchdog took one
# (run-watching-window-server.sh). The spindump alone is no hung test: the
# window server froze, and the watchdog's error says so. Prints nothing for
# an empty or missing folder, the usual case.
#
# Usage:
#   scripts/ui-hang-warnings.sh <hang samples folder> <artifact name>
#
# CI's UI test parts run it after their tests (ci.yml, "Say which UI tests
# passed only on a retry"); the folder is just's test-ui-shard's
# tmp/hang-samples, where that recipe also names the spindump's file.
set -euo pipefail

usage() {
  sed -n '12,13p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
}

if (($# != 2)); then
  usage
  exit 2
fi
readonly folder="$1" artifact="$2"
readonly spindump="${folder}/window-server-spindump.txt"

if compgen -G "${folder}/PracticeKit-*.txt" >/dev/null; then
  echo "::warning::A UI test hung: ${artifact} has where."
fi
if [[ -e "${spindump}" ]]; then
  echo "::warning::The window server's spindump is in ${artifact}."
fi
