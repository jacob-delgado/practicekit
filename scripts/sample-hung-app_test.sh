#!/usr/bin/env bash
#
# Tests for sample-hung-app.sh, against stand-in apps started here and
# stand-ins for `sample`, which records what it was asked, and for
# `screencapture`.
#
# Usage:
#   scripts/sample-hung-app_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly watch="${here}/sample-hung-app.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

readonly app="${workdir}/Build/PracticeKit.app/Contents/MacOS/PracticeKit"
readonly copy="${workdir}/Elsewhere/PracticeKit.app/Contents/MacOS/PracticeKit"
readonly folder="${workdir}/samples"
readonly asked="${workdir}/asked.log"

# The stand-in for `sample`: notes the pid asked for, and writes the file.
fake_sample="${workdir}/fake-sample"
cat >"${fake_sample}" <<'EOF'
#!/usr/bin/env bash
echo "$1" >>"${ASKED_LOG}"
echo "Call graph of $1" >"$4"
EOF
chmod +x "${fake_sample}"
readonly fake_sample

# The stand-in for `screencapture -x <file>`: writes the file.
fake_capture="${workdir}/fake-screencapture"
cat >"${fake_capture}" <<'EOF'
#!/usr/bin/env bash
echo "The screen" >"$2"
EOF
chmod +x "${fake_capture}"
readonly fake_capture

# start runs a process under the executable's path, as the system shows an
# app it launched, and prints its pid.
#   start <path>
start() {
  bash -c 'exec -a "$1" sleep 60' _ "$1" >/dev/null 2>&1 &
  printf '%s\n' "$!"
}

mkdir -p "$(dirname "${app}")"
hung="$(start "${app}")"
other="$(start "${copy}")"
trap 'kill "${hung}" "${other}" 2>/dev/null || true; rm -rf "${workdir}"' EXIT
# Old enough for an after of 1 second.
sleep 2

# watch_once looks <rounds> times, a second apart, for the app run over
# <after> seconds.
#   watch_once <after> <rounds>
watch_once() {
  CI="" ASKED_LOG="${asked}" SAMPLE_COMMAND="${fake_sample}" \
    SCREENCAPTURE_COMMAND="${fake_capture}" SAMPLE_ROUNDS="$2" \
    "${watch}" "${app}" "${folder}" "$1" 1
}

# ended succeeds when <pid> has quit: gone, or a zombie not yet reaped
# (the stand-in starts in a command substitution, so launchd adopts it).
#   ended <pid>
ended() {
  local state
  state="$(ps -o stat= -p "$1" 2>/dev/null || true)"
  [[ -z "${state}" || "${state}" == Z* ]]
}

# times_asked succeeds when `sample` was asked exactly <count> times.
#   times_asked <count>
times_asked() {
  [[ "$(wc -l <"${asked}" | tr -d ' ')" == "$1" ]]
}

expect_output 2 "says how to use it" "Usage:" "${watch}"
expect_output 2 "refuses an after that isn't a number" "'soon' is not a whole number" \
  "${watch}" "${app}" "${folder}" soon

expect_output pass "a young app is left alone" "" watch_once 3600 1
expect_exit fail "  and isn't sampled" test -e "${asked}"

expect_output pass "an app run past the time is sampled" "(pid ${hung}) has run" watch_once 1 3
expect_output pass "  into a file named for it" "Call graph of ${hung}" \
  cat "${folder}/PracticeKit-${hung}.txt"
expect_exit pass "  once, however many times it looks" times_asked 1
expect_exit pass "  then ended, so its test fails and its retry, or the next test, runs" ended "${hung}"
expect_exit fail "  and, off CI, the screen isn't pictured" \
  test -e "${folder}/PracticeKit-${hung}.png"
expect_exit fail "  and another copy of the app is left alone" \
  /usr/bin/grep -qx "${other}" "${asked}"
expect_exit fail "  and keeps running" ended "${other}"

# A hung app again, as the one before was ended.
hung="$(start "${app}")"
sleep 2

# watch_from_build looks once from the build folder, naming the app by its
# path from there.
watch_from_build() {
  cd "${workdir}/Build"
  CI="" ASKED_LOG="${asked}" SAMPLE_COMMAND="${fake_sample}" SAMPLE_ROUNDS=1 \
    "${watch}" "PracticeKit.app/Contents/MacOS/PracticeKit" "${folder}" 1 1
}

expect_output pass "a path from here names the same app" "(pid ${hung}) has run" \
  watch_from_build

# A hung app on CI, where the screen is pictured as it hung: a hung test's
# tearDown finds no window to picture, and the screen there is a runner's
# alone, where a person's Mac shows whatever else is open.
hung="$(start "${app}")"
sleep 2

# watch_on_ci looks once, as on CI.
watch_on_ci() {
  CI=true ASKED_LOG="${asked}" SAMPLE_COMMAND="${fake_sample}" \
    SCREENCAPTURE_COMMAND="${fake_capture}" SAMPLE_ROUNDS=1 \
    "${watch}" "${app}" "${folder}" 1 1
}

expect_output pass "on CI, an app run past the time is sampled" "(pid ${hung}) has run" \
  watch_on_ci
expect_output pass "  and the screen pictured, into a file named for it" "The screen" \
  cat "${folder}/PracticeKit-${hung}.png"
expect_exit pass "  then ended" ended "${hung}"

finish_tests
