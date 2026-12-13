#!/usr/bin/env bash
#
# Samples the app under the UI tests when a test hangs it, so CI keeps where
# its threads were stuck, then ends it, so that test fails and the rest run.
#
# Usage:
#   scripts/sample-hung-app.sh <app-executable> <folder> [after-seconds] [every-seconds]
#
# Runs beside the UI tests until stopped. Each test launches the app afresh,
# and none may run past its time allowance (180 s), so an app process alive
# `after-seconds` (default 150) is stuck in a hung test: its threads are
# sampled once, into <folder>/<executable>-<pid>.txt, before the test runner
# gives up on it. Nothing else keeps that trace on CI: xcodebuild's spindump
# goes into a result bundle that a step killed at its time limit never
# finishes writing (2026-12-11, twice). The sampled app is then ended: while
# it hangs, the test runner's calls into it wait too, so the time allowance
# never fires and the whole step runs to its limit (55 minutes lost on
# 2026-12-12); ended, its test fails at once, and its retry on CI or the
# next test starts. Looks every `every-seconds` (default 10). Only processes
# running the executable at that exact path count, not another copy of the
# app.
#
# On CI (`CI` set), the screen is pictured too, before the app is ended,
# into <folder>/<executable>-<pid>.png: the hung test's tearDown finds no
# window left to picture, and a dialog or prompt over the app shows only
# there. Never off CI, where the screen is a person's and shows whatever
# else they have open.
#
# Seams: SAMPLE_COMMAND replaces `sample` (called as <command> <pid>
# <seconds> -file <path>); SCREENCAPTURE_COMMAND replaces `screencapture`
# (called as <command> -x <path>); SAMPLE_ROUNDS stops after that many
# looks.
set -euo pipefail

usage() {
  sed -n '3,7p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
  exit 2
}

[[ $# -ge 2 && $# -le 4 ]] || usage
# Absolute, as the system shows a process it launched.
app="$1"
[[ "${app}" == /* ]] || app="$(pwd)/${app}"
readonly app folder="$2" after="${3:-150}" every="${4:-10}"
readonly sampler="${SAMPLE_COMMAND:-sample}" rounds="${SAMPLE_ROUNDS:-0}"
readonly capturer="${SCREENCAPTURE_COMMAND:-screencapture}" on_ci="${CI:-}"
for number in "${after}" "${every}" "${rounds}"; do
  if [[ ! "${number}" =~ ^[0-9]+$ ]]; then
    echo "sample-hung-app: '${number}' is not a whole number of seconds or rounds" >&2
    exit 2
  fi
done
mkdir -p "${folder}"

# The pid and age in seconds of each process running ${app}; ps's etime is
# [[dd-]hh:]mm:ss.
running() {
  ps -axo pid=,etime=,comm= | awk -v app="${app}" '
    {
      pid = $1; age = $2; sub(/^ *[0-9]+ +[-0-9:]+ /, "")
      if ($0 != app) next
      days = 0
      if (index(age, "-")) { split(age, d, "-"); days = d[1]; age = d[2] }
      n = split(age, part, ":"); seconds = 0
      for (i = 1; i <= n; i++) seconds = seconds * 60 + part[i]
      print pid, days * 86400 + seconds
    }'
}

# The pids sampled so far, space-separated, as the macOS bash 3.2 has no
# associative arrays.
sampled=" "
round=0
while ((rounds == 0 || round < rounds)); do
  round=$((round + 1))
  while read -r pid age; do
    [[ -n "${pid}" && "${sampled}" != *" ${pid} "* ]] || continue
    ((age >= after)) || continue
    sampled+="${pid} "
    file="${folder%/}/$(basename "${app}")-${pid}.txt"
    echo "sample-hung-app: ${app##*/} (pid ${pid}) has run ${age}s: sampling it into ${file}" >&2
    # A process that quits as it is sampled leaves nothing to keep.
    "${sampler}" "${pid}" 3 -file "${file}" >/dev/null 2>&1 \
      || echo "sample-hung-app: couldn't sample pid ${pid}" >&2
    if [[ -n "${on_ci}" ]]; then
      picture="${file%.txt}.png"
      "${capturer}" -x "${picture}" >/dev/null 2>&1 \
        || echo "sample-hung-app: couldn't picture the screen as pid ${pid} hung" >&2
    fi
    echo "sample-hung-app: ending pid ${pid}, so its test fails and its retry, or the next test, runs" >&2
    # Gone already is as good as ended.
    kill -KILL "${pid}" 2>/dev/null || true
  done < <(running)
  if ((rounds == 0 || round < rounds)); then sleep "${every}"; fi
done
