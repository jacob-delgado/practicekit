#!/usr/bin/env bash
#
# Tests for lint-build-phase.sh, with a stand-in mise, SwiftLint and
# swift-format that log how they were called.
#
# Usage:
#   scripts/lint-build-phase_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly phase="${here}/lint-build-phase.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

tools="${workdir}/tools"
mkdir -p "${tools}"
# SwiftLint finds a violation in a file holding "VIOLATION", an error under
# --strict, and exits 2, as it does for a serious finding. A configuration
# holding "BROKEN" stops it, as one it can't parse does.
cat >"${tools}/swiftlint" <<'EOF'
#!/usr/bin/env bash
echo "swiftlint $*" >>"${TOOL_LOG}"
if grep -q BROKEN .swiftlint.yml 2>/dev/null; then
  echo "error: Cannot parse YAML file" >&2
  exit 134
fi
if [[ -e New.swift ]]; then
  echo "Could not read contents of \`$(pwd)/New.swift\`" >&2
fi
if grep -l VIOLATION ./*.swift >/dev/null 2>&1; then
  echo "$(pwd)/A.swift:1:1: error: Force Unwrapping Violation (force_unwrapping)"
  exit 2
fi
EOF
# swift-format finds a problem in a file holding "UNFORMATTED": a warning
# and exit 0, or an error and exit 1 under --strict. A file holding
# "UNPARSABLE" stops it, as invalid Swift does.
cat >"${tools}/swift-format" <<'EOF'
#!/usr/bin/env bash
[[ "$1" == --version ]] && exit 0
echo "swift-format $*" >>"${TOOL_LOG}"
severity=warning
status=0
[[ " $* " == *" --strict "* ]] && severity=error
for file in "$@"; do
  [[ -f "${file}" ]] || continue
  if grep -q UNPARSABLE "${file}"; then
    echo "${file}:1:1: error: expected expression" >&2
    exit 1
  fi
  if grep -q UNFORMATTED "${file}"; then
    echo "${file}:1:1: ${severity}: [Indentation] indent by 4 spaces" >&2
    [[ "${severity}" == error ]] && status=1
  fi
done
exit "${status}"
EOF
printf '#!/usr/bin/env bash\n[[ "$*" == "which swiftlint" ]] && echo "%s"\n' \
  "${tools}/swiftlint" >"${tools}/mise"
printf '#!/usr/bin/env bash\nexit 1\n' >"${tools}/mise-without-swiftlint"
chmod +x "${tools}"/*

# project makes a source root with two listed Swift files, the list as
# write-lint-file-list.sh writes it and a temporary folder, and prints the
# root.
#   project <name>
project() {
  local root="${workdir}/$1"
  mkdir -p "${root}/derived" "${root}/tmp"
  printf 'let a = 1\n' >"${root}/A.swift"
  printf 'let b = 2\n' >"${root}/B.swift"
  printf '{}\n' >"${root}/.swift-format"
  # shellcheck disable=SC2016 # Xcode's $(SRCROOT), written as it is
  printf '$(SRCROOT)/A.swift\n$(SRCROOT)/B.swift\n' >"${root}/swift-files.xcfilelist"
  touch -t 202601010000 "${root}/A.swift" "${root}/B.swift" "${root}/.swift-format"
  : >"${root}/tool.log"
  printf '%s\n' "${root}"
}

# run_phase runs the phase as Xcode would on a project, in a configuration,
# with no MISE, so it looks for mise itself.
#   run_phase <root> <configuration> [VAR=value...]
run_phase() {
  local root="$1" configuration="$2"
  shift 2
  env -u MISE -u CI CONFIGURATION="${configuration}" SRCROOT="${root}" \
    SCRIPT_INPUT_FILE_LIST_0="${root}/swift-files.xcfilelist" \
    SCRIPT_OUTPUT_FILE_0="${root}/derived/lint.stamp" TMPDIR="${root}/tmp" \
    TOOL_LOG="${root}/tool.log" SWIFT_FORMAT="${tools}/swift-format" "$@" "${phase}"
}

# lint runs the phase with the stand-in mise.
#   lint <root> <configuration> [VAR=value...]
lint() {
  local root="$1" configuration="$2"
  shift 2
  run_phase "${root}" "${configuration}" MISE="${tools}/mise" "$@"
}

# expect_log checks that the tools' log holds, or lacks, a text.
#   expect_log <holds|lacks> <name> <root> <text>
expect_log() {
  local want="$1" name="$2" root="$3" text="$4"
  count_case
  if grep -qF -- "${text}" "${root}/tool.log"; then
    [[ "${want}" == holds ]] || fail_case "${name}" "the log holds '${text}'"
  else
    [[ "${want}" == lacks ]] || fail_case "${name}" "the log lacks '${text}'"
  fi
}

# A release builds the app and nothing else.
release="$(project release)"
expect_exit pass "a release build" lint "${release}" Release
expect_exit 1 "a release build runs no tool" grep -q . "${release}/tool.log"

# CI lints with just lint, strict, and a UI part installs no SwiftLint: a
# Debug build there lints nothing and says nothing.
ci="$(project ci)"
printf 'VIOLATION\n' >"${ci}/A.swift"
expect_exit pass "a Debug build on CI" lint "${ci}" Debug CI=true
expect_exit 1 "a Debug build on CI says nothing" grep -q . "${case_output}"
expect_exit 1 "a Debug build on CI runs no tool" grep -q . "${ci}/tool.log"

# The first Debug build lints every file, as just lint does.
first="$(project first)"
expect_exit pass "a clean first build" lint "${first}" Debug
expect_log holds "SwiftLint as just lint-swiftlint runs it" "${first}" "swiftlint lint --strict --quiet"
expect_log holds "swift-format over every file" "${first}" \
  "swift-format lint --parallel ${first}/A.swift ${first}/B.swift"
expect_exit pass "a clean lint leaves its stamp" test -e "${first}/derived/lint.stamp"

# The next lints only what changed since.
: >"${first}/tool.log"
printf 'let a = 3\n' >"${first}/A.swift"
touch -t 203001010000 "${first}/A.swift"
expect_exit pass "a build after one change" lint "${first}" Debug
expect_log holds "swift-format over the changed file" "${first}" \
  "swift-format lint --parallel ${first}/A.swift"
expect_log lacks "swift-format leaves the rest" "${first}" "${first}/B.swift"
expect_log holds "SwiftLint every time, from its cache" "${first}" "swiftlint lint"

: >"${first}/tool.log"
touch -t 202601010000 "${first}/A.swift"
expect_exit pass "a build with nothing changed" lint "${first}" Debug
expect_log lacks "no swift-format with nothing changed" "${first}" "swift-format"

# A new swift-format configuration lints every file again.
: >"${first}/tool.log"
touch -t 203001010000 "${first}/.swift-format"
expect_exit pass "a build after a new configuration" lint "${first}" Debug
expect_log holds "swift-format over every file again" "${first}" "${first}/B.swift"

# A finding is a warning in Xcode's form, even from a rule set as an error,
# so it never stops a build; the stamp stays as it was, so the next build
# lists it again.
found="$(project swiftlint-finding)"
printf 'VIOLATION\n' >"${found}/A.swift"
touch -t 202601010000 "${found}/derived/lint.stamp" "${found}/stamp.before"
expect_output pass "a SwiftLint finding" \
  "A.swift:1:1: warning: Force Unwrapping Violation" lint "${found}" Debug
expect_exit fail "a SwiftLint finding is no error" grep -q "error:" "${case_output}"
expect_exit fail "a SwiftLint finding leaves the stamp" \
  test "${found}/derived/lint.stamp" -nt "${found}/stamp.before"
fresh="$(project first-finding)"
printf 'VIOLATION\n' >"${fresh}/A.swift"
expect_exit pass "a first build with a finding" lint "${fresh}" Debug
expect_exit 1 "no stamp after a first build with a finding" test -e "${fresh}/derived/lint.stamp"
formatted="$(project format-finding)"
printf 'UNFORMATTED\n' >"${formatted}/B.swift"
touch -t 202901010000 "${formatted}/B.swift"
touch -t 202601010000 "${formatted}/derived/lint.stamp" "${formatted}/stamp.before"
expect_output pass "a swift-format finding" \
  "${formatted}/B.swift:1:1: warning: [Indentation]" lint "${formatted}" Debug
expect_exit fail "a swift-format finding leaves the stamp" \
  test "${formatted}/derived/lint.stamp" -nt "${formatted}/stamp.before"
expect_output pass "a swift-format finding is listed on the next build too" \
  "${formatted}/B.swift:1:1: warning: [Indentation]" lint "${formatted}" Debug

# A tool that can't finish fails the build, and says so plainly.
broken="$(project swiftlint-broken)"
printf 'BROKEN\n' >"${broken}/.swiftlint.yml"
expect_output fail "SwiftLint stops" \
  "error: SwiftLint stopped (exit 134) before it finished" lint "${broken}" Debug
unparsable="$(project format-unparsable)"
printf 'UNPARSABLE\n' >"${unparsable}/A.swift"
expect_output fail "swift-format stops" \
  "error: swift-format stopped (exit 1) before it finished" lint "${unparsable}" Debug

# A file the list leaves out, one git ignores or one new since the build
# began, is out of the sandbox's reach: a warning on it says why.
new="$(project new-file)"
printf 'let c = 3\n' >"${new}/New.swift"
expect_output pass "a file the list leaves out" \
  "${new}/New.swift:1:1: warning: SwiftLint couldn't read this file, which the Lint phase's list leaves out: git ignores it, or it's new since the build began" \
  lint "${new}" Debug

# A listed file deleted since the list was written is left out.
gone="$(project gone)"
rm "${gone}/B.swift"
expect_exit pass "a listed file that's gone" lint "${gone}" Debug
expect_log lacks "swift-format leaves out the gone file" "${gone}" "${gone}/B.swift"

# Xcode's PATH holds neither place mise is installed, so the phase looks
# on PATH, then where its installer and Homebrew put it.
onpath="$(project mise-on-path)"
mkdir -p "${workdir}/path-bin" "${workdir}/home-without-mise"
cp "${tools}/mise" "${workdir}/path-bin/mise"
expect_exit pass "mise on PATH" run_phase "${onpath}" Debug \
  HOME="${workdir}/home-without-mise" PATH="${workdir}/path-bin:/usr/bin:/bin"
expect_log holds "SwiftLint through the mise on PATH" "${onpath}" "swiftlint lint"
installed="$(project mise-installed)"
mkdir -p "${workdir}/home/.local/bin"
cp "${tools}/mise" "${workdir}/home/.local/bin/mise"
expect_exit pass "mise where its installer puts it" run_phase "${installed}" Debug \
  HOME="${workdir}/home" PATH=/usr/bin:/bin
expect_log holds "SwiftLint through the installed mise" "${installed}" "swiftlint lint"

# A tool that isn't installed is a warning, and the build goes on.
nomise="$(project no-mise)"
expect_output pass "no mise" "warning: SwiftLint didn't run: install mise" \
  lint "${nomise}" Debug MISE="${workdir}/no-such-mise" PATH=/usr/bin:/bin
expect_log holds "swift-format runs without mise" "${nomise}" "swift-format lint"
noswiftlint="$(project no-swiftlint)"
expect_output pass "no SwiftLint" "warning: SwiftLint didn't run: run mise install" \
  lint "${noswiftlint}" Debug MISE="${tools}/mise-without-swiftlint"
noformat="$(project no-swift-format)"
expect_output pass "no swift-format" "warning: swift-format didn't run" \
  lint "${noformat}" Debug SWIFT_FORMAT="${workdir}/no-such-swift-format"

expect_output 2 "an argument" "Usage:" "${phase}" extra

finish_tests
