#!/usr/bin/env bash
#
# Tests for run-watching-window-server.sh, with stand-ins for the question
# it asks the window server (answered at once, never answered, left
# unanswered once only or every other time) and for `spindump`.
#
# Usage:
#   scripts/run-watching-window-server_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly watch="${here}/run-watching-window-server.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

# A question left unanswered only the first time it's asked.
once_slow="${workdir}/once-slow"
cat >"${once_slow}" <<'EOF'
#!/usr/bin/env bash
if [[ ! -e "${ASKED_ONCE}" ]]; then
  touch "${ASKED_ONCE}"
  sleep 60
fi
EOF
chmod +x "${once_slow}"
readonly once_slow

# A question left unanswered every other time: never twice running.
every_other_slow="${workdir}/every-other-slow"
cat >"${every_other_slow}" <<'EOF'
#!/usr/bin/env bash
asked=$(($(cat "${ASKED_COUNT}" 2>/dev/null || echo 0) + 1))
echo "${asked}" >"${ASKED_COUNT}"
((asked % 2 == 0)) || sleep 60
EOF
chmod +x "${every_other_slow}"
readonly every_other_slow

# The stand-in for `spindump WindowServer 5 -o <file>`: writes the file.
fake_spindump="${workdir}/fake-spindump"
cat >"${fake_spindump}" <<'EOF'
#!/usr/bin/env bash
echo "WindowServer's threads" >"$4"
EOF
chmod +x "${fake_spindump}"
readonly fake_spindump

# Asks every second, waiting a second for each answer.
readonly quick=(WINDOW_SERVER_EVERY=1 WINDOW_SERVER_DEADLINE=1
  ASKED_ONCE="${workdir}/asked-once" ASKED_COUNT="${workdir}/asked-count")

# watched runs the script on a command, asking the window server with
# <probe>.
#   watched <probe> <command> [argument...]
watched() {
  local probe="$1"
  shift
  env "${quick[@]}" WINDOW_SERVER_PROBE="${probe}" "${watch}" "$@"
}

# A command that starts a child, writing its pid to the file named, and
# waits for it. A stop ends both at once; a child that ends first, on its
# own, is named, as the command then ends with 0 as if it had finished.
starts_child="${workdir}/starts-child"
cat >"${starts_child}" <<'EOF'
#!/usr/bin/env bash
sleep 60 &
echo "$!" >"$1"
status=0
wait "$!" || status=$?
echo "the command's child ended on its own (exit ${status})"
EOF
chmod +x "${starts_child}"
readonly starts_child child="${workdir}/child.pid"

# started waits, ten seconds at most, for the script <pid> to be watching,
# its traps set, as the sleep its loop waits in shows, and for its command
# to have started its child: a loaded runner can take seconds to, and a
# stop sent before races their start, which is no test of what it ends.
#   started <pid>
started() {
  for _ in {1..50}; do
    if [[ -s "${child}" ]] && pgrep -x -P "$1" sleep >/dev/null; then
      return 0
    fi
    sleep 0.2
  done
  echo "the script didn't start watching and its command's child within ten seconds"
  return 98
}

# check_child sets `survived` when the child the command started is still
# running a couple of seconds after the script ended, and ends it.
#   check_child <what ended it>
survived=false
check_child() {
  survived=false
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    kill -0 "$(<"${child}")" 2>/dev/null || return 0
    sleep 0.2
  done
  kill "$(<"${child}")"
  echo "the command's child outlived $1"
  survived=true
}

# leaves_nothing runs the script, asking with <probe>, on a command that
# starts a child of its own, and fails when that child outlives it.
#   leaves_nothing <probe>
leaves_nothing() {
  local status=0
  rm -f "${child}"
  env "${quick[@]}" WINDOW_SERVER_PROBE="$1" "${watch}" "${starts_child}" "${child}" \
    || status=$?
  check_child "the script"
  [[ "${survived}" == false ]] || return 99
  return "${status}"
}

# processes_under prints <pid> and every process under it, as ps sees
# them: shown when a case fails, what ran as it sent its stop.
#   processes_under <pid>
processes_under() {
  local pids="$1" next="$1"
  while next="$(pgrep -d , -P "${next}")"; do
    pids+=",${next}"
  done
  ps -o pid,ppid,pgid,stat,command -p "${pids}" || true
}

# running_now says whether the process <pid> is running: one that has
# ended but isn't yet waited for, which a kill still reaches without error,
# is not.
#   running_now <pid>
running_now() {
  local state
  state="$(ps -o stat= -p "$1")" || return 1
  [[ "${state}" != Z* ]]
}

# stopped_by runs the script on a command that starts a child, sends the
# script itself a signal, and fails when the child outlives it, or when the
# script had ended before the signal was sent: a stop that reaches nothing
# tests nothing.
#   stopped_by <signal>
stopped_by() {
  local status=0 watcher
  rm -f "${child}"
  env "${quick[@]}" WINDOW_SERVER_PROBE=true "${watch}" "${starts_child}" "${child}" &
  watcher=$!
  # shellcheck disable=SC2310 # started only returns a status
  if ! started "${watcher}"; then
    kill "${watcher}"
    return 98
  fi
  processes_under "${watcher}"
  # shellcheck disable=SC2310 # running_now only returns a status
  if ! running_now "${watcher}" || ! kill "-$1" "${watcher}" 2>/dev/null; then
    wait "${watcher}" || status=$?
    echo "the script had already ended (exit ${status}) before its stop"
    return 97
  fi
  wait "${watcher}" || status=$?
  check_child "the script"
  [[ "${survived}" == false ]] || return 99
  return "${status}"
}

# Read as bash starts the script (BASH_ENV): a TERM the moment after the
# script starts its command, before its next line, as a stop can come.
# It keys on the line that starts the command: renamed, the stop never
# comes and the case fails rather than passes.
stops_at_start="${workdir}/stops-at-start"
cat >"${stops_at_start}" <<'EOF'
unset BASH_ENV
trap 'if [[ "${stop_at_start:-}" == next ]]; then
  stop_at_start=sent
  kill -TERM "$$"
elif [[ "${BASH_COMMAND}" == "in_own_group \"\$@\"" ]]; then
  stop_at_start=next
fi' DEBUG
EOF
readonly stops_at_start

# stopped_as_it_starts runs the script on a command that starts a child,
# stops it as it starts the command, and fails when the command outlives
# it. Once the script has ended, only the command names the command's
# file, before it runs the file and after, so it is found at once,
# however slow the runner is to start it.
stopped_as_it_starts() {
  local status=0 left pid
  env "${quick[@]}" WINDOW_SERVER_PROBE=true BASH_ENV="${stops_at_start}" \
    "${watch}" "${starts_child}" "${child}" || status=$?
  left="$(pgrep -f -- "${starts_child}")" || return "${status}"
  echo "the command outlived the script: ${left}"
  # Its group is its own, with its child in it.
  while read -r pid; do
    kill -KILL -- "-${pid}" 2>/dev/null || kill -KILL "${pid}" 2>/dev/null || true
  done <<<"${left}"
  return 99
}

# Read as bash starts the script (BASH_ENV): a TERM as the script sets its
# last trap, after the TERM one, so before it starts its command; and a
# note in the file COMMAND_STARTED names if it goes on to start it anyway.
# It keys on the trap's line: changed, the stop never comes, the command
# runs, and the case fails rather than passes.
stops_before_start="${workdir}/stops-before-start"
cat >"${stops_before_start}" <<'EOF'
unset BASH_ENV
before_start() {
  if [[ "${BASH_COMMAND}" == "trap 'stop 129' HUP" ]]; then
    kill -TERM "$$"
  elif [[ "${BASH_COMMAND}" == 'in_own_group "$@"' ]]; then
    echo "the script started its command after a stop" >"${COMMAND_STARTED}"
  fi
}
trap before_start DEBUG
EOF
readonly stops_before_start

# stopped_before_start runs the script, stops it once its traps are set and
# before it starts its command, and fails when it starts the command anyway.
stopped_before_start() {
  local status=0 started_file="${workdir}/command-started"
  rm -f "${started_file}"
  env "${quick[@]}" WINDOW_SERVER_PROBE=true BASH_ENV="${stops_before_start}" \
    COMMAND_STARTED="${started_file}" "${watch}" true || status=$?
  if [[ -e "${started_file}" ]]; then
    cat "${started_file}"
    return 99
  fi
  return "${status}"
}

# ctrl_c runs the script in a terminal of its own (script(1) makes one),
# presses Ctrl-C there, and fails when the command's child outlives it.
ctrl_c() {
  local terminal watchdog foreground
  rm -f "${child}"
  # Job control, so script(1) isn't started with SIGINT ignored.
  set -m
  env "${quick[@]}" WINDOW_SERVER_PROBE=true \
    script -q /dev/null "${watch}" "${starts_child}" "${child}" </dev/null >/dev/null 2>&1 &
  terminal=$!
  set +m
  # script(1) starts the script as its child.
  for _ in {1..50}; do
    watchdog="$(pgrep -P "${terminal}" | head -1)"
    [[ -z "${watchdog}" ]] || break
    sleep 0.2
  done
  # shellcheck disable=SC2310 # started only returns a status
  if ! started "${watchdog:-0}"; then
    kill "${terminal}"
    return 98
  fi
  foreground="$(ps -o tpgid= -p "${watchdog}" | tr -d ' ')"
  kill -INT -- "-${foreground}"
  wait "${terminal}" || true
  check_child "a Ctrl-C"
  [[ "${survived}" == false ]] || return 99
}

# recorded runs the script into a freeze with <spindump> standing in for
# `sudo -n spindump`, and fails when no spindump was kept.
#   recorded <spindump>
recorded() {
  local file="${workdir}/hang-samples/window-server-spindump.txt" status=0
  rm -f "${file}"
  env "${quick[@]}" WINDOW_SERVER_PROBE="sleep 60" SPINDUMP_COMMAND="$1" \
    WINDOW_SERVER_SPINDUMP="${file}" "${watch}" sleep 60 || status=$?
  [[ -s "${file}" ]] || echo "no spindump kept at ${file}"
  return "${status}"
}

expect_exit 0 "a command that ends while the window server answers" \
  watched true true
expect_exit 7 "ends as its command did" \
  watched true bash -c 'exit 7'
expect_output pass "and passes on what the command printed" "ran the tests" \
  watched true echo "ran the tests"
expect_exit 0 "a command that outlasts several questions answered" \
  watched true sleep 4
expect_exit 3 "a window server that stops answering stops the command" \
  watched "sleep 60" sleep 60
expect_output 3 "and says it froze" \
  "the window server stopped answering" watched "sleep 60" sleep 60
expect_output 3 "and that CI reruns the part when nothing else failed" \
  "CI reruns this part on a fresh runner when nothing else failed" watched "sleep 60" sleep 60
expect_exit 3 "and ends what the command started too" leaves_nothing "sleep 60"
expect_exit 5 "a command that ends as it's asked ends as it did" \
  watched "sleep 60" bash -c 'sleep 2.5; exit 5'
expect_exit 0 "one unanswered question alone isn't a freeze" \
  watched "${once_slow}" sleep 5
expect_exit 0 "two unanswered questions not in a row aren't a freeze" \
  watched "${every_other_slow}" sleep 6
expect_output 0 "a question that fails is no miss, however often it fails" \
  "couldn't ask the window server" watched false sleep 4
expect_output 3 "a freeze keeps a spindump of the window server" \
  "the window server's threads are in" recorded "${fake_spindump}"
expect_output 3 "and still stops when the spindump fails, saying so" \
  "couldn't record a spindump" recorded false
expect_exit 143 "a stop sent to the script ends the command and its child" \
  stopped_by TERM
expect_exit 143 "a stop as the script starts its command ends the command too" \
  stopped_as_it_starts
expect_exit 143 "a stop before the script starts its command never starts it" \
  stopped_before_start
expect_exit 0 "a Ctrl-C in a terminal ends the command and its child" ctrl_c
expect_output 2 "no command, which shows how to run it" "<command> [argument...]" \
  watched true
expect_output 2 "a time that is not a whole number" "is not a whole number" \
  env WINDOW_SERVER_EVERY=soon "${watch}" true
expect_output 2 "a deadline of 0, which nothing could meet" "above 0" \
  env WINDOW_SERVER_DEADLINE=0 "${watch}" true
expect_output 2 "a leading 0, which bash would read as octal" "above 0" \
  env WINDOW_SERVER_EVERY=08 "${watch}" true

finish_tests
