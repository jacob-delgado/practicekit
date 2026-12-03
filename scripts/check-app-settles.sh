#!/usr/bin/env bash
#
# Fail if the app is still busy a few seconds after launch.
#
# Usage:
#   scripts/check-app-settles.sh <app-executable> [seconds] [max-cpu-percent]
#
# Launches the executable on a small synthesized library (the UI-test
# library), waits `seconds` (default 8), then measures its CPU three times a
# second apart. An app with nothing to do sits near 0%; one whose window lays
# itself out without end (a SwiftUI update loop) sits near 100% while still
# showing a window and never crashing, which no build, lint or unit test
# sees. Unlike the UI tests this needs no Automation Mode, so it can run
# before every push.
set -euo pipefail

if [[ $# -lt 1 || $# -gt 3 || ! -x "$1" ]]; then
  sed -n '3,6p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
  exit 2
fi
# Absolute, since the app is started from a scratch folder below.
app="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
readonly app seconds="${2:-8}" ceiling="${3:-30}"

workdir="$(mktemp -d)"
trap 'kill "${pid:-}" 2>/dev/null || true; rm -rf "${workdir}"' EXIT

# Coverage builds write a profile where they run; keep it out of the repo.
(cd "${workdir}" && LLVM_PROFILE_FILE="${workdir}/app.profraw" \
  PRACTICEKIT_UI_TEST_LIBRARY="Song A|" exec "${app}" \
  -ApplePersistenceIgnoreState YES -opensOnTuner NO >/dev/null 2>&1) &
pid=$!
sleep "${seconds}"

if ! kill -0 "${pid}" 2>/dev/null; then
  echo "check-app-settles: the app quit or crashed within ${seconds}s of launch" >&2
  exit 1
fi
total=0
for _ in 1 2 3; do
  cpu="$(ps -o %cpu= -p "${pid}" | tr -d ' ')"
  total="$(awk -v t="${total}" -v c="${cpu:-0}" 'BEGIN { print t + c }')"
  sleep 1
done
average="$(awk -v t="${total}" 'BEGIN { printf "%.0f", t / 3 }')"
echo "check-app-settles: ${average}% CPU at rest (ceiling ${ceiling}%)"
if ((average > ceiling)); then
  echo "check-app-settles: the app is still busy after launch: a redraw or layout loop?" >&2
  echo "  sample it: sample <pid> 2 | less (look for layoutIfNeeded under the main thread)" >&2
  exit 1
fi
