#!/usr/bin/env bash
#
# Tests for check-package-size.sh: the gate must count the right files, honor a
# ratcheted budget in both directions and a cohesive ceiling in one, give the
# split-or-bump advice when a directory is over, and never pass when it
# measured nothing.
#
# Usage:
#   scripts/check-package-size_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly check="${here}/check-package-size.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

# repo makes a fresh git repository under the work dir and prints its path.
repo() {
  local dir="${workdir}/${1}"
  mkdir -p "${dir}"
  git -C "${dir}" init -q
  echo "${dir}"
}

# add stages a file with a line of content in a repository.
add() {
  local dir="$1" path="$2"
  mkdir -p "$(dirname "${dir}/${path}")"
  printf 'x\n' >"${dir}/${path}"
  git -C "${dir}" add "${path}"
}

# commit commits every tracked change in a repository, as a fixed author, so
# the fixture never depends on the machine's git identity or signing.
#   commit <repo-dir> <message>
commit() {
  git -C "$1" -c user.name=Test -c user.email=test@example.com \
    -c commit.gpgsign=false commit -qam "$2"
}

# expect runs the gate against a repository and budget file and compares the
# exit status to pass or fail.
#   expect <pass|fail> <name> <repo-dir> <budget-file> [default-max]
expect() {
  expect_exit "$1" "$2" env PACKAGE_SIZE_ROOT="$3" PACKAGE_SIZE_BUDGETS="$4" \
    DEFAULT_MAX_FILES="${5:-12}" "${check}"
}

# An empty budget file is a valid one: every directory then answers to the
# default. Its comment requirement only bites on entries.
empty_budgets="${workdir}/empty-budgets.txt"
printf '# no entries\n' >"${empty_budgets}"

# A directory under the default passes.
under="$(repo under)"
add "${under}" "Sources/X/A.swift"
add "${under}" "Sources/X/B.swift"
expect pass "a directory under the default" "${under}" "${empty_budgets}" 12

# A directory over the default fails.
over="$(repo over)"
for i in 1 2 3; do add "${over}" "Sources/X/F${i}.swift"; done
expect fail "a directory over the default" "${over}" "${empty_budgets}" 2

# Spikes and vendored trees do not count; only the one real source file does.
free="$(repo free)"
add "${free}" "Sources/X/A.swift"
add "${free}" "spikes/s/Sources/One.swift"
add "${free}" "spikes/s/Sources/Two.swift"
add "${free}" "ThirdParty/lame/one.c"
add "${free}" "ThirdParty/lame/two.c"
add "${free}" "Packages/P/ThirdParty/lib/one.h"
add "${free}" "Packages/P/ThirdParty/lib/two.h"
expect pass "spikes and ThirdParty do not count" "${free}" "${empty_budgets}" 1

# A test directory is a grouping of its own and counts like source.
tests="$(repo tests)"
add "${tests}" "Tests/XTests/ATests.swift"
add "${tests}" "Tests/XTests/BTests.swift"
expect fail "unit test files count" "${tests}" "${empty_budgets}" 1

# UI tests count too, so a second UI test file trips a budget of one.
ui="$(repo ui)"
add "${ui}" "App/UITests/OneUITests.swift"
add "${ui}" "App/UITests/TwoUITests.swift"
expect fail "UI test files count" "${ui}" "${empty_budgets}" 1

# C and C++ shims count like Swift.
shims="$(repo shims)"
add "${shims}" "Sources/CShim/shim.cpp"
add "${shims}" "Sources/CShim/shim.h"
expect fail "C and C++ shim files count" "${shims}" "${empty_budgets}" 1

# A declared budget equal to the count passes.
declared="$(repo declared)"
for i in 1 2 3; do add "${declared}" "Sources/Big/F${i}.swift"; done
equal_budgets="${workdir}/equal-budgets.txt"
printf '# big holds three, by decision\nSources/Big 3\n' >"${equal_budgets}"
expect pass "a declared budget equal to the count" "${declared}" "${equal_budgets}" 2

# A declared budget ABOVE the count fails: zero headroom in both directions.
above_budgets="${workdir}/above-budgets.txt"
printf '# big has room it should not\nSources/Big 5\n' >"${above_budgets}"
expect fail "a declared budget above the count" "${declared}" "${above_budgets}" 2

# A cohesive ceiling only fails past it: a grouping spelled file-per-concern by
# design grows a file at a time without a budget edit for each.
cohesive="$(repo cohesive)"
for i in 1 2 3 4; do add "${cohesive}" "App/Sources/Panes/F${i}.swift"; done
ceiling_budgets="${workdir}/ceiling-budgets.txt"
printf '# one file per pane, by design\nApp/Sources/Panes 6 cohesive\n' >"${ceiling_budgets}"
expect pass "a cohesive directory under its ceiling" "${cohesive}" "${ceiling_budgets}" 2

low_ceiling_budgets="${workdir}/low-ceiling-budgets.txt"
printf '# one file per pane, by design\nApp/Sources/Panes 3 cohesive\n' >"${low_ceiling_budgets}"
expect_output fail "a cohesive directory past its ceiling" "There are TWO legitimate" \
  env PACKAGE_SIZE_ROOT="${cohesive}" PACKAGE_SIZE_BUDGETS="${low_ceiling_budgets}" \
  DEFAULT_MAX_FILES=2 "${check}"

# A cohesive entry is still earned by size: one at or under the default is
# refused, so the kind cannot become a way to register small directories.
expect_output fail "a cohesive directory at the default" "is at or under the default" \
  env PACKAGE_SIZE_ROOT="${cohesive}" PACKAGE_SIZE_BUDGETS="${ceiling_budgets}" \
  DEFAULT_MAX_FILES=4 "${check}"

# --list shows how far each cohesive directory is from its ceiling.
expect_output pass "--list prints a cohesive directory's headroom" \
  "$(printf '%-46s %4d / %-4d (cohesive, 2 to the ceiling)' App/Sources/Panes 4 6)" \
  env PACKAGE_SIZE_ROOT="${cohesive}" PACKAGE_SIZE_BUDGETS="${ceiling_budgets}" \
  DEFAULT_MAX_FILES=2 "${check}" --list

# Every other directory keeps zero headroom, and one past the default is told
# to split or bump.
expect_output fail "a directory past the default" "There are TWO legitimate" \
  env PACKAGE_SIZE_ROOT="${over}" PACKAGE_SIZE_BUDGETS="${empty_budgets}" \
  DEFAULT_MAX_FILES=2 "${check}"

# An entry of a kind the gate does not know fails rather than passing.
for entry in "App/Sources/Panes 6 cohesiv" "App/Sources/Panes cohesive" "App/Sources/Panes 6 cohesive extra"; do
  unknown_budgets="${workdir}/unknown-budgets.txt"
  printf '# a reason\n%s\n' "${entry}" >"${unknown_budgets}"
  expect fail "a malformed entry: ${entry}" "${cohesive}" "${unknown_budgets}" 2
done

# An entry with no reason comment above it fails.
uncommented="${workdir}/uncommented-budgets.txt"
printf 'Sources/Big 3\n' >"${uncommented}"
expect fail "an entry without a reason comment" "${declared}" "${uncommented}" 2

# An exempt tree passes however many files it holds.
exempt="$(repo exempt)"
for i in 1 2 3 4 5; do add "${exempt}" "App/Generated/F${i}.swift"; done
exempt_budgets="${workdir}/exempt-budgets.txt"
printf '# generated tree, not a concern budget\nApp/Generated exempt\n' >"${exempt_budgets}"
expect pass "an exempt generated tree" "${exempt}" "${exempt_budgets}" 2

# A new file not yet staged counts, so a gate run before `git add` sees the
# files the commit will add.
unstaged="$(repo unstaged)"
add "${unstaged}" "Sources/X/A.swift"
add "${unstaged}" "Sources/X/B.swift"
printf 'x\n' >"${unstaged}/Sources/X/C.swift"
expect_output fail "a new file not yet staged counts" "Sources/X holds 3 files" \
  env PACKAGE_SIZE_ROOT="${unstaged}" PACKAGE_SIZE_BUDGETS="${empty_budgets}" \
  DEFAULT_MAX_FILES=2 "${check}"

# What .gitignore excludes never counts: a scratch file cannot fail the gate.
ignored="$(repo ignored)"
add "${ignored}" "Sources/X/A.swift"
add "${ignored}" "Sources/X/B.swift"
printf 'Scratch.swift\n' >"${ignored}/.gitignore"
printf 'x\n' >"${ignored}/Sources/X/Scratch.swift"
expect pass "an ignored file does not count" "${ignored}" "${empty_budgets}" 2

# A file moved but not yet staged counts once, where it now is: the commit
# `git add -A` makes holds it there and no longer where it was.
moved="$(repo moved)"
add "${moved}" "Sources/X/A.swift"
add "${moved}" "Sources/X/B.swift"
mv "${moved}/Sources/X/A.swift" "${moved}/Sources/X/Renamed.swift"
expect_output pass "a file moved but not yet staged counts once" \
  "$(printf '%-46s %4d / %-4d (default)' Sources/X 2 12)" \
  env PACKAGE_SIZE_ROOT="${moved}" PACKAGE_SIZE_BUDGETS="${empty_budgets}" "${check}" --list

# A conflicted file counts once, though the index holds it once per side
# while the merge is stopped.
conflicted="$(repo conflicted)"
add "${conflicted}" "Sources/X/A.swift"
commit "${conflicted}" base
git -C "${conflicted}" checkout -qb theirs
printf 'theirs\n' >"${conflicted}/Sources/X/A.swift"
commit "${conflicted}" theirs
git -C "${conflicted}" checkout -q -
printf 'ours\n' >"${conflicted}/Sources/X/A.swift"
commit "${conflicted}" ours
if git -C "${conflicted}" -c rerere.enabled=false merge -q theirs >/dev/null 2>&1; then
  echo "check-package-size_test: the conflict's fixture merged cleanly" >&2
  exit 1
fi
expect_output pass "a conflicted file counts once" \
  "$(printf '%-46s %4d / %-4d (default)' Sources/X 1 12)" \
  env PACKAGE_SIZE_ROOT="${conflicted}" PACKAGE_SIZE_BUDGETS="${empty_budgets}" "${check}" --list

# --committed measures the commit checked out, what a push sends: a file
# staged or new beside it is in no pushed commit, so it never refuses a push.
pushed="$(repo pushed)"
add "${pushed}" "Sources/X/A.swift"
add "${pushed}" "Sources/X/B.swift"
commit "${pushed}" base
add "${pushed}" "Sources/X/Staged.swift"
printf 'x\n' >"${pushed}/Sources/X/New.swift"
expect_exit pass "a file not committed does not fail the committed count" \
  env PACKAGE_SIZE_ROOT="${pushed}" PACKAGE_SIZE_BUDGETS="${empty_budgets}" \
  DEFAULT_MAX_FILES=2 "${check}" --committed

# The committed count still refuses a pushed commit that over-fills a
# directory.
expect_output fail "the committed count refuses a directory over its budget" \
  "Sources/X holds 2 files" \
  env PACKAGE_SIZE_ROOT="${pushed}" PACKAGE_SIZE_BUDGETS="${empty_budgets}" \
  DEFAULT_MAX_FILES=1 "${check}" --committed

# A repository with nothing counted fails rather than passing on nothing.
emptyrepo="$(repo emptyrepo)"
expect fail "a repository with no source files" "${emptyrepo}" "${empty_budgets}" 12

finish_tests
