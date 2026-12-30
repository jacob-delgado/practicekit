#!/usr/bin/env bash
#
# Runs a command, the unit tests' xcodebuild, and stops it once it has run
# a given time, keeping first where it and the processes it works with
# were. Three CI runs of a pull request (2026-12-30) stopped printing test
# results eleven minutes in and ran on to the job's limit: no test process
# was left, xcodebuild waited on, and a job its limit cancels skips the
# steps that keep its result bundle and crash reports. Stopped here first,
# the step fails with time left for them.
#
# Usage:
#   scripts/run-with-deadline.sh <seconds> <folder> <command> [argument...]
#     exits as the command does, or 124 when it ran past <seconds>
#
# Past the deadline, every process, with its parent and age, goes into
# <folder>/processes.txt; the command and every process named xcodebuild,
# DTServiceHub or xctest are sampled into <folder>/<name>-<pid>.txt; then
# the command's process group is interrupted, as Control-C would, which
# xcodebuild answers by closing its result bundle, and is ended if it
# hasn't in thirty seconds.
#
# Seams: SAMPLE_COMMAND replaces `sample` (called as <command> <pid> 3
# -file <path>); DEADLINE_SAMPLED replaces the names sampled, separated
# by spaces; DEADLINE_GRACE replaces the thirty seconds.
set -euo pipefail

usage() {
  sed -n '/^# Usage:/,/^#$/{/^#$/d;s/^# \{0,1\}//;p;}' "$0" >&2
  exit 2
}

(($# >= 3)) || usage
readonly seconds="$1" folder="$2"
shift 2
readonly grace="${DEADLINE_GRACE:-30}"
# No 0 and no leading 0 (bash reads octal).
for number in "${seconds}" "${grace}"; do
  if [[ ! "${number}" =~ ^[1-9][0-9]*$ ]]; then
    echo "run-with-deadline: '${number}' is not a whole number of seconds above 0" >&2
    exit 2
  fi
done
readonly sampler="${SAMPLE_COMMAND:-sample}"
readonly sampled_names="${DEADLINE_SAMPLED-xcodebuild DTServiceHub xctest}"
on_github=false
[[ "${GITHUB_ACTIONS:-}" == true ]] && on_github=true
readonly on_github

# say prints a line, as a GitHub annotation of <kind> (error, warning) on CI.
#   say <kind> <line>
say() {
  local prefix=""
  [[ "${on_github}" == true ]] && prefix="::$1::"
  echo "${prefix}run-with-deadline: $2" >&2
}

# The pids of the processes named in ${sampled_names}, one a line.
named_processes() {
  local pid command name wanted
  while read -r pid command; do
    name="${command##*/}"
    for wanted in ${sampled_names}; do
      [[ "${name}" != "${wanted}" ]] || echo "${pid}"
    done
  done < <(ps -axo pid=,comm=)
}

# record keeps every process, then samples the command and the processes
# named, each at once beside the others.
record() {
  local pid name samplers=()
  mkdir -p "${folder}"
  ps -axo pid,ppid,etime,command >"${folder}/processes.txt" \
    || say warning "couldn't list the processes"
  while read -r pid; do
    name="$(ps -o comm= -p "${pid}")" || continue
    "${sampler}" "${pid}" 3 -file "${folder}/${name##*/}-${pid}.txt" >/dev/null 2>&1 &
    samplers+=("$!")
  done < <({
    echo "${running}"
    named_processes
  } | sort -u)
  # Bash 3.2, macOS's, calls an empty array unbound.
  for pid in ${samplers[@]+"${samplers[@]}"}; do
    wait "${pid}" || say warning "couldn't sample a process (${sampler} exited non-zero)"
  done
  echo "run-with-deadline: the processes and their samples are in ${folder}" >&2
}

# stop_command interrupts the command's process group, and ends it if it
# hasn't ended its own way in ${grace} seconds.
stop_command() {
  kill -INT -- "-${running}" 2>/dev/null || true
  for ((waited = 0; waited < grace; waited++)); do
    kill -0 "${running}" 2>/dev/null || break
    sleep 1
  done
  kill -KILL -- "-${running}" 2>/dev/null || true
  wait "${running}" 2>/dev/null || true
}

# The command leads a process group of its own, so a stop ends what it
# started too. Job control is on only to start it.
set -m
"$@" &
running=$!
set +m
readonly running
trap 'stop_command; exit 130' INT
trap 'stop_command; exit 143' TERM
trap 'stop_command; exit 129' HUP

readonly deadline=$((SECONDS + seconds))
while kill -0 "${running}" 2>/dev/null; do
  if ((SECONDS >= deadline)); then
    say error "the command ran past its ${seconds}s deadline, so it is stopped, its processes kept first: $*"
    record
    stop_command
    exit 124
  fi
  sleep 1
done

status=0
wait "${running}" || status=$?
exit "${status}"
