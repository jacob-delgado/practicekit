#!/usr/bin/env bash
#
# Tests for verify-asset-digests.sh: a directory passes only with exactly the
# files its producer recorded, byte for byte.
#
# Usage:
#   scripts/release/verify-asset-digests_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly script="${here}/verify-asset-digests.sh"

# shellcheck source=../lib/testing.sh
source "${here}/../lib/testing.sh"

# A fresh directory holding the app's two release files, and their manifest.
fresh() { # <name>
  local dir="${workdir}/$1"
  mkdir -p "${dir}"
  printf 'disk image' >"${dir}/PracticeKit-1.0.0.dmg"
  printf 'update' >"${dir}/PracticeKit-1.0.0.zip"
  (cd "${dir}" && sha256sum -- PracticeKit-1.0.0.dmg PracticeKit-1.0.0.zip)
}

good="$(fresh good)"
expect_exit pass "exactly the recorded files" \
  bash "${script}" "${workdir}/good" "${good}" PracticeKit-1.0.0.dmg PracticeKit-1.0.0.zip

extra="$(fresh extra)"
printf 'surprise' >"${workdir}/extra/other.dmg"
expect_exit 1 "a file no producer recorded" bash "${script}" "${workdir}/extra" "${extra}"

changed="$(fresh changed)"
printf 'different bytes' >"${workdir}/changed/PracticeKit-1.0.0.zip"
expect_exit 1 "a file changed after it was recorded" \
  bash "${script}" "${workdir}/changed" "${changed}"

missing="$(fresh missing)"
rm "${workdir}/missing/PracticeKit-1.0.0.dmg"
expect_exit 1 "a recorded file missing" bash "${script}" "${workdir}/missing" "${missing}"

handed="$(fresh handed)"
expect_exit 1 "a recorded file the producer does not hand off" \
  bash "${script}" "${workdir}/handed" "${handed}" PracticeKit-1.0.0.dmg

expect_exit 2 "an empty manifest" bash "${script}" "${workdir}/good" ""

finish_tests
