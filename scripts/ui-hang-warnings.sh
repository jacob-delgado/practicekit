#!/usr/bin/env bash
#
# Prints the warnings a UI test part's hang samples call for, as GitHub
# annotations: "A UI test hung" when the folder holds anything, naming the
# artifact the folder is uploaded as. Prints nothing for an empty or missing
# folder, the usual case.
#
# Usage:
#   scripts/ui-hang-warnings.sh <hang samples folder> <artifact name>
#
# CI's UI test parts run it after their tests (ci.yml, "Say which UI tests
# passed only on a retry"); the folder is just's test-ui-shard's
# tmp/hang-samples.
set -euo pipefail

usage() {
  sed -n '8,9p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
}

if (($# != 2)); then
  usage
  exit 2
fi
readonly folder="$1" artifact="$2"

if [[ -n "$(ls -A "${folder}" 2>/dev/null)" ]]; then
  echo "::warning::A UI test hung: ${artifact} has where."
fi
