#!/usr/bin/env bash
#
# Run the journal's tests on the iOS 26.5 simulator, whose SwiftData shows
# macOS 27.0.x's defects that this Mac's newer macOS hides, and fail unless
# the only tests that fail are those the simulator can't pass.
#
# Usage:
#   scripts/journal-on-ios-simulator.sh
#
# Run it before pushing a journal change (`just journal-on-ios-simulator`;
# Sources/Journal/CLAUDE.md, *What macOS 27.0.x's SwiftData does*). It is
# no part of `just check` or CI: CI's unit job runs the tests on 27.0.x
# itself, and the simulator shows a defect, not that a fix holds there.
#
# It writes a package in the checkout's tmp/journal-ios-simulator whose
# targets link the checkout's JournalTests and the targets they need, as
# the package's manifest has them (`swift package dump-package`), builds
# it for the simulator, and runs the tests with the simulator's xctest on
# a device of the iOS 26.5 runtime: one already booted, else one it boots
# and shuts down after. The package sits two folders below the checkout,
# as Packages/PracticeKit does, so a test that reads a file by its path
# from its own (the data model's tests, five folders up) reads the
# checkout's.
#
# What the simulator can't do is listed in
# scripts/journal-on-ios-simulator.txt, each entry with its reason: the
# test files that don't build for iOS, left out, and the tests that fail
# there for reasons of its own. The run passes when only the listed tests
# fail, and fails naming any other failure, a listed test that passes or
# doesn't run, and a run that ended early or ran no test. Swift Testing's
# lines name a test without its suite, so the suite is read from the
# run's order, as the simulator's xctest runs one test at a time; tests
# that overlap fail the run. Its whole output is kept in
# tmp/journal-ios-simulator/run.log.
#
# Seams for the test: JOURNAL_SIMULATOR_ROOT, the checkout; SWIFT and
# XCRUN, the swift and xcrun to run.
set -euo pipefail

usage() {
  sed -n '/^# Usage:/,/^#$/{/^#$/d;s/^# \{0,1\}//;p;}' "${BASH_SOURCE[0]}" >&2
}

if (($# != 0)); then
  usage
  exit 2
fi

root="${JOURNAL_SIMULATOR_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
readonly root
readonly swift="${SWIFT:-swift}" xcrun="${XCRUN:-xcrun}"
readonly me="journal-on-ios-simulator"
readonly ios_version="26.5"
readonly list_name="scripts/journal-on-ios-simulator.txt"
readonly kit="${root}/Packages/PracticeKit"
readonly package="${root}/tmp/journal-ios-simulator"
readonly log="${package}/run.log"

# refuse says why the run can't go on, and ends it.
#   refuse <sentence>
refuse() {
  echo "${me}: $1" >&2
  exit 1
}

# kind_of prints the second field of the tab-separated lines whose first is
# the kind.
#   kind_of <kind> <lines>
kind_of() {
  awk -F'\t' -v kind="$1" '$1 == kind { print $2 }' <<<"$2"
}

# count_of prints how many lines a text holds, 0 for an empty one.
#   count_of <text>
count_of() {
  if [[ -z "$1" ]]; then
    echo 0
  else
    printf '%s\n' "$1" | wc -l | tr -d ' '
  fi
}

# list_entries prints the list's entries a line each, as
# "<keyword>\t<entry>"; a line it can't read prints "unreadable\t<line>",
# and an entry with no comment above it or above the entries it follows,
# "unexplained\t<line>".
list_entries() {
  awk '
    /^#/ { explained = 1; next }
    NF == 0 { explained = 0; next }
    ($1 != "leave-out" && $1 != "fails") || NF < 2 { print "unreadable\t" NR; next }
    !explained { print "unexplained\t" NR; next }
    { entry = $0; sub(/^[^ ]+ +/, "", entry); print $1 "\t" entry }
  ' "${root}/${list_name}"
}

# read_list sets left_out and listed, the list's files left out and tests
# that fail, a line each, and refuses a list it can't follow.
read_list() {
  local entries line file
  [[ -f "${root}/${list_name}" ]] || refuse "There's no ${list_name}, the list of what the simulator can't do."
  entries="$(list_entries)"
  line="$(kind_of unreadable "${entries}" | head -n 1)"
  [[ -z "${line}" ]] \
    || refuse "Line ${line} of ${list_name} can't be read: an entry is leave-out <file> or fails <Suite/test>."
  line="$(kind_of unexplained "${entries}" | head -n 1)"
  [[ -z "${line}" ]] \
    || refuse "Line ${line} of ${list_name} has no reason above it: say in a comment there why the simulator can't."
  left_out="$(kind_of leave-out "${entries}")"
  listed="$(kind_of fails "${entries}")"
  while IFS= read -r file; do
    [[ -z "${file}" || -e "${kit}/Tests/JournalTests/${file}" ]] \
      || refuse "${file}, left out in ${list_name}, names no file of Tests/JournalTests: take it off, or name where it went."
  done <<<"${left_out}"
}

# choose_device sets udid, state and device_name to a device of the iOS
# runtime, a booted one first, and refuses if there's no runtime or device.
choose_device() {
  local runtimes runtime devices device
  runtimes="$("${xcrun}" simctl list runtimes --json)" || refuse "xcrun couldn't list the simulator's runtimes."
  runtime="$(jq -r --arg version "${ios_version}" '[.runtimes[]
    | select(.platform == "iOS" and .isAvailable
      and (.version == $version or (.version | startswith($version + "."))))][0].identifier // empty' \
    <<<"${runtimes}")"
  [[ -n "${runtime}" ]] \
    || refuse "No iOS ${ios_version} simulator runtime is installed, and the journal's tests run on its SwiftData: add iOS ${ios_version} in Xcode's Settings, under Components."
  devices="$("${xcrun}" simctl list devices available --json)" || refuse "xcrun couldn't list the simulator's devices."
  device="$(jq -r --arg runtime "${runtime}" '(.devices[$runtime] // [])
    | (map(select(.state == "Booted")) + map(select(.state == "Shutdown")))[0] // empty
    | [.udid, .state, .name] | @tsv' <<<"${devices}")"
  [[ -n "${device}" ]] \
    || refuse "There's no device on the iOS ${ios_version} runtime to run the tests on: add one in Xcode's Devices and Simulators window."
  IFS=$'\t' read -r udid state device_name <<<"${device}"
}

# The targets JournalTests needs, itself among them, as the manifest
# declares them.
# shellcheck disable=SC2016 # jq's variables, not the shell's
readonly needed='
  def needs($targets; $names):
    ($names + [$names[] as $name | $targets[] | select(.name == $name)
      | .dependencies[] | (.byName // .target // empty)[0]] | unique) as $more
    | if ($more | length) == ($names | length) then $names else needs($targets; $more) end;
  .targets as $targets
  | needs($targets; ["JournalTests"]) as $needed
  | $targets[] | select(.name | IN($needed[]))'

# write_package writes the simulator's package: the targets JournalTests
# needs, each linked to its folder in the checkout, with what the manifest
# excludes, and the list's files left out of JournalTests.
write_package() {
  local manifest carried left_out_json targets folder modes
  mkdir -p "${package}"
  manifest="$("${swift}" package dump-package --package-path "${kit}" \
    --scratch-path "${package}/.manifest")" || refuse "swift couldn't read the manifest of Packages/PracticeKit."
  carried="$(jq -r "${needed}"' | select(any(.dependencies[]; has("product"))
    or (.resources // [] | length) > 0 or (.settings // [] | length) > 0 or .path != null) | .name' \
    <<<"${manifest}" | paste -s -d ' ' -)"
  [[ -z "${carried}" ]] \
    || refuse "${carried} takes what the simulator's package can't carry (a package's product, resources, settings or a path of its own): carry it in this script."
  left_out_json="$(jq -Rn '[inputs | select(. != "")]' <<<"${left_out}")"
  # shellcheck disable=SC2016 # jq's variables, not the shell's
  targets="$(jq -r --argjson leftOut "${left_out_json}" "${needed}"'
    | (if .type == "test" then "testTarget" else "target" end) as $kind
    | [.dependencies[] | (.byName // .target)[0]] as $dependencies
    | (.exclude + (if .name == "JournalTests" then $leftOut else [] end)) as $exclude
    | "        .\($kind)(name: \(.name | tojson), dependencies: \($dependencies | tojson), exclude: \($exclude | tojson)),"' \
    <<<"${manifest}")"
  [[ "${targets}" == *'.testTarget(name: "JournalTests"'* ]] \
    || refuse "Packages/PracticeKit's manifest has no JournalTests test target."
  modes="$(jq -r '[(.swiftLanguageVersions // [])[] | ".version(\(tojson))"] | join(", ")' <<<"${manifest}")"

  rm -rf "${package}/Sources" "${package}/Tests"
  mkdir -p "${package}/Sources" "${package}/Tests"
  while IFS= read -r folder; do
    ln -s "${kit}/${folder}" "${package}/${folder}"
  done < <(jq -r "${needed}"' | "\(if .type == "test" then "Tests" else "Sources" end)/\(.name)"' \
    <<<"${manifest}")
  {
    printf '// swift-tools-version: %s\n' "$(jq -r '.toolsVersion._version' <<<"${manifest}")"
    printf '%s\n' "// Written by scripts/journal-on-ios-simulator.sh on each run: the" \
      "// journal's tests and the targets they need, linked from the checkout." \
      "import PackageDescription" "" "let package = Package(" \
      '    name: "JournalOnIOSSimulator",' "    platforms: [.iOS(\"${ios_version}\")]," \
      "    targets: [" "${targets}" "    ]," "    swiftLanguageModes: [${modes}]" ")"
  } >"${package}/Package.swift"
}

# results reads a Swift Testing run's output and prints a line for each
# test that passed, failed or was skipped, "<result>\t<Suite/test>"; the
# count the run's summary gives, "counted\t<count>"; "overlap\t<line>" if
# a test starts while another runs; and a test still running as the output
# ends, "running\t<Suite/test>".
results() {
  awk '
    function qualified(name, path, level) {
      path = ""
      for (level = 1; level <= depth; level++) path = path suites[level] "/"
      return path name
    }
    function overlap() {
      print "overlap\t" NR
      running = ""
      exit
    }
    function ended(result, name) {
      if (name != running) overlap()
      print result "\t" qualified(name)
      running = ""
    }
    /^(✔|✘) Test run with [0-9]+ tests? / {
      count = $0
      sub(/^.* Test run with /, "", count)
      sub(/ .*$/, "", count)
      print "counted\t" count
      next
    }
    /^◇ Test run started\.$/ || /^◇ Test case passing / { next }
    /^◇ Suite .* started\.$/ {
      if (running != "") overlap()
      name = $0
      sub(/^◇ Suite /, "", name)
      sub(/ started\.$/, "", name)
      suites[++depth] = name
      next
    }
    /^(✔|✘|━) Suite .* (passed|failed) after / { if (depth > 0) depth--; next }
    /^◇ Test .* started\.$/ {
      if (running != "") overlap()
      name = $0
      sub(/^◇ Test /, "", name)
      sub(/ started\.$/, "", name)
      running = name
      next
    }
    /^(✘|━) Test .* recorded (an|a known) issue/ { next }
    /^(✔|━) Test .* passed after / {
      name = $0
      sub(/^(✔|━) Test /, "", name)
      sub(/ (with [0-9]+ test cases? )?passed after .*$/, "", name)
      ended("passed", name)
      next
    }
    /^✘ Test .* failed after / {
      name = $0
      sub(/^✘ Test /, "", name)
      sub(/ (with [0-9]+ test cases? )?failed after .*$/, "", name)
      ended("failed", name)
      next
    }
    /^➜ Test .* skipped/ {
      if (running != "") overlap()
      name = $0
      sub(/^➜ Test /, "", name)
      sub(/ skipped(: .*)?$/, "", name)
      print "skipped\t" qualified(name)
      next
    }
    END { if (running != "") print "running\t" qualified(running) }
  ' "$1"
}

# judge reads the run's results against the list: it fails on a run that
# can't be read whole, a failure not listed, and a listed test that didn't
# fail, naming each; else it says what ran.
#   judge <xctest's exit status> <seconds to build> <seconds to run>
judge() {
  local found counted line running passed failed skipped results_read name wrong=0
  found="$(results "${log}")"
  line="$(kind_of overlap "${found}")"
  [[ -z "${line}" ]] \
    || refuse "The run's tests overlapped (line ${line} of ${log}), so which suite a result is in can't be told: the simulator's xctest ran them at once."
  counted="$(kind_of counted "${found}")"
  if [[ -z "${counted}" ]]; then
    running="$(kind_of running "${found}")"
    refuse "The run ended before Swift Testing's summary, ${running:+while ${running} ran, }with xctest's status $1: it crashed or was stopped. Its output: ${log}"
  fi
  ((counted > 0)) || refuse "No test ran on the simulator, so nothing was checked: see ${log}."
  passed="$(kind_of passed "${found}")"
  failed="$(kind_of failed "${found}")"
  skipped="$(kind_of skipped "${found}")"
  results_read=$(($(count_of "${passed}") + $(count_of "${failed}") + $(count_of "${skipped}")))
  ((results_read == counted)) \
    || refuse "The run counted ${counted} tests, but read the results of ${results_read}: a line this script doesn't know holds the others, in ${log}."

  while IFS= read -r name; do
    if [[ -z "${name}" ]] || grep -qxF -- "${name}" <<<"${listed}"; then
      continue
    fi
    echo "${me}: ${name} failed, and isn't one the simulator can't pass: a defect it shows may be macOS 27.0.x's too. What it recorded is in ${log}." >&2
    wrong=1
  done <<<"${failed}"
  while IFS= read -r name; do
    if [[ -z "${name}" ]] || grep -qxF -- "${name}" <<<"${failed}"; then
      continue
    fi
    if grep -qxF -- "${name}" <<<"${passed}"; then
      echo "${me}: ${name} passed, though ${list_name} lists it as one the simulator can't pass: take it off the list." >&2
    else
      echo "${me}: ${name} didn't run, though ${list_name} lists it as failing there: give it its new name there, or take it off." >&2
    fi
    wrong=1
  done <<<"${listed}"
  ((wrong == 0)) || exit 1

  echo "${me}: Of ${counted} tests on ${device_name} (iOS ${ios_version}), $(count_of "${passed}") passed, $(count_of "${skipped}") were skipped, and $(count_of "${failed}") failed, each one listed as the simulator can't pass. Built in $2 s, ran in $3 s."
}

read_list
choose_device
write_package

sdk="$("${xcrun}" --sdk iphonesimulator --show-sdk-path)"
platform="$("${xcrun}" --sdk iphonesimulator --show-sdk-platform-path)/Developer"
build=("${swift}" build --quiet --package-path "${package}" --scratch-path "${package}/.build"
  --build-tests --triple "arm64-apple-ios${ios_version}-simulator" --sdk "${sdk}")
echo "${me}: Building the journal's tests for the iOS ${ios_version} simulator…"
started=${SECONDS}
"${build[@]}" || refuse "The journal's tests didn't build for the iOS ${ios_version} simulator: the errors are above."
built=$((SECONDS - started))
bundle="$("${build[@]}" --show-bin-path)/JournalTests.xctest"

if [[ "${state}" != Booted ]]; then
  trap '"${xcrun}" simctl shutdown "${udid}"' EXIT
  "${xcrun}" simctl bootstatus "${udid}" -b >/dev/null || refuse "The simulator couldn't start ${device_name}."
fi

echo "${me}: Running them on ${device_name} (iOS ${ios_version})…"
started=${SECONDS}
status=0
# Its status says only that some test failed; the run's output says which.
SIMCTL_CHILD_DYLD_FRAMEWORK_PATH="${platform}/Library/Frameworks:${platform}/Library/PrivateFrameworks" \
  SIMCTL_CHILD_DYLD_LIBRARY_PATH="${platform}/usr/lib" \
  "${xcrun}" simctl spawn "${udid}" "${platform}/Library/Xcode/Agents/xctest" "${bundle}" \
  >"${log}" 2>&1 </dev/null || status=$?
judge "${status}" "${built}" "$((SECONDS - started))"
