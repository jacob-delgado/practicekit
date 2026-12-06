#!/usr/bin/env bash
#
# Prints the UI test classes one of several CI runners runs, one per line, so
# the suite runs in parallel. The suite took 68 minutes on one runner, almost
# all of it testing, not building. Classes are dealt largest first, each to
# the shard with the fewest tests so far: test counts stand in for time,
# which no file has to keep current, and a new class joins a shard by itself.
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
  sed -n '9,12p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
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

# "<tests> <class>" for each tracked file that declares a UI test class.
classes="$(
  cd "${root}"
  # shellcheck disable=SC2016 # fields for awk, passed through xargs
  git ls-files -z 'App/UITests/*.swift' | xargs -0 awk '
    FNR == 1 { if (name != "") print count, name; name = ""; count = 0 }
    match($0, /^final class [A-Za-z0-9_]+: XCTestCase/) {
      split(substr($0, RSTART, RLENGTH), words, /[ :]+/)
      name = words[3]
    }
    /func test[A-Za-z0-9_]*\(/ { count++ }
    END { if (name != "") print count, name }
  ' /dev/null
)"
if [[ -z "${classes}" ]]; then
  echo "ui-test-shard: found no UI test classes under ${root}/App/UITests" >&2
  exit 1
fi

sort -k1,1nr -k2,2 <<<"${classes}" | awk -v shard="${shard}" -v shards="${shards}" '
  {
    least = 1
    for (i = 2; i <= shards; i++) if (load[i] < load[least]) least = i
    load[least] += $1
    if (least == shard) print $2
  }
' | sort
