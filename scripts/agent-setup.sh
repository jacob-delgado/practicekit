#!/usr/bin/env bash
#
# Set up Claude Code for this project on this Mac, once a clone: install
# the plugins .claude/settings.json enables that aren't installed yet, and
# point xcode-build-server, where it is installed, at this checkout, so the
# swift-lsp plugin reads the app's code. Run it again at any time, from
# any folder of the checkout: it does only what is missing.
#
# Usage:
#   scripts/agent-setup.sh
#
# Xcode's own plugin (its MCP server and skills) comes with Xcode, in a
# folder that changes with each Xcode build, and no marketplace lists it,
# so it isn't installed: `just claude` starts Claude Code with it, asking
# xcrun for its folder each time.
#
# Its seams: CLAUDE, XCRUN and XCODE_BUILD_SERVER name the commands it runs
# (XCODE_BUILD_SERVER set empty means it isn't installed), and SETTINGS the
# project settings it reads the plugins from, from the checkout's top.
set -euo pipefail

readonly claude="${CLAUDE:-claude}"
readonly xcrun="${XCRUN:-xcrun}"
readonly settings="${SETTINGS:-.claude/settings.json}"
build_server="${XCODE_BUILD_SERVER-$(command -v xcode-build-server || true)}"
readonly build_server

usage() {
  sed -n '/^# Usage:/,/^#$/{/^#$/d;s/^# \{0,1\}//;p;}' "$0" >&2
  exit 2
}

say() {
  echo "agent-setup: $*"
}

install_plugins() {
  local installed enabled id
  if ! installed="$("${claude}" plugin list --json | jq -r '.[].id')"; then
    say "could not list the installed plugins (${claude} plugin list --json)" >&2
    return 1
  fi
  enabled="$(jq -r '.enabledPlugins // {} | to_entries[] | select(.value) | .key' "${settings}")"
  while IFS= read -r id; do
    [[ -n "${id}" ]] || continue
    if grep -qxF "${id}" <<<"${installed}"; then
      say "${id} is installed"
    elif "${claude}" plugin install "${id}" --scope project; then
      say "installed ${id}"
    else
      say "could not install ${id}: see the error above" >&2
      return 1
    fi
  done <<<"${enabled}"
}

point_build_server() {
  if [[ -z "${build_server}" ]]; then
    say "xcode-build-server isn't installed: it is optional, for swift-lsp in App/ (CONTRIBUTING.md, Working with Claude Code)"
  elif [[ -f buildServer.json ]]; then
    say "xcode-build-server already reads this checkout"
  else
    "${build_server}" config -project PracticeKit.xcodeproj -scheme PracticeKit
    say "xcode-build-server reads this checkout once Xcode's MCP has built it once (BuildProject)"
  fi
}

name_xcode_plugin() {
  local folder
  if folder="$("${xcrun}" agent plugin path --plugin-format claude 2>/dev/null)"; then
    say "Xcode's plugin is in ${folder}: start Claude Code with \`just claude\` to load it"
  else
    say "this Xcode has no Claude Code plugin (xcrun agent plugin path): Xcode's MCP tools won't load"
  fi
}

main() {
  (($# == 0)) || usage
  if ! command -v "${claude}" >/dev/null; then
    say "Claude Code isn't installed: see https://code.claude.com/docs/en/setup" >&2
    exit 1
  fi
  cd "$(git rev-parse --show-toplevel)"
  install_plugins
  point_build_server
  name_xcode_plugin
}

main "$@"
