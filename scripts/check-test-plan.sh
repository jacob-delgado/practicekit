#!/usr/bin/env bash
#
# Fail unless the Unit test plan runs every test target of the packages,
# PracticeKit's and LAME's, each whole, and nothing else; and unless the
# ThreadSanitizer plan runs some of them, each whole, with the sanitizer on.
#
# Usage:
#   scripts/check-test-plan.sh
#
# TestPlans/Unit.xctestplan is the scheme's default plan: what ⌘U, the Xcode
# MCP's RunAllTests and the gate (`just test`, `just test-cover`) run. Xcode
# reads its test targets from the plan alone, so a test target added to
# Package.swift runs in `swift test` but nowhere else until the plan names it;
# one the plan names that the package no longer has fails the run; and a
# target from anywhere else, the UI tests above all, would make RunAllTests
# start the UI suite, which takes over an hour and a half and holds the
# screen. A target the plan turns off, or runs only part of (tests or tags
# skipped or selected), is refused too: unchecking a test in Xcode's plan
# editor would turn ⌘U and the gate green without it. Each package's test
# targets come from its manifest (`swift package dump-package`), not its
# folders, so a test target with a path of its own counts too. LAME's are
# there so that ⌘U and the gate check its FFTs, which AccelerateFFT computes
# in place of fft.c.
#
# TestPlans/ThreadSanitizer.xctestplan is the nightly run's (just
# test-tsan): the tests whose code crosses threads. Which those are is its
# choice; that each is still a test target, run whole, and that the
# sanitizer is on, in every configuration, is this check's, or the run
# would check nothing and stay green.
#
# Seams for the test: TEST_PLAN_ROOT, the repository root, and SWIFT, the
# swift to ask.
set -euo pipefail

usage() {
  sed -n '/^# Usage:/,/^#$/{/^#$/d;s/^# \{0,1\}//;p;}' "${BASH_SOURCE[0]}" >&2
}

if (($# != 0)); then
  usage
  exit 2
fi

readonly root="${TEST_PLAN_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
readonly swift="${SWIFT:-swift}"
readonly packages=("Packages/PracticeKit" "Packages/LAME")
readonly plan="TestPlans/Unit.xctestplan"
readonly sanitizer_plan="TestPlans/ThreadSanitizer.xctestplan"

for file in "${plan}" "${sanitizer_plan}"; do
  if [[ ! -f "${root}/${file}" ]]; then
    echo "check-test-plan: no ${file} in ${root}" >&2
    exit 1
  fi
done

# A scratch folder of its own, so a build of a package running meanwhile,
# which holds the package's own, doesn't keep the check waiting.
scratch="$(mktemp -d)"
readonly scratch
trap 'rm -rf "${scratch}"' EXIT

# One line a test target of the packages: its container and name, tab
# separated, as the plan names them.
targets=""
for package in "${packages[@]}"; do
  if ! manifest="$("${swift}" package dump-package --package-path "${root}/${package}" \
    --scratch-path "${scratch}/${package##*/}" 2>&1)"; then
    echo "check-test-plan: could not read the test targets of ${package}: ${manifest}" >&2
    exit 1
  fi
  if ! names="$(jq -r --arg container "container:${package}" \
    '.targets[] | select(.type == "test") | "\($container)\t\(.name)"' <<<"${manifest}" 2>&1)"; then
    echo "check-test-plan: could not read the test targets of ${package}: ${names}" >&2
    exit 1
  fi
  if [[ -n "${names}" ]]; then
    targets+="${names}"$'\n'
  fi
done
readonly targets
if [[ -z "${targets}" ]]; then
  echo "check-test-plan: ${packages[0]} and ${packages[1]} have no test targets, so nothing was checked" >&2
  exit 1
fi

# One line a target the plan names: its container, identifier, name and how
# much of it runs (all, off or part), tab separated. Xcode finds a target by
# its identifier, which for a package's is its name.
readonly entry_line='.testTargets[]
  | "\(.target.containerPath)\t\(.target.identifier)\t\(.target.name)\t\(
    if .enabled == false then "off"
    elif has("skippedTests") or has("selectedTests")
      or has("skippedTags") or has("selectedTags") then "part"
    else "all" end)"'

# read_plan prints a plan's entry lines, or says why it can't.
#   read_plan <plan>
read_plan() {
  local lines
  if ! lines="$(jq -r "${entry_line}" "${root}/$1" 2>&1)"; then
    echo "check-test-plan: could not read $1: ${lines}" >&2
    return 1
  fi
  printf '%s\n' "${lines}"
}

# check_entries says what is wrong with each target a plan names: one from
# elsewhere, one that is no test target of the packages, one turned off or
# run in part. It sets failed if any is.
#   check_entries <plan's name> <plan> <why it runs each whole> <<<"<entry lines>"
check_entries() {
  local label="$1" file="$2" whole="$3" container identifier name runs
  while IFS=$'\t' read -r container identifier name runs; do
    [[ -z "${container}" ]] && continue
    if ! grep -qxF -- "${container#container:}" < <(printf '%s\n' "${packages[@]}"); then
      echo "check-test-plan: the ${label} plan runs ${name} from ${container#container:}: only the unit tests of ${packages[0]} and ${packages[1]} belong in it" >&2
      failed=1
    elif ! grep -qxF -- "${container}"$'\t'"${identifier}" <<<"${targets}"; then
      echo "check-test-plan: the ${label} plan names ${identifier}, which is no test target of ${container#container:}" >&2
      failed=1
    elif [[ "${runs}" == "off" ]]; then
      echo "check-test-plan: the ${label} plan turns off ${name}: turn it back on in ${file}, ${whole}" >&2
      failed=1
    elif [[ "${runs}" != "all" ]]; then
      echo "check-test-plan: the ${label} plan runs only part of ${name}, skipping or selecting tests or tags: run all of it in ${file}, ${whole}" >&2
      failed=1
    fi
  done
}

planned="$(read_plan "${plan}")"
readonly planned
sanitized="$(read_plan "${sanitizer_plan}")"
readonly sanitized

failed=0
check_entries Unit "${plan}" "so ⌘U runs what the gate runs" <<<"${planned}"
check_entries ThreadSanitizer "${sanitizer_plan}" "so the nightly run checks all of it" \
  <<<"${sanitized}"
if [[ -z "${sanitized}" ]]; then
  echo "check-test-plan: the ThreadSanitizer plan names no test target, so the nightly run checks nothing (${sanitizer_plan})" >&2
  failed=1
fi
if ! jq -e '[.defaultOptions.threadSanitizerEnabled == true]
  + [.configurations[]?.options | select(has("threadSanitizerEnabled"))
    | .threadSanitizerEnabled == true]
  | all' "${root}/${sanitizer_plan}" >/dev/null; then
  echo "check-test-plan: the ThreadSanitizer plan runs without the Thread Sanitizer: turn it on in ${sanitizer_plan}'s Configurations, for every configuration" >&2
  failed=1
fi

count=0
while IFS=$'\t' read -r container target; do
  [[ -z "${container}" ]] && continue
  count=$((count + 1))
  if ! grep -qF -- "${container}"$'\t'"${target}"$'\t' <<<"${planned}"; then
    echo "check-test-plan: ${target} is a test target of ${container#container:} that the Unit plan leaves out (${plan})" >&2
    failed=1
  fi
done <<<"${targets}"

if ((failed == 0)); then
  echo "check-test-plan: the Unit plan runs all ${count} test targets of ${packages[0]} and ${packages[1]};" \
    "the ThreadSanitizer plan runs $(grep -c . <<<"${sanitized}") of them under the Thread Sanitizer"
fi
exit "${failed}"
