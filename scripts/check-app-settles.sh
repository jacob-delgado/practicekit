#!/usr/bin/env bash
#
# Fail if the app is still busy after launch.
#
# Usage:
#   scripts/check-app-settles.sh <app-executable> [seconds] [max-cpu-percent] [give-up-seconds]
#
# Launches the executable on a small synthesized library (the UI-test
# library), waits `seconds` (default 8), then measures how much CPU it uses
# over three-second windows until one is under the ceiling (default 30%), or
# fails after `give-up-seconds` (default 30). An app with nothing to do sits
# near 0%; one whose window lays itself out without end (a SwiftUI update
# loop) sits near 100% while still showing a window and never crashing, which
# no build, lint or unit test sees. Several windows, not one, because a slow
# machine (a busy CI runner) can still be finishing its launch at first.
# Unlike the UI tests this needs no Automation Mode, so it can run before
# every push.
#
# The CPU used is measured from the app's accumulated CPU time, not ps's
# %cpu, which on macOS is a decaying average that stays high for a while
# after a busy launch.
#
# First it refuses an app with the released app's bundle identifier, which
# xcodebuild reads from the project's Release configuration: macOS keeps an
# app's settings by its identifier, so a Debug build under it, this check's
# or a UI test's, would read and write a person's own PracticeKit settings,
# window frames included, which no API keeps out (App/CLAUDE.md, Settings).
# XCODEBUILD names another xcodebuild to ask.
set -euo pipefail

if [[ $# -lt 1 || $# -gt 4 || ! -x "$1" ]]; then
  sed -n '3,6p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
  exit 2
fi
# Absolute, since the app is started from a scratch folder below.
app="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
readonly app seconds="${2:-8}" ceiling="${3:-30}" give_up="${4:-30}"
readonly window=3
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly root xcodebuild="${XCODEBUILD:-xcodebuild}"

info="$(dirname "${app}")/../Info.plist"
if [[ ! -f "${info}" ]]; then
  echo "check-app-settles: ${app} has no Info.plist beside it, so whose settings it uses can't be told" >&2
  exit 2
fi
identifier="$(plutil -extract CFBundleIdentifier raw -o - "${info}")"
released="$("${xcodebuild}" -showBuildSettings -project "${root}/PracticeKit.xcodeproj" \
  -target PracticeKit -configuration Release 2>/dev/null \
  | awk '$1 == "PRODUCT_BUNDLE_IDENTIFIER" { print $3; exit }')" || true
if [[ -z "${released}" ]]; then
  echo "check-app-settles: could not read the released app's bundle identifier from ${xcodebuild}" >&2
  exit 2
fi
if [[ "${identifier}" == "${released}" ]]; then
  echo "check-app-settles: ${app} has the released app's bundle identifier (${released}), so it would change a person's PracticeKit settings." >&2
  echo "  Give the Debug configuration one of its own (PracticeKit.xcodeproj, PRODUCT_BUNDLE_IDENTIFIER)." >&2
  exit 1
fi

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
# Seconds of CPU the app has used so far ([[hh:]mm:]ss.ff from ps).
cpu_seconds() {
  ps -o time= -p "${pid}" | awk -F: '{ s = 0; for (i = 1; i <= NF; i++) s = s * 60 + $i; print s }'
}

waited=0
while true; do
  before="$(cpu_seconds)"
  sleep "${window}"
  if ! kill -0 "${pid}" 2>/dev/null; then
    echo "check-app-settles: the app quit or crashed after launch" >&2
    exit 1
  fi
  after="$(cpu_seconds)"
  percent="$(awk -v a="${after}" -v b="${before}" -v w="${window}" \
    'BEGIN { printf "%.0f", (a - b) / w * 100 }')"
  waited=$((waited + window))
  if ((percent <= ceiling)); then
    echo "check-app-settles: ${percent}% CPU at rest (ceiling ${ceiling}%)"
    exit 0
  fi
  if ((waited >= give_up)); then
    echo "check-app-settles: ${percent}% CPU after ${waited}s more (ceiling ${ceiling}%)" >&2
    echo "check-app-settles: the app is still busy after launch: a redraw or layout loop?" >&2
    echo "  sample it: sample <pid> 2 | less (look for layoutIfNeeded under the main thread)" >&2
    exit 1
  fi
done
