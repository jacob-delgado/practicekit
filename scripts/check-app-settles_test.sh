#!/usr/bin/env bash
#
# Tests for check-app-settles.sh, with stand-in apps that idle or spin.
#
# Usage:
#   scripts/check-app-settles_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly check="${here}/check-app-settles.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

idle="${workdir}/idle"
printf '#!/usr/bin/env bash\nsleep 30\n' >"${idle}"
spin="${workdir}/spin"
printf '#!/usr/bin/env bash\nwhile :; do :; done\n' >"${spin}"
quits="${workdir}/quits"
printf '#!/usr/bin/env bash\nexit 0\n' >"${quits}"
chmod +x "${idle}" "${spin}" "${quits}"

expect_exit pass "an app at rest" "${check}" "${idle}" 1
expect_exit fail "an app that keeps working" "${check}" "${spin}" 1
expect_exit fail "an app that quits at launch" "${check}" "${quits}" 1
expect_exit fail "no app" "${check}" "${workdir}/missing"

finish_tests
