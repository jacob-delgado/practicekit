#!/usr/bin/env bash
#
# Prints the seconds each UI test class took in the result bundles given, one
# "<seconds> <class>" line each, sorted by class: what CI's UI test parts
# measure, kept in scripts/ui-test-seconds.txt, by which ui-test-shard.sh
# deals the classes out. A class in more than one bundle takes the last.
#
# Usage:
#   scripts/ui-test-seconds.sh <result bundle>...
#
# XCRESULTTOOL is a seam for the test harness: the command that reads a
# bundle (default: xcrun xcresulttool).
set -euo pipefail

usage() {
  sed -n '8,9p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
}

if (($# == 0)); then
  usage
  exit 2
fi
read -r -a tool <<<"${XCRESULTTOOL:-xcrun xcresulttool}"
readonly tool

trees=""
for bundle in "$@"; do
  if ! tree="$("${tool[@]}" get test-results tests --path "${bundle}" --compact)"; then
    echo "ui-test-seconds: couldn't read the result bundle ${bundle}" >&2
    exit 1
  fi
  trees+="${tree}"$'\n'
done

seconds="$(
  jq -rs '
    [.[] | .. | objects | select(.nodeType == "Test Suite")
      | {name, seconds: ([.children[]? | select(.nodeType == "Test Case")
          | .durationInSeconds // 0] | add // 0)}]
    | reduce .[] as $suite ({}; .[$suite.name] = $suite.seconds)
    | to_entries | sort_by(.key) | .[] | "\(.value | round) \(.key)"
  ' <<<"${trees}"
)"
if [[ -z "${seconds}" ]]; then
  echo "ui-test-seconds: measured no UI test classes in $*" >&2
  exit 1
fi
printf '%s\n' "${seconds}"
