#!/usr/bin/env bash
#
# Runs a command, the UI tests on CI, and stops it if the window server
# stops answering. On GitHub's macOS runners the window server froze
# mid-run, twice in one run of four parts (2026-12-14): a spindump showed
# two of its threads deadlocked in the virtual machine's GPU driver
# (AppleParavirtGPU). Nothing on that runner reached the screen again, so
# every test after it hung in its first call there until its time
# allowance, and the part ran on to the step's limit, half an hour lost a
# part. Stopped, it fails within two minutes, saying why, and CI reruns
# it on a fresh runner when nothing else failed (rerun-frozen-parts.yml;
# scripts/rerun-frozen-parts.sh looks for what this says as it stops).
#
# Usage:
#   scripts/run-watching-window-server.sh <command> [argument...]
#     exits as the command does, or 3 when the window server froze
#
# Every 30 seconds a new process asks the window server for the main
# display, as a test runner does as each test sets up. Left unanswered for
# 20 seconds twice running, the window server has frozen: the command is
# stopped, after a spindump of the window server into the file
# WINDOW_SERVER_SPINDUMP names, if it names one, since the stop leaves the
# result bundle unfinished. A question that fails at once can't tell, so
# the command runs on.
#
# Seams: WINDOW_SERVER_PROBE replaces the question (a shell command);
# WINDOW_SERVER_EVERY and WINDOW_SERVER_DEADLINE replace the 30 and 20
# seconds; SPINDUMP_COMMAND replaces `sudo -n spindump` (called as
# <command> WindowServer 5 -o <file>).
set -euo pipefail

usage() {
  sed -n '/^# Usage:/,/^#$/{/^# Usage:/d;/^#$/d;s/^# \{0,1\}//;p;}' "$0" >&2
  exit 2
}

(($# > 0)) || usage

readonly every="${WINDOW_SERVER_EVERY:-30}" deadline="${WINDOW_SERVER_DEADLINE:-20}"
for seconds in "${every}" "${deadline}"; do
  # No 0 (every question unanswered) and no leading 0 (bash reads octal).
  if [[ ! "${seconds}" =~ ^[1-9][0-9]*$ ]]; then
    echo "run-watching-window-server: '${seconds}' is not a whole number of seconds above 0" >&2
    exit 2
  fi
done
readonly default_probe="osascript -l JavaScript -e 'ObjC.import(\"CoreGraphics\"); \$.CGMainDisplayID()'"
readonly probe="${WINDOW_SERVER_PROBE:-${default_probe}}"
readonly spindump="${SPINDUMP_COMMAND:-sudo -n spindump}" spindump_file="${WINDOW_SERVER_SPINDUMP:-}"
on_github=false
[[ "${GITHUB_ACTIONS:-}" == true ]] && on_github=true
readonly on_github

# say prints a line, as a GitHub annotation of <kind> (error, warning) on CI.
#   say <kind> <line>
say() {
  local prefix=""
  [[ "${on_github}" == true ]] && prefix="::$1::"
  echo "${prefix}run-watching-window-server: $2" >&2
}

# Job control is on only to start a command, which then leads a process
# group of its own: ending the group ends it and what it forked (not the
# test runner and app, which launchd starts). Left on, it would hand the
# terminal to each `sleep` here, and a Ctrl-C would reach only that.
#   in_own_group <command> [argument...]  (sets `started`)
in_own_group() {
  set -m
  "$@" &
  started=$!
  set +m
}

# Said once: a question that fails would fail at every look.
said_cant_ask=false

# ask asks the window server, and sets `answered` to false when no answer
# comes within the deadline.
answered=true
ask() {
  in_own_group bash -c "${probe}" >/dev/null 2>&1
  local asking="${started}" waited=0
  answered=true
  while kill -0 "${asking}" 2>/dev/null; do
    if ((waited >= deadline)); then
      kill -KILL -- "-${asking}" 2>/dev/null || true
      wait "${asking}" 2>/dev/null || true
      answered=false
      return
    fi
    sleep 1
    waited=$((waited + 1))
  done
  if ! wait "${asking}" && [[ "${said_cant_ask}" == false ]]; then
    said_cant_ask=true
    say warning "couldn't ask the window server (${probe}), so the tests run on unwatched"
  fi
}

# record keeps a spindump of the window server, where its stuck threads
# show, in ${spindump_file}; spindump samples for 5 seconds, and gets 60.
record() {
  [[ -n "${spindump_file}" ]] || return 0
  mkdir -p "$(dirname "${spindump_file}")"
  # Word-split on purpose: the command may carry its own arguments.
  # shellcheck disable=SC2086
  in_own_group ${spindump} WindowServer 5 -o "${spindump_file}" >/dev/null 2>&1
  local recording="${started}" waited=0
  while kill -0 "${recording}" 2>/dev/null && ((waited < 60)); do
    sleep 1
    waited=$((waited + 1))
  done
  kill -KILL -- "-${recording}" 2>/dev/null || true
  if wait "${recording}" 2>/dev/null && [[ -s "${spindump_file}" ]]; then
    echo "run-watching-window-server: the window server's threads are in ${spindump_file}" >&2
  else
    say warning "couldn't record a spindump of the window server (${spindump})"
  fi
}

# stop_command ends the command's process group: ten seconds to end its own
# way, then it's ended.
stop_command() {
  kill -TERM -- "-${running}" 2>/dev/null || true
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    kill -0 "${running}" 2>/dev/null || break
    sleep 1
  done
  kill -KILL -- "-${running}" 2>/dev/null || true
  wait "${running}" 2>/dev/null || true
}

# stop ends the command and then the script, exiting <status>. A stop that
# comes before the script knows its command is kept: one before the command
# starts ends the script without starting it, and one as it starts ends it
# once the script knows it.
#   stop <status>
stopped_with=""
stop() {
  if [[ -z "${running:-}" ]]; then
    stopped_with="$1"
    return
  fi
  stop_command
  exit "$1"
}
# The command's group is its own, so a Ctrl-C or a closed terminal reaches
# only this script: it passes the stop on, and outlives nothing it started.
# Set before the command starts, so no stop finds the script without them.
trap 'stop 130' INT
trap 'stop 143' TERM
trap 'stop 129' HUP

[[ -z "${stopped_with}" ]] || exit "${stopped_with}"
in_own_group "$@"
readonly running="${started}"
[[ -z "${stopped_with}" ]] || stop "${stopped_with}"

misses=0
next_look=$((SECONDS + every))
while kill -0 "${running}" 2>/dev/null; do
  if ((SECONDS < next_look)); then
    sleep 1
    continue
  fi
  next_look=$((SECONDS + every))
  ask
  if [[ "${answered}" == true ]]; then
    misses=0
    continue
  fi
  misses=$((misses + 1))
  ((misses >= 2)) || continue
  # A command that ended while it was asked ends as it did.
  kill -0 "${running}" 2>/dev/null || break
  say error "the window server stopped answering (${deadline}s unanswered, twice), so no test can reach the screen on this runner. Stopping the tests, which leaves the result bundle unfinished; CI reruns this part on a fresh runner when nothing else failed (rerun-frozen-parts.yml). The freezes of 2026-12-14 were the virtual machine's GPU driver, not the app; the window server's spindump shows whether this one was too."
  record
  stop_command
  exit 3
done

status=0
wait "${running}" || status=$?
exit "${status}"
