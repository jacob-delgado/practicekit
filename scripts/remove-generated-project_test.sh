#!/usr/bin/env bash
#
# Tests for remove-generated-project.sh, on a repository of its own.
#
# Usage:
#   scripts/remove-generated-project_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly script="${here}/remove-generated-project.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

# repository makes a git repository holding the script and a project with
# the files named, the committed JSON project tracked, and prints its root.
#   repository <name> <file in App.xcodeproj...>
repository() {
  local root="${workdir}/$1" file
  shift
  mkdir -p "${root}/scripts" "${root}/App.xcodeproj"
  cp "${script}" "${root}/scripts/"
  git -C "${root}" init --quiet
  for file in "$@"; do
    printf '// %s\n' "${file}" >"${root}/App.xcodeproj/${file}"
  done
  git -C "${root}" add scripts
  if [[ -e "${root}/App.xcodeproj/project.xcproj" ]]; then
    git -C "${root}" add App.xcodeproj/project.xcproj
  fi
  printf '%s\n' "${root}"
}

# removing runs the script on a repository's project.
#   removing <root>
removing() {
  "$1/scripts/remove-generated-project.sh" App.xcodeproj
}

root="$(repository leftovers project.xcproj project.pbxproj swift-files.xcfilelist)"
expect_output pass "says it removed an untracked project.pbxproj beside the committed project" \
  "removed App.xcodeproj/project.pbxproj" removing "${root}"
for gone in project.pbxproj swift-files.xcfilelist; do
  expect_exit fail "removes ${gone}" test -e "${root}/App.xcodeproj/${gone}"
done
expect_exit pass "keeps the committed project" test -e "${root}/App.xcodeproj/project.xcproj"
expect_output pass "says nothing once there is nothing to remove" "" removing "${root}"
count_case
if [[ -s "${case_output}" ]]; then
  fail_case "says nothing once there is nothing to remove" "printed: $(cat "${case_output}")"
fi

root="$(repository older project.pbxproj swift-files.xcfilelist)"
expect_exit pass "leaves a project with no project.xcproj alone" removing "${root}"
for kept in project.pbxproj swift-files.xcfilelist; do
  expect_exit pass "keeps ${kept} when there is no project.xcproj" test -e "${root}/App.xcodeproj/${kept}"
done

root="$(repository tracked project.xcproj project.pbxproj)"
git -C "${root}" add App.xcodeproj/project.pbxproj
expect_exit pass "leaves a tracked project.pbxproj to the person" removing "${root}"
expect_exit pass "keeps a tracked project.pbxproj" test -e "${root}/App.xcodeproj/project.pbxproj"

expect_output 2 "takes one project at most" "Usage:" "${script}" a b

finish_tests
