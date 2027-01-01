#!/usr/bin/env bash
#
# Tests for testing.sh's `within`: a command that ends in time exits as it
# does, and one that runs past its limit exits 124, even when it ends the
# moment it is stopped, with its own status (a case that wants the TERM
# status must fail if it hangs).
#
# Usage:
#   scripts/lib/testing_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=testing.sh
source "${here}/testing.sh"

# ends_at_once_on_term waits, and exits with TERM's status the moment it is
# stopped.
# shellcheck disable=SC2329 # the cases call it
ends_at_once_on_term() {
  trap 'exit 143' TERM
  sleep 10 &
  wait
}

# A touch that takes a while, so a limit's marker written after the
# command is stopped is written only once the command has ended. A
# second is long past the moment `within` takes to stop its watchdog.
mkdir -p "${workdir}/slow"
printf '#!/bin/bash\nsleep 1\nexec /usr/bin/touch "$@"\n' >"${workdir}/slow/touch"
chmod +x "${workdir}/slow/touch"

expect_exit 7 "a command that ends in time exits as it does" \
  within 5 bash -c 'exit 7'
expect_exit 124 "a command past its limit exits 124" \
  within 0.5 sleep 10
expect_exit 124 "a command past its limit that ends on TERM still exits 124" \
  env PATH="${workdir}/slow:${PATH}" bash -c "$(declare -f within stop_tree ends_at_once_on_term); \
    $(declare -p workdir); within 0.5 ends_at_once_on_term"

finish_tests
