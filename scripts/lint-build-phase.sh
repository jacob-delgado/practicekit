#!/usr/bin/env bash
#
# Lint the Swift sources in a Debug build, so ⌘B and the Xcode MCP's
# BuildProject show SwiftLint's and swift-format's findings with the
# compiler's.
#
# Usage:
#   scripts/lint-build-phase.sh (Xcode runs it: the Lint target)
#
# It lints what `just lint-swiftlint` and `just lint-format` lint, every
# finding a warning at its file, line and column, a rule set as an error
# too: a finding never stops ⌘R, `just run` or a UI test run, and `just
# lint` stays the gate, strict. A build with a finding leaves the stamp
# as it was, so the next build lists it again. A tool that stops before it
# finishes, on a configuration it can't read or Swift it can't parse, fails
# the build; one that isn't installed is one warning saying how to install
# it. Other configurations skip it: a release builds the app and nothing
# else. So does CI (CI=true): its test job runs `just lint`, strict, and
# its UI parts install no SwiftLint, so the phase would only warn there
# that it didn't run. SwiftLint walks the folders its configuration
# names, quick from its cache; swift-format, which keeps none and takes
# seconds over every file, lints the files changed since the last clean
# lint (the phase's stamp).
#
# Xcode runs the phase in its script sandbox, which reads only what the
# phase declares: the Swift files the scheme's build pre-action lists
# before each build (scripts/write-lint-file-list.sh), the two tools'
# configurations and mise.toml. Xcode sets CONFIGURATION, SRCROOT,
# SCRIPT_INPUT_FILE_LIST_0 (the Swift files, as $(SRCROOT)/path lines),
# SCRIPT_OUTPUT_FILE_0 (the stamp) and TMPDIR.
#
# Seams for the test: MISE, the mise to ask for SwiftLint, and SWIFT_FORMAT.
set -euo pipefail

usage() {
  sed -n '7,8p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
}

if (($# != 0)); then
  usage
  exit 2
fi

if [[ "${CONFIGURATION:-}" != Debug || "${CI:-}" == true ]]; then
  exit 0
fi

readonly stamp="${SCRIPT_OUTPUT_FILE_0:?Xcode sets SCRIPT_OUTPUT_FILE_0}"
readonly list="${SCRIPT_INPUT_FILE_LIST_0:?Xcode sets SCRIPT_INPUT_FILE_LIST_0}"
readonly srcroot="${SRCROOT:?Xcode sets SRCROOT}"
cd "${srcroot}"

# find_mise prints where mise is, if anywhere: MISE, or else on PATH or
# where its installer or Homebrew puts it, as Xcode's PATH holds neither.
find_mise() {
  local candidates=("${MISE:-}") candidate
  if [[ -z "${MISE:-}" ]]; then
    candidates=("$(command -v mise || true)" "${HOME}/.local/bin/mise" /opt/homebrew/bin/mise)
  fi
  for candidate in "${candidates[@]}"; do
    if [[ -n "${candidate}" && -x "${candidate}" ]]; then
      printf '%s\n' "${candidate}"
      return
    fi
  done
}

failed=0
found=0

# A Swift file the list leaves out, one git ignores or one new since the
# build began, is out of the sandbox's reach: SwiftLint says so and goes
# on, and a warning on the file says why.
# shellcheck disable=SC2016 # SwiftLint's backticks, matched as they are
readonly unread_to_warning='s/^Could not read contents of `(.+)`$/\1:1:1: warning: SwiftLint couldn'"'"'t read this file, which the Lint phase'"'"'s list leaves out: git ignores it, or it'"'"'s new since the build began/'
# Under --strict every SwiftLint finding is an error at its line.
readonly error_to_warning='s/^(.+:[0-9]+(:[0-9]+)?): error: /\1: warning: /'

# report prints what a tool said and notes a warning in it as a finding.
#   report <output>
report() {
  [[ -n "$1" ]] || return 0
  printf '%s\n' "$1"
  if [[ "$1" == *"warning: "* ]]; then
    found=1
  fi
}

# stopped fails the build for a tool that didn't finish.
#   stopped <tool> <status>
stopped() {
  echo "error: $1 stopped (exit $2) before it finished: the lines above say why"
  failed=1
}

# lint_swiftlint runs SwiftLint over the folders .swiftlint.yml includes.
lint_swiftlint() {
  local mise swiftlint
  mise="$(find_mise)"
  if [[ -z "${mise}" ]]; then
    echo "warning: SwiftLint didn't run: install mise (https://mise.jdx.dev), then run mise install here"
    return 0
  fi
  if ! swiftlint="$("${mise}" which swiftlint 2>/dev/null)"; then
    echo "warning: SwiftLint didn't run: run mise install in ${srcroot}"
    return 0
  fi
  # Exit 2 is SwiftLint's for a serious finding, every one under --strict.
  local output status=0
  output="$("${swiftlint}" lint --strict --quiet \
    --cache-path "${TMPDIR:-/tmp}/PracticeKit-SwiftLint" 2>&1)" || status=$?
  report "$(sed -E -e "${unread_to_warning}" -e "${error_to_warning}" <<<"${output}")"
  case "${status}" in
    0) ;;
    2) found=1 ;;
    *) stopped SwiftLint "${status}" ;;
  esac
}

# changed_files prints the listed Swift files changed since the stamp, or
# every one when the stamp is missing or older than swift-format's
# configuration.
changed_files() {
  local every=0 line file
  if [[ ! -e "${stamp}" || .swift-format -nt "${stamp}" ]]; then
    every=1
  fi
  while IFS= read -r line; do
    file="${line/\$(SRCROOT)/${srcroot}}"
    if [[ -f "${file}" ]] && { ((every)) || [[ "${file}" -nt "${stamp}" ]]; }; then
      printf '%s\n' "${file}"
    fi
  done <"${list}"
}

# lint_format runs swift-format over the changed files.
lint_format() {
  local swift_format=(xcrun swift-format) files=()
  if [[ -n "${SWIFT_FORMAT:-}" ]]; then
    swift_format=("${SWIFT_FORMAT}")
  fi
  while IFS= read -r file; do
    files+=("${file}")
  done < <(changed_files)
  ((${#files[@]})) || return 0
  if ! "${swift_format[@]}" --version >/dev/null 2>&1; then
    echo "warning: swift-format didn't run: select the Xcode .xcode-version names (xcode-select)"
    return 0
  fi
  # Without --strict a finding is a warning and exit 0: a failure is
  # something it couldn't read.
  local output status=0
  output="$("${swift_format[@]}" lint --parallel "${files[@]}" 2>&1)" || status=$?
  report "${output}"
  if ((status != 0)); then
    stopped swift-format "${status}"
  fi
}

# A file saved while the lint runs is newer than the stamp: the stamp takes
# the time the lint started.
started="$(mktemp "${TMPDIR:-/tmp}/PracticeKit-lint.XXXXXX")"
readonly started
trap 'rm -f "${started}"' EXIT
lint_swiftlint
lint_format
if ((failed)); then
  exit 1
fi
if ((found == 0)); then
  touch -r "${started}" "${stamp}"
fi
