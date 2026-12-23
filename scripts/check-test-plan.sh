#!/usr/bin/env bash
#
# Fail unless the Unit test plan runs every test target of the package, each
# whole, and nothing else.
#
# Usage:
#   scripts/check-test-plan.sh
#
# TestPlans/Unit.xctestplan is the scheme's default plan: what ⌘U, the Xcode
# MCP's RunAllTests and `just test-plan` run. Xcode reads its test targets
# from the plan alone, so a test target added to Package.swift runs in
# `swift test` but not there until the plan names it; one the plan names that
# the package no longer has fails the run; and a target from anywhere else,
# the UI tests above all, would make RunAllTests start the UI suite, which
# takes over an hour and a half and holds the screen. A target the plan turns
# off, or runs only part of (tests or tags skipped or selected), is refused
# too: unchecking a test in Xcode's plan editor turns ⌘U green while the gate
# still runs it. The package's test targets come from its manifest (`swift
# package dump-package`), not its folders, so a test target with a path of its
# own counts too.
#
# Seams for the test: TEST_PLAN_ROOT, the repository root, and SWIFT, the
# swift to ask.
set -euo pipefail

usage() {
  sed -n '6,7p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
}

if (($# != 0)); then
  usage
  exit 2
fi

readonly root="${TEST_PLAN_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
readonly swift="${SWIFT:-swift}"
readonly package="Packages/PracticeKit"
readonly plan="TestPlans/Unit.xctestplan"

if [[ ! -f "${root}/${plan}" ]]; then
  echo "check-test-plan: no ${plan} in ${root}" >&2
  exit 1
fi

# A scratch folder of its own, so a build of the package running meanwhile,
# which holds the package's own, doesn't keep the check waiting.
scratch="$(mktemp -d)"
readonly scratch
trap 'rm -rf "${scratch}"' EXIT
if ! manifest="$("${swift}" package dump-package --package-path "${root}/${package}" \
  --scratch-path "${scratch}" 2>&1)"; then
  echo "check-test-plan: could not read the test targets of ${package}: ${manifest}" >&2
  exit 1
fi
if ! targets="$(jq -r '.targets[] | select(.type == "test") | .name' <<<"${manifest}" 2>&1)"; then
  echo "check-test-plan: could not read the test targets of ${package}: ${targets}" >&2
  exit 1
fi
if [[ -z "${targets}" ]]; then
  echo "check-test-plan: ${package} has no test targets, so nothing was checked" >&2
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
if ! planned="$(jq -r "${entry_line}" "${root}/${plan}" 2>&1)"; then
  echo "check-test-plan: could not read ${plan}: ${planned}" >&2
  exit 1
fi

failed=0
while IFS=$'\t' read -r container identifier name runs; do
  [[ -z "${container}" ]] && continue
  if [[ "${container}" != "container:${package}" ]]; then
    echo "check-test-plan: the Unit plan runs ${name} from ${container#container:}: only the unit tests of ${package} belong in it" >&2
    failed=1
  elif ! grep -qxF -- "${identifier}" <<<"${targets}"; then
    echo "check-test-plan: the Unit plan names ${identifier}, which is no test target of ${package}" >&2
    failed=1
  elif [[ "${runs}" == "off" ]]; then
    echo "check-test-plan: the Unit plan turns off ${name}: turn it back on in ${plan}, so ⌘U runs what the gate runs" >&2
    failed=1
  elif [[ "${runs}" != "all" ]]; then
    echo "check-test-plan: the Unit plan runs only part of ${name}, skipping or selecting tests or tags: run all of it in ${plan}, so ⌘U runs what the gate runs" >&2
    failed=1
  fi
done <<<"${planned}"

count=0
while IFS= read -r target; do
  count=$((count + 1))
  if ! grep -qF -- "container:${package}"$'\t'"${target}"$'\t' <<<"${planned}"; then
    echo "check-test-plan: ${target} is a test target of ${package} that the Unit plan leaves out (${plan})" >&2
    failed=1
  fi
done <<<"${targets}"

if ((failed == 0)); then
  echo "check-test-plan: the Unit plan runs all ${count} test targets of ${package}"
fi
exit "${failed}"
