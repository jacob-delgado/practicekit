#!/usr/bin/env bash
#
# Tests for journal-on-ios-simulator.sh, with a stand-in swift that prints a
# manifest and builds nothing, and a stand-in xcrun whose simulator has the
# runtimes and devices a case gives it and prints the run a case gives it.
#
# Usage:
#   scripts/journal-on-ios-simulator_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly script="${here}/journal-on-ios-simulator.sh"
readonly committed_list="${here}/journal-on-ios-simulator.txt"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

readonly runtime="com.apple.CoreSimulator.SimRuntime.iOS-26-5"
readonly shut_udid="11111111-0000-0000-0000-000000000001"
readonly booted_udid="22222222-0000-0000-0000-000000000002"

# The stand-ins log each call, a line each, in the file FAKE_CALLS names.
cat >"${workdir}/swift" <<'STAND_IN'
#!/usr/bin/env bash
printf 'swift %s\n' "$*" >>"${FAKE_CALLS}"
case "$1 $2" in
  "package dump-package") cat "${FAKE_MANIFEST}" ;;
  *)
    if [[ " $* " == *" --show-bin-path "* ]]; then
      printf '%s\n' "${FAKE_BIN}"
      exit 0
    fi
    exit "${FAKE_BUILD_STATUS:-0}"
    ;;
esac
STAND_IN
cat >"${workdir}/xcrun" <<'STAND_IN'
#!/usr/bin/env bash
printf 'xcrun %s\n' "$*" >>"${FAKE_CALLS}"
case "$*" in
  "--sdk iphonesimulator --show-sdk-path") echo /sdk ;;
  "--sdk iphonesimulator --show-sdk-platform-path") echo /platform ;;
  "simctl list runtimes --json") cat "${FAKE_RUNTIMES}" ;;
  "simctl list devices available --json") cat "${FAKE_DEVICES}" ;;
  "simctl bootstatus "* | "simctl shutdown "*) ;;
  "simctl spawn "*)
    printf 'child %s %s\n' "${SIMCTL_CHILD_DYLD_FRAMEWORK_PATH:-}" \
      "${SIMCTL_CHILD_DYLD_LIBRARY_PATH:-}" >>"${FAKE_CALLS}"
    cat "${FAKE_RUN}"
    exit 1
    ;;
  *)
    echo "stand-in xcrun: unexpected $*" >&2
    exit 64
    ;;
esac
STAND_IN
chmod +x "${workdir}/swift" "${workdir}/xcrun"

# The package's manifest as `swift package dump-package` prints it: the
# journal's tests, the targets they need, and three they don't, one of which
# takes a package's product.
readonly manifest="${workdir}/manifest.json"
cat >"${manifest}" <<'JSON'
{
  "swiftLanguageVersions": ["6"],
  "toolsVersion": {"_version": "6.2.0"},
  "targets": [
    {"name": "Audio", "type": "regular", "dependencies": [],
     "exclude": [], "resources": [], "settings": []},
    {"name": "Library", "type": "regular", "dependencies": [{"byName": ["Audio", null]}],
     "exclude": [], "resources": [], "settings": []},
    {"name": "Updates", "type": "regular",
     "dependencies": [{"product": ["Sparkle", "Sparkle", null, null]}],
     "exclude": [], "resources": [], "settings": []},
    {"name": "Theory", "type": "regular", "dependencies": [],
     "exclude": [], "resources": [], "settings": []},
    {"name": "PracticeVocabulary", "type": "regular",
     "dependencies": [{"byName": ["Theory", null]}],
     "exclude": ["CLAUDE.md"], "resources": [], "settings": []},
    {"name": "Practice", "type": "regular",
     "dependencies": [{"byName": ["PracticeVocabulary", null]}, {"byName": ["Theory", null]}],
     "exclude": ["CLAUDE.md"], "resources": [], "settings": []},
    {"name": "Quiz", "type": "regular",
     "dependencies": [{"byName": ["Practice", null]}, {"byName": ["Theory", null]}],
     "exclude": [], "resources": [], "settings": []},
    {"name": "Journal", "type": "regular",
     "dependencies": [{"byName": ["PracticeVocabulary", null]}, {"target": ["Theory", null]}],
     "exclude": ["CLAUDE.md"], "resources": [], "settings": []},
    {"name": "JournalTests", "type": "test",
     "dependencies": [{"byName": ["Journal", null]}, {"byName": ["Quiz", null]}],
     "exclude": ["Shape/journal.shape.txt"], "resources": [], "settings": []}
  ]
}
JSON
readonly with_product="${workdir}/with-product.json"
jq '(.targets[] | select(.name == "Quiz") | .dependencies)
  += [{"product": ["Sparkle", "Sparkle", null, null]}]' "${manifest}" >"${with_product}"

readonly runtimes="${workdir}/runtimes.json"
printf '{"runtimes": [{"identifier": "%s", "version": "26.5", "platform": "iOS", "isAvailable": true, "name": "iOS 26.5"}]}\n' \
  "${runtime}" >"${runtimes}"
readonly older_runtime="${workdir}/older-runtime.json"
printf '{"runtimes": [{"identifier": "%s", "version": "26.4", "platform": "iOS", "isAvailable": true, "name": "iOS 26.4"}]}\n' \
  "${runtime%-5}-4" >"${older_runtime}"

# devices writes the simulator's devices on the iOS 26.5 runtime, each given
# as udid:state:name, and prints the file.
#   devices <name> [udid:state:name...]
devices() {
  local file="${workdir}/$1-devices.json" device state
  shift
  for device in "$@"; do
    state="${device#*:}"
    printf '{"udid": "%s", "state": "%s", "name": "%s", "isAvailable": true}\n' \
      "${device%%:*}" "${state%%:*}" "${device##*:}"
  done | jq -s --arg runtime "${runtime}" '{devices: {($runtime): .}}' >"${file}"
  printf '%s\n' "${file}"
}

shut_down="$(devices shut-down "${shut_udid}:Shutdown:iPhone 17")"
readonly shut_down
one_booted="$(devices one-booted "${shut_udid}:Shutdown:iPhone 17" "${booted_udid}:Booted:iPad Air")"
readonly one_booted
no_device="$(devices none)"
readonly no_device

# run_of prints a Swift Testing run, as the simulator's xctest prints it, of
# the tests given in order, each as <result>:<suite>/<test>. A result is
# pass, fail, skip, cases (a test of arguments that passed) or known (one
# that passed with a known issue).
#   run_of [result:suite/test...]
run_of() {
  local entry result suite name previous="" count=0 suites=0
  printf "Test Suite 'All tests' started at 2026-12-29 10:00:00.000.\n"
  printf "Test Suite 'All tests' passed at 2026-12-29 10:00:00.001.\n"
  printf '\t Executed 0 tests, with 0 failures (0 unexpected) in 0.000 (0.001) seconds\n'
  printf '◇ Test run started.\n↳ Testing Library Version: 2503\n'
  for entry in "$@"; do
    result="${entry%%:*}"
    suite="${entry#*:}"
    suite="${suite%/*}"
    name="${entry##*/}"
    if [[ "${suite}" != "${previous}" ]]; then
      [[ -n "${previous}" ]] && printf '✔ Suite %s passed after 0.010 seconds.\n' "${previous}"
      printf '◇ Suite %s started.\n' "${suite}"
      previous="${suite}"
      suites=$((suites + 1))
    fi
    count=$((count + 1))
    case "${result}" in
      pass) printf '◇ Test %s started.\n✔ Test %s passed after 0.001 seconds.\n' "${name}" "${name}" ;;
      fail)
        printf '◇ Test %s started.\n' "${name}"
        printf '✘ Test %s recorded an issue at %s.swift:9:9: Expectation failed: a failed after b\n' \
          "${name}" "${suite}"
        printf '↳ a → false\n✘ Test %s failed after 0.001 seconds with 1 issue.\n' "${name}"
        ;;
      skip) printf '➜ Test %s skipped: "not here"\n' "${name}" ;;
      cases)
        printf '◇ Test %s started.\n◇ Test case passing 1 argument x → 1 to %s started.\n' \
          "${name}" "${name}"
        printf '✔ Test %s with 2 test cases passed after 0.001 seconds.\n' "${name}"
        ;;
      known)
        printf '◇ Test %s started.\n━ Test %s recorded a known issue at %s.swift:9:9: x\n' \
          "${name}" "${name}" "${suite}"
        printf '━ Test %s passed after 0.001 seconds with 1 known issue.\n' "${name}"
        ;;
      *) return 2 ;;
    esac
  done
  [[ -n "${previous}" ]] && printf '✔ Suite %s passed after 0.010 seconds.\n' "${previous}"
  printf '✘ Test run with %d tests in %d suites failed after 1.000 seconds with 1 issue.\n' \
    "${count}" "${suites}"
}

# run_file writes a run of the given tests (as run_of takes them) and prints
# the file.
#   run_file <name> [result:suite/test...]
run_file() {
  local file="${workdir}/$1.run"
  shift
  run_of "$@" >"${file}"
  printf '%s\n' "${file}"
}

readonly listed="SaveTests/aChangeIsUndone()"
default_list="$(printf '%s\n' "# The simulator's rollback keeps a changed value." "fails ${listed}" "" \
  "# Makes a disk image with Process." "leave-out Saving/FullDiskTests.swift")"
readonly default_list
as_listed="$(run_file as-listed pass:AddTests/aSongIsAdded\(\) \
  cases:AddTests/eachSongIsAdded\(_:\) known:AddTests/aKnownSlip\(\) \
  skip:AddTests/notHere\(\) 'pass:AddTests/"Songs are added"' "fail:${listed}")"
readonly as_listed

# checkout writes a checkout with the journal's sources and tests, the data
# model, and a list of what the simulator can't do, and prints its root. The
# list is the given text, else one listed failure and one file left out.
#   checkout <name> [list]
checkout() {
  local root="${workdir}/$1" list="${2-${default_list}}" target
  for target in Theory PracticeVocabulary Practice Quiz Journal; do
    mkdir -p "${root}/Packages/PracticeKit/Sources/${target}"
  done
  mkdir -p "${root}/Packages/PracticeKit/Tests/JournalTests/Shape" \
    "${root}/Packages/PracticeKit/Tests/JournalTests/Saving" "${root}/docs" "${root}/scripts"
  touch "${root}/Packages/PracticeKit/Tests/JournalTests/Saving/FullDiskTests.swift" \
    "${root}/docs/data-model.md"
  printf '%s\n' "${list}" >"${root}/scripts/journal-on-ios-simulator.txt"
  printf '%s\n' "${root}"
}

# simulate runs the script on a checkout with the stand-ins: by default a
# shut-down device on the runtime, and a run that fails only the listed
# test. A VARIABLE=value given sets the stand-ins' state instead.
#   simulate <checkout> [VARIABLE=value...]
simulate() {
  local root="$1"
  shift
  env SWIFT="${workdir}/swift" XCRUN="${workdir}/xcrun" JOURNAL_SIMULATOR_ROOT="${root}" \
    FAKE_CALLS="${root}.calls" FAKE_MANIFEST="${manifest}" FAKE_RUNTIMES="${runtimes}" \
    FAKE_DEVICES="${shut_down}" FAKE_BIN="${workdir}/bin" FAKE_RUN="${as_listed}" \
    "$@" "${script}"
}

# ran runs the script on a new checkout with a run of the given tests.
#   ran <name> [result:suite/test...]
ran() {
  local name="$1" run
  shift
  run="$(run_file "${name}" "$@")"
  simulate "$(checkout "${name}")" FAKE_RUN="${run}"
}

# called wants each call, a line the stand-ins logged for a checkout, and
# prints what they logged if one is missing.
#   called <checkout> <call>...
called() {
  local root="$1" call
  shift
  for call in "$@"; do
    if ! grep -qxF -- "${call}" "${root}.calls"; then
      echo "not called: ${call}" >&2
      cat "${root}.calls" >&2
      return 1
    fi
  done
}

# The run's call, on a device.
#   spawned <udid>
spawned() {
  printf 'xcrun simctl spawn %s /platform/Developer/Library/Xcode/Agents/xctest %s\n' \
    "$1" "${workdir}/bin/JournalTests.xctest"
}

# boots_and_shuts_down wants a shut-down device booted for the run, its
# tests run on it with the simulator's frameworks, and the device shut down
# after.
boots_and_shuts_down() {
  local root
  root="$(checkout boots)"
  # shellcheck disable=SC2310 # the script's status is the case's
  simulate "${root}" || return
  called "${root}" "xcrun simctl bootstatus ${shut_udid} -b" "$(spawned "${shut_udid}")" \
    "child /platform/Developer/Library/Frameworks:/platform/Developer/Library/PrivateFrameworks /platform/Developer/usr/lib" \
    "xcrun simctl shutdown ${shut_udid}"
}

# uses_the_booted_device wants the tests run on a device already booted, and
# it left running.
uses_the_booted_device() {
  local root
  root="$(checkout booted)"
  # shellcheck disable=SC2310 # the script's status is the case's
  simulate "${root}" FAKE_DEVICES="${one_booted}" || return
  # shellcheck disable=SC2310 # called only returns a status
  called "${root}" "$(spawned "${booted_udid}")" || return
  if grep -qE 'simctl (bootstatus|shutdown)' "${root}.calls"; then
    echo "booted or shut down a device:" >&2
    cat "${root}.calls" >&2
    return 1
  fi
}

# builds_the_journals_targets wants the package written for the simulator to
# hold the journal's tests and the targets they need, as the manifest has
# them, with the files the list leaves out, and none other; and it built
# for the iOS 26.5 simulator.
builds_the_journals_targets() {
  local root package
  root="$(checkout package)"
  package="${root}/tmp/journal-ios-simulator/Package.swift"
  # shellcheck disable=SC2310 # the script's status is the case's
  simulate "${root}" || return
  local line
  for line in \
    '// swift-tools-version: 6.2.0' \
    '    platforms: [.iOS("26.5")],' \
    '        .target(name: "Theory", dependencies: [], exclude: []),' \
    '        .target(name: "PracticeVocabulary", dependencies: ["Theory"], exclude: ["CLAUDE.md"]),' \
    '        .target(name: "Practice", dependencies: ["PracticeVocabulary","Theory"], exclude: ["CLAUDE.md"]),' \
    '        .target(name: "Quiz", dependencies: ["Practice","Theory"], exclude: []),' \
    '        .target(name: "Journal", dependencies: ["PracticeVocabulary","Theory"], exclude: ["CLAUDE.md"]),' \
    '        .testTarget(name: "JournalTests", dependencies: ["Journal","Quiz"], exclude: ["Shape/journal.shape.txt","Saving/FullDiskTests.swift"]),' \
    '    swiftLanguageModes: [.version("6")]'; do
    if ! grep -qxF -- "${line}" "${package}"; then
      echo "Package.swift lacks: ${line}" >&2
      cat "${package}" >&2
      return 1
    fi
  done
  if grep -qE '"(Audio|Library|Updates)"' "${package}"; then
    echo "Package.swift holds a target the tests don't need:" >&2
    cat "${package}" >&2
    return 1
  fi
  called "${root}" \
    "swift build --quiet --package-path ${root}/tmp/journal-ios-simulator --scratch-path ${root}/tmp/journal-ios-simulator/.build --build-tests --triple arm64-apple-ios26.5-simulator --sdk /sdk"
}

# links_the_checkout wants the package's targets linked to the checkout's
# sources and tests, at the checkout's depth, so a test that finds a file
# five folders up from its own, as the data model's do, finds the
# checkout's.
links_the_checkout() {
  local root package up
  root="$(checkout links)"
  package="${root}/tmp/journal-ios-simulator"
  # shellcheck disable=SC2310 # the script's status is the case's
  simulate "${root}" || return
  [[ "$(cd "${package}/Sources/Quiz" && pwd -P)" == "$(cd "${root}/Packages/PracticeKit/Sources/Quiz" && pwd -P)" ]] \
    || {
      echo "Sources/Quiz isn't the checkout's" >&2
      return 1
    }
  up="$(cd "${package}/Tests/JournalTests/Shape/../../../../.." && pwd)"
  if [[ "${up}" != "${root}" || ! -f "${up}/docs/data-model.md" ]]; then
    echo "five folders up from Tests/JournalTests/Shape is ${up}, not ${root}" >&2
    return 1
  fi
}

# passes_with_the_committed_list wants a run that fails just what the
# committed list says the simulator fails to pass with it.
passes_with_the_committed_list() {
  local root tests=() keyword entry
  root="$(checkout committed "$(cat "${committed_list}")")"
  while read -r keyword entry; do
    case "${keyword}" in
      fails) tests+=("fail:${entry}") ;;
      leave-out)
        mkdir -p "$(dirname "${root}/Packages/PracticeKit/Tests/JournalTests/${entry}")"
        touch "${root}/Packages/PracticeKit/Tests/JournalTests/${entry}"
        ;;
      *) ;;
    esac
  done <"${committed_list}"
  simulate "${root}" FAKE_RUN="$(run_file committed pass:OtherTests/aPass\(\) \
    ${tests[@]+"${tests[@]}"})"
}

# What the run did.
expect_output pass "only the listed tests fail" "Of 6 tests on iPhone 17 (iOS 26.5)" \
  simulate "$(checkout as-listed)"
expect_output fail "a failure not on the list" "OtherTests/aSlip() failed" \
  ran unlisted "fail:${listed}" pass:OtherTests/aPass\(\) fail:OtherTests/aSlip\(\)
expect_output fail "a listed test that passes" "${listed} passed" \
  ran listed-passes "pass:${listed}" pass:OtherTests/aPass\(\)
expect_output fail "a listed test that doesn't run" "${listed} didn't run" \
  ran listed-missing pass:OtherTests/aPass\(\)
expect_output fail "a listed test skipped" "${listed} didn't run" \
  ran listed-skipped "skip:${listed}" pass:OtherTests/aPass\(\)
expect_output pass "a test of the listed name in another suite" "Of 3 tests" \
  ran same-name-passes pass:OtherTests/aChangeIsUndone\(\) "fail:${listed}" pass:OtherTests/aPass\(\)
expect_output fail "a failure of the listed name in another suite" \
  "OtherTests/aChangeIsUndone() failed" \
  ran same-name-fails fail:OtherTests/aChangeIsUndone\(\) "fail:${listed}"
expect_output fail "no test ran" "No test ran" ran nothing

stopped="${workdir}/stopped.run"
run_of "fail:${listed}" pass:OtherTests/aPass\(\) | sed '$d' | sed '$d' >"${stopped}"
printf '◇ Test aCrash() started.\n' >>"${stopped}"
expect_output fail "a run that stopped before its summary" "OtherTests/aCrash()" \
  simulate "$(checkout stopped)" FAKE_RUN="${stopped}"

unread="${workdir}/unread.run"
run_of pass:OtherTests/aPass\(\) "fail:${listed}" | sed 's/^✘ Test run with 2 tests/✘ Test run with 3 tests/' >"${unread}"
expect_output fail "a result the script can't read" "3 tests, but read the results of 2" \
  simulate "$(checkout unread)" FAKE_RUN="${unread}"

overlap="${workdir}/overlap.run"
run_of "fail:${listed}" | awk '/^◇ Test aChangeIsUndone\(\) started/ { print "◇ Test aPass() started." } { print }' >"${overlap}"
expect_output fail "tests that overlap" "overlapped" \
  simulate "$(checkout overlap)" FAKE_RUN="${overlap}"

nested="${workdir}/nested.run"
cat >"${nested}" <<'RUN'
◇ Test run started.
◇ Suite Outer started.
◇ Suite Inner started.
◇ Test aSlip() started.
✘ Test aSlip() failed after 0.001 seconds with 1 issue.
✔ Suite Inner passed after 0.002 seconds.
◇ Test aPass() started.
✔ Test aPass() passed after 0.001 seconds.
✔ Suite Outer passed after 0.003 seconds.
✘ Test run with 2 tests in 2 suites failed after 0.004 seconds with 1 issue.
RUN
expect_output pass "a listed test in a nested suite" "Of 2 tests" \
  simulate "$(checkout nested "$(printf '# Why.\nfails Outer/Inner/aSlip()')")" FAKE_RUN="${nested}"

# The simulator.
expect_output fail "no iOS 26.5 runtime" "No iOS 26.5 simulator runtime is installed" \
  simulate "$(checkout no-runtime)" FAKE_RUNTIMES="${older_runtime}"
expect_output fail "no device on the runtime" "no device on the iOS 26.5 runtime" \
  simulate "$(checkout no-device)" FAKE_DEVICES="${no_device}"
expect_exit pass "a shut-down device is booted for the run and shut down after it" \
  boots_and_shuts_down
expect_exit pass "a booted device is used as it is" uses_the_booted_device

# The package.
expect_exit pass "the package holds the journal's tests and the targets they need" \
  builds_the_journals_targets
expect_exit pass "the package links the checkout at its depth" links_the_checkout
expect_output fail "a target the tests need takes a package's product" \
  "Quiz takes what the simulator's package can't carry" \
  simulate "$(checkout product)" FAKE_MANIFEST="${with_product}"
expect_output fail "a build that fails" "didn't build" \
  simulate "$(checkout unbuilt)" FAKE_BUILD_STATUS=1

# The list.
expect_exit pass "the committed list" passes_with_the_committed_list
expect_output fail "an entry with no reason above it" "Line 1 of scripts/journal-on-ios-simulator.txt has no reason" \
  simulate "$(checkout no-reason "fails ${listed}")"
expect_output fail "a line that can't be read" "Line 2 of scripts/journal-on-ios-simulator.txt can't be read" \
  simulate "$(checkout unreadable "$(printf '# Why.\nflaky %s' "${listed}")")"
expect_output fail "a file left out that isn't there" "Saving/Gone.swift, left out in scripts/journal-on-ios-simulator.txt, names no file" \
  simulate "$(checkout gone "$(printf '# Why.\nleave-out Saving/Gone.swift')")"

expect_output 2 "an argument" "journal-on-ios-simulator.sh" "${script}" --now

finish_tests
