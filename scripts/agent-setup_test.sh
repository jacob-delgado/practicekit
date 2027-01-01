#!/usr/bin/env bash
#
# Tests for agent-setup.sh, with stand-ins for claude, xcrun and
# xcode-build-server that log what they are asked: the plugins installed
# and left alone, a failed install, no Claude Code, xcode-build-server
# pointed at a checkout once, and an Xcode with or without its plugin.
#
# Usage:
#   scripts/agent-setup_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly setup="${here}/agent-setup.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

readonly log="${workdir}/calls.log"
readonly installed="${workdir}/installed.json"

fake_claude="${workdir}/claude"
cat >"${fake_claude}" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
echo "claude $*" >>"${CALLS}"
case "$*" in
  "plugin list --json") cat "${INSTALLED}" ;;
  "plugin install "*) exit "${INSTALL_STATUS:-0}" ;;
  *) echo "fake claude: unexpected: $*" >&2; exit 64 ;;
esac
EOF
chmod +x "${fake_claude}"
readonly fake_claude

fake_xcrun="${workdir}/xcrun"
cat >"${fake_xcrun}" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
[[ "$*" == "agent plugin path --plugin-format claude" ]] || exit 64
[[ -n "${PLUGIN_PATH}" ]] || { echo "xcrun: no plugin" >&2; exit 1; }
echo "${PLUGIN_PATH}"
EOF
chmod +x "${fake_xcrun}"
readonly fake_xcrun

fake_build_server="${workdir}/xcode-build-server"
cat >"${fake_build_server}" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
echo "xcode-build-server $*" >>"${CALLS}"
echo '{}' >buildServer.json
EOF
chmod +x "${fake_build_server}"
readonly fake_build_server

# checkout makes a fresh repository holding a project settings file that
# enables a@market and b@market and turns c@market off, and a folder App,
# and prints it. It runs in a subshell, so a counter would never count.
checkout() {
  local dir
  dir="$(mktemp -d "${workdir}/checkout-XXXXXX")"
  mkdir -p "${dir}/.claude" "${dir}/App"
  git init -q "${dir}"
  cat >"${dir}/.claude/settings.json" <<'EOF'
{
  "enabledPlugins": {
    "a@market": true,
    "b@market": true,
    "c@market": false
  }
}
EOF
  echo "${dir}"
}

# given_installed sets the plugins claude lists as installed.
given_installed() {
  local json="[" id
  for id in "$@"; do
    json+="{\"id\":\"${id}\",\"scope\":\"user\",\"enabled\":true},"
  done
  echo "${json%,}]" >"${installed}"
  : >"${log}"
}

readonly stand_ins=(CLAUDE="${fake_claude}" XCRUN="${fake_xcrun}"
  CALLS="${log}" INSTALLED="${installed}")

given_installed a@market
dir="$(checkout)"
expect_output pass "a plugin the project enables and lacks is installed" \
  "agent-setup: installed b@market" \
  run_in "${dir}" env "${stand_ins[@]}" XCODE_BUILD_SERVER= PLUGIN_PATH=/x \
  "${setup}"
expect_exit pass "it is installed for the project" \
  grep -qx "claude plugin install b@market --scope project" "${log}"
expect_exit fail "a plugin already installed isn't installed again" \
  grep -q "install a@market" "${log}"
expect_exit fail "a plugin the project turns off isn't installed" \
  grep -q "install c@market" "${log}"

given_installed a@market b@market
dir="$(checkout)"
expect_output pass "a plugin already installed is named as such" \
  "agent-setup: b@market is installed" \
  run_in "${dir}" env "${stand_ins[@]}" XCODE_BUILD_SERVER= PLUGIN_PATH=/x \
  "${setup}"

given_installed
dir="$(checkout)"
expect_output 1 "an install that fails stops the setup" \
  "agent-setup: could not install a@market" \
  run_in "${dir}" env "${stand_ins[@]}" XCODE_BUILD_SERVER= PLUGIN_PATH=/x \
  INSTALL_STATUS=3 "${setup}"

dir="$(checkout)"
expect_output 1 "without Claude Code it says where to get it" \
  "agent-setup: Claude Code isn't installed" \
  run_in "${dir}" env "${stand_ins[@]}" CLAUDE="${workdir}/no-claude" \
  XCODE_BUILD_SERVER= PLUGIN_PATH=/x "${setup}"

given_installed a@market b@market
dir="$(checkout)"
expect_output pass "xcode-build-server is pointed at the checkout" \
  "agent-setup: xcode-build-server reads this checkout" \
  run_in "${dir}" env "${stand_ins[@]}" \
  XCODE_BUILD_SERVER="${fake_build_server}" PLUGIN_PATH=/x "${setup}"
expect_exit pass "it is pointed at the project and its scheme" \
  grep -qx "xcode-build-server config -project PracticeKit.xcodeproj -scheme PracticeKit" "${log}"

: >"${log}"
expect_output pass "a checkout already pointed is left alone" \
  "agent-setup: xcode-build-server already reads this checkout" \
  run_in "${dir}" env "${stand_ins[@]}" \
  XCODE_BUILD_SERVER="${fake_build_server}" PLUGIN_PATH=/x "${setup}"
expect_exit fail "it isn't pointed again" grep -q "xcode-build-server" "${log}"

dir="$(checkout)"
expect_output pass "without xcode-build-server it says the step is optional" \
  "agent-setup: xcode-build-server isn't installed" \
  run_in "${dir}" env "${stand_ins[@]}" XCODE_BUILD_SERVER= PLUGIN_PATH=/x \
  "${setup}"

dir="$(checkout)"
expect_output pass "with Xcode's plugin it says how to start Claude with it" \
  "just claude" \
  run_in "${dir}" env "${stand_ins[@]}" XCODE_BUILD_SERVER= PLUGIN_PATH=/x \
  "${setup}"

dir="$(checkout)"
expect_output pass "an Xcode without the plugin is said, not fatal" \
  "agent-setup: this Xcode has no Claude Code plugin" \
  run_in "${dir}" env "${stand_ins[@]}" XCODE_BUILD_SERVER= PLUGIN_PATH= \
  "${setup}"

given_installed a@market
dir="$(checkout)"
expect_output pass "run from a folder of the checkout, it sets up the checkout" \
  "agent-setup: xcode-build-server reads this checkout" \
  run_in "${dir}/App" env "${stand_ins[@]}" \
  XCODE_BUILD_SERVER="${fake_build_server}" PLUGIN_PATH=/x "${setup}"
expect_exit pass "its build server file is the checkout's" \
  test -f "${dir}/buildServer.json"

expect_output 2 "an argument prints the usage" "Usage:" "${setup}" extra

finish_tests
