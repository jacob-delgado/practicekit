#!/usr/bin/env bash
#
# Prints the UI test classes one of several CI runners runs, one per line, so
# the suite runs in parallel. The suite takes some two hours on one runner,
# almost all of it testing, not building. Classes are dealt longest first,
# each to the shard with the least time so far: a class takes the seconds CI
# measured for it (scripts/ui-test-seconds.txt), or one not measured yet, its
# tests at the measured classes' seconds a test, so a new class joins a shard
# by itself. Test counts alone left one part half again as long as another: a
# test takes from 5 seconds to over a minute.
#
# Usage:
#   scripts/ui-test-shard.sh <shard> <shards>
#     shard   which part, from 1
#     shards  how many parts
#
# UI_TEST_SHARD_ROOT is a seam for the test harness: the repository to read
# (default: this one).
set -euo pipefail

usage() {
  sed -n '12,15p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
}

if (($# != 2)); then
  usage
  exit 2
fi
readonly shard="$1" shards="$2"
if [[ ! "${shard}" =~ ^[0-9]+$ || ! "${shards}" =~ ^[0-9]+$ ]]; then
  echo "ui-test-shard: shard and shards must be whole numbers, got '${shard}' and '${shards}'" >&2
  exit 2
fi
if ((shard < 1 || shard > shards)); then
  echo "ui-test-shard: there is no shard ${shard} of ${shards}" >&2
  exit 2
fi

root="${UI_TEST_SHARD_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
readonly root

# "<tests> <class>" for each tracked file that declares a UI test class: a
# final class of a test case (XCTestCase, the suite's own UITestCase, or a
# base of its own whose name ends in TestCase), the file's only class of a
# test case, so the file's tests are its. A file with tests it can't tell
# the class of stops the script rather than guess: a class it missed would
# run in no part, and tests in an extension would go unweighed.
classes="$(
  cd "${root}"
  # shellcheck disable=SC2016 # fields for awk, passed through xargs
  git ls-files -z 'App/UITests/*.swift' | xargs -0 awk '
    function settle() {
      if (tests == 0) return
      if (declared > 1) {
        printf "ui-test-shard: %s declares %d classes of a test case, and the script reads one a file: give each its own file\n", file, declared >"/dev/stderr"
        refused = 1
      } else if (name == "") {
        printf "ui-test-shard: %s has tests but no final class of a test case, so the script cannot tell whose they are: declare the suite \"final class <Name>: UITestCase\" (a base of its own ends in TestCase), with its tests in that file, not in an extension\n", file >"/dev/stderr"
        refused = 1
      } else {
        print tests, name
      }
    }
    FNR == 1 { settle(); file = FILENAME; name = ""; declared = 0; tests = 0 }
    /^[[:space:]]*(@[A-Za-z]+[[:space:]]+)*([a-z]+[[:space:]]+)*class[[:space:]]+[A-Za-z0-9_]+[[:space:]]*:[[:space:]]*[A-Za-z0-9_]*TestCase[[:space:]]*([,{]|$)/ { declared++ }
    match($0, /^(@[A-Za-z]+[[:space:]]+)*final class [A-Za-z0-9_]+: [A-Za-z0-9_]*TestCase[[:space:]]*([,{]|$)/) {
      split(substr($0, RSTART, RLENGTH), words, /[ :]+/)
      for (i = 1; words[i] != "class"; i++) {}
      name = words[i + 1]
    }
    /func test[A-Za-z0-9_]*\(/ { tests++ }
    END { settle(); exit refused }
  ' /dev/null
)"
if [[ -z "${classes}" ]]; then
  echo "ui-test-shard: found no UI test classes under ${root}/App/UITests" >&2
  exit 1
fi

# "<seconds> <class>" lines measured on CI, without comments or blank lines.
measured=""
readonly seconds_file="${root}/scripts/ui-test-seconds.txt"
if [[ -f "${seconds_file}" ]]; then
  measured="$(grep -v -E '^[[:space:]]*(#|$)' "${seconds_file}" || true)"
fi
readonly measured
while IFS= read -r line; do
  if [[ -n "${line}" && ! "${line}" =~ ^[0-9]+(\.[0-9]+)?\ [A-Za-z0-9_]+$ ]]; then
    echo "ui-test-shard: ui-test-seconds.txt: '${line}' is not '<seconds> <class>'" >&2
    exit 1
  fi
done <<<"${measured}"

# "<seconds> <class>" for every class: measured, or its tests at the measured
# classes' seconds a test (one with none measured, so test counts deal).
weighed="$(
  awk '
    FNR == NR { if (NF) seconds[$2] = $1; next }
    { tests[$2] = $1; names[++count] = $2 }
    END {
      for (i = 1; i <= count; i++) {
        if (names[i] in seconds) { total += seconds[names[i]]; measuredTests += tests[names[i]] }
      }
      perTest = measuredTests > 0 ? total / measuredTests : 1
      for (i = 1; i <= count; i++) {
        name = names[i]
        print (name in seconds ? seconds[name] : tests[name] * perTest), name
      }
    }
  ' <(printf '%s\n' "${measured}") <(printf '%s\n' "${classes}")
)"
readonly weighed

sort -k1,1gr -k2,2 <<<"${weighed}" | awk -v shard="${shard}" -v shards="${shards}" '
  {
    least = 1
    for (i = 2; i <= shards; i++) if (load[i] < load[least]) least = i
    load[least] += $1
    if (least == shard) print $2
  }
' | sort
