#!/usr/bin/env bash
#
# Tests for run-with-deadline.sh, with a stand-in for `sample` and short
# commands: ended in time, run past the deadline, and one that starts a
# child of its own.
#
# Usage:
#   scripts/run-with-deadline_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly run="${here}/run-with-deadline.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

# The stand-in for `sample <pid> 3 -file <path>`: writes the file.
fake_sample="${workdir}/fake-sample"
cat >"${fake_sample}" <<'EOF'
#!/usr/bin/env bash
echo "the threads of $1" >"$4"
EOF
chmod +x "${fake_sample}"
readonly fake_sample

# A command that starts a child, writing its pid to the file named, and
# waits for it.
starts_child="${workdir}/starts-child"
cat >"${starts_child}" <<'EOF'
#!/usr/bin/env bash
sleep 60 &
echo "$!" >"$1"
wait "$!"
EOF
chmod +x "${starts_child}"
readonly starts_child child="${workdir}/child.pid"

# The script with the stand-in sampler. DEADLINE_SAMPLED, set before it,
# names the processes it samples beside the command.
readonly deadline=(env SAMPLE_COMMAND="${fake_sample}" "${run}")

# kept_nothing runs a command that ends in time, and fails when the script
# kept anything for it.
#   kept_nothing <command> [argument...]
kept_nothing() {
  local folder="${workdir}/in-time" status=0
  rm -rf "${folder}"
  DEADLINE_SAMPLED="sleep" "${deadline[@]}" 30 "${folder}" "$@" || status=$?
  if [[ -e "${folder}" ]]; then
    echo "kept for a command that ended in time: $(ls "${folder}")"
    return 99
  fi
  return "${status}"
}

expect_exit pass "a command that ends in time ends as it does" kept_nothing true
expect_exit 7 "a command that fails in time fails as it does" kept_nothing bash -c 'exit 7'

# past_deadline runs `sleep 30` with a one-second deadline, and fails
# unless the processes and the command's sample were kept.
past_deadline() {
  local folder="${workdir}/past" status=0
  rm -rf "${folder}"
  DEADLINE_SAMPLED="" "${deadline[@]}" 1 "${folder}" sleep 30 || status=$?
  if ! grep -q "sleep 30" "${folder}/processes.txt"; then
    echo "the processes weren't kept"
    return 99
  fi
  if ! compgen -G "${folder}/sleep-*.txt" >/dev/null; then
    echo "the command wasn't sampled: $(ls "${folder}")"
    return 98
  fi
  return "${status}"
}
expect_output 124 "a command past its deadline is stopped, its processes kept" \
  "ran past its 1s deadline" past_deadline

# names_sampled runs a command with a one-second deadline, sampling every
# process named sleep, and fails unless a sleep beside it was sampled too.
names_sampled() {
  local folder="${workdir}/named" status=0 beside
  rm -rf "${folder}"
  sleep 30 &
  beside=$!
  DEADLINE_SAMPLED="sleep" "${deadline[@]}" 1 "${folder}" sleep 30 || status=$?
  kill "${beside}" 2>/dev/null || true
  if [[ ! -s "${folder}/sleep-${beside}.txt" ]]; then
    echo "the sleep beside it wasn't sampled: $(ls "${folder}")"
    return 99
  fi
  return "${status}"
}
expect_exit 124 "every process of a name it watches is sampled" names_sampled

# child_ended runs a command that starts a child with a one-second
# deadline, and fails when the child outlives the stop.
child_ended() {
  local status=0
  rm -f "${child}"
  DEADLINE_SAMPLED="" "${deadline[@]}" 1 "${workdir}/child" "${starts_child}" "${child}" \
    || status=$?
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    kill -0 "$(<"${child}")" 2>/dev/null || return "${status}"
    sleep 0.2
  done
  kill "$(<"${child}")"
  echo "the command's child outlived the stop"
  return 99
}
expect_exit 124 "a stop ends what the command started too" child_ended

# A command that ignores an interrupt, as its children do, then runs
# starts-child.
ignores="${workdir}/ignores-interrupt"
cat >"${ignores}" <<EOF
#!/usr/bin/env bash
trap "" INT
exec "${starts_child}" "\$1"
EOF
chmod +x "${ignores}"
readonly ignores

# ignores_interrupt runs that command with a one-second deadline and
# grace, and fails when what it started outlives the stop.
ignores_interrupt() {
  local status=0
  rm -f "${child}"
  DEADLINE_SAMPLED="" DEADLINE_GRACE=1 "${deadline[@]}" 1 "${workdir}/deaf" "${ignores}" "${child}" \
    || status=$?
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    kill -0 "$(<"${child}")" 2>/dev/null || return "${status}"
    sleep 0.2
  done
  kill "$(<"${child}")"
  echo "a command that ignored the interrupt outlived the stop"
  return 99
}
expect_exit 124 "a command that ignores the interrupt is ended" ignores_interrupt

expect_output 2 "a grace that isn't a number is refused" "not a whole number" \
  env DEADLINE_GRACE=soon "${run}" 5 "${workdir}/never" true
expect_output 2 "a deadline of no seconds is refused" "not a whole number" \
  "${run}" 0 "${workdir}/never" true
expect_output 2 "a deadline that isn't a number is refused" "not a whole number" \
  "${run}" soon "${workdir}/never" true
expect_output 2 "no command is refused" "Usage:" "${run}" 5 "${workdir}/never"

finish_tests
