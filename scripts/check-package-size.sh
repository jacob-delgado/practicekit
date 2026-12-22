#!/usr/bin/env bash
#
# Fail if a source directory holds more files than its declared budget.
#
# Usage:
#   scripts/check-package-size.sh              # the gate, on the working tree
#   scripts/check-package-size.sh --committed  # the gate, on the commit checked out
#   scripts/check-package-size.sh --list       # every directory, count, budget, kind
#
# Cohesion is the rule a human applies; this is the mechanical backstop under
# it. Every number lives in scripts/package-size-budgets.txt next to the reason
# it is that number, so a grouping grows by decision rather than by drift.
#
# The metric decisions, each load-bearing:
#
#   FILES, NEVER LINES. A line budget rewards splitting one 600-line file into
#   two 300s, which is not the problem. (File LENGTH is a separate concern —
#   see CLAUDE.md's ~500-line guidance.)
#
#   PER-DIRECTORY, NEVER RECURSIVE. A Swift module is a directory, and a
#   feature subfolder is the sanctioned remedy — counting recursively would
#   make the fix a no-op.
#
#   GIT'S FILES, NEVER `find`. The gate measures the working tree as
#   `git add -A` would commit it: what is committed or staged and what is new,
#   less what is deleted or moved away and not yet staged, a conflicted file
#   once. So a gate run before `git add` sees the commit to come, and what
#   .gitignore excludes never counts: a scratch file in tmp/ or a build's
#   output does not fail the gate. --committed measures the commit checked
#   out instead, which is what a push of the branch sends, so the pre-push
#   hook never refuses a push over a file no pushed commit holds.
#
#   SOURCE AND TESTS. Swift tests live in their own Tests/ and UITests/
#   directories rather than beside their subject, so each test directory is a
#   grouping of its own and answers to a budget like any other: a test target
#   accretes one file per behavior, and a pile of them is the same smell.
#
#   SPIKES AND VENDORED CODE DO NOT COUNT. spikes/ is throwaway research and
#   any ThirdParty/ is copied verbatim at a pinned version. A whole tree can also
#   be marked `exempt` in the budgets file.
#
#   TAB-DELIMITED intermediate output. With a space, a directory name that
#   contains a space re-parses with a count of 0 and silently passes — the one
#   failure mode a gate must never have.
#
# An entry is one of two kinds. A RATCHETED budget is ZERO-HEADROOM IN BOTH
# DIRECTIONS: over the number fails, and so does a budget left sitting ABOVE
# its directory's count, since that is what a forgotten post-split ratchet
# looks like, and it lets a folder quietly regrow everything it just shed. A
# COHESIVE ceiling is for a grouping spelled file-per-concern by design, one
# file per pane or per endpoint or per command, which CLAUDE.md says must not
# be split to chase a number: it fails only past the ceiling, so a new pane is
# not a budget edit, and the ceiling is where the package's shape is looked at
# again. Both are earned by size: an entry at or under the default is refused.

set -euo pipefail

# PACKAGE_SIZE_ROOT and PACKAGE_SIZE_BUDGETS are seams for the test harness, so
# it can point the gate at a temporary repository and budget file. Unset — the
# only way it runs in anger — the gate measures this repository against the
# budgets committed beside it.
repo_root="${PACKAGE_SIZE_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
readonly repo_root
readonly budget_file="${PACKAGE_SIZE_BUDGETS:-${repo_root}/scripts/package-size-budgets.txt}"
readonly history_file="scripts/package-size-budget-history.md"

# The standing decision for any directory not listed in the budgets file: no
# grouping grows past this without a written reason. Deliberately NOT restated
# in the budgets file — a number spelled in two places is the drift this gate
# exists to catch.
: "${DEFAULT_MAX_FILES:=12}"

usage() {
  sed -n '3,8p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
}

mode="gate"
measured="working-tree"
case "${1:-}" in
  "") ;;
  --list) mode="list" ;;
  --committed) measured="committed" ;;
  *)
    usage
    exit 2
    ;;
esac

if ! [[ "${DEFAULT_MAX_FILES}" =~ ^[1-9][0-9]*$ ]]; then
  # A non-numeric value would make awk fall into string comparison below and
  # silently pass everything.
  echo "check-package-size: DEFAULT_MAX_FILES must be a positive integer, got '${DEFAULT_MAX_FILES}'" >&2
  exit 2
fi

if [[ ! -f "${budget_file}" ]]; then
  echo "check-package-size: no budget file at ${budget_file}" >&2
  exit 2
fi

# git_in runs git on the repository measured, printing paths as they are.
git_in() {
  git -C "${repo_root}" -c core.quotePath=false "$@"
}

# working_tree_files prints the files a commit made by `git add -A` would
# hold. comm wants both lists sorted alike, hence the one collation.
working_tree_files() {
  local listed gone
  listed="$(git_in ls-files --cached --others --exclude-standard --deduplicate | LC_ALL=C sort)"
  gone="$(git_in ls-files --deleted --deduplicate | LC_ALL=C sort)"
  LC_ALL=C comm -23 <(printf '%s\n' "${listed}") <(printf '%s\n' "${gone}") | sed '/^$/d'
}

# committed_files prints the files in the commit checked out.
committed_files() {
  git_in ls-tree -r --name-only HEAD
}

if [[ "${measured}" == "committed" ]]; then
  files="$(committed_files)"
else
  files="$(working_tree_files)"
fi
readonly files

counts="$(
  printf '%s\n' "${files}" \
    | awk -F/ '
      !/\.(swift|c|cpp|h)$/ { next }
      /^spikes\// { next }
      /(^|\/)ThirdParty\// { next }
      {
        if (NF == 1) { d = "." } else { d = $1; for (i = 2; i < NF; i++) d = d "/" $i }
        n[d]++
      }
      END { for (d in n) printf "%s\t%d\n", d, n[d] }
    ' | sort
)"

if [[ -z "${counts}" ]]; then
  echo "check-package-size: no source files found under ${repo_root} — not a git checkout?" >&2
  exit 1
fi

printf '%s\n' "${counts}" | awk \
  -v budget_file="${budget_file}" \
  -v history_file="${history_file}" \
  -v default_max="${DEFAULT_MAX_FILES}" \
  -v mode="${mode}" '
  function err(msg) { printf "::error:: %s\n", msg > "/dev/stderr"; fail = 1 }

  # Pass 1: the budget file. An entry is "<dir> <budget>", "<dir> <ceiling>
  # cohesive" or "<dir> exempt", and it MUST carry a # comment on the line
  # directly above it — no blank line between.
  NR == FNR {
    line = $0
    sub(/[ \t]+$/, "", line)
    if (line ~ /^#/) { commented = 1; next }
    if (line == "")  { commented = 0; next }

    if (!commented) {
      err("entry \"" $1 "\" has no reason comment directly above it — say WHY the number is that number, on the line(s) immediately above, no blank line between")
    }
    commented = 0

    if (NF < 2 || NF > 3 || (NF == 3 && $3 != "cohesive")) {
      err("malformed entry (want \"<dir> <budget>\", \"<dir> <ceiling> cohesive\" or \"<dir> exempt\"): " line)
      next
    }
    if ($1 in budget || $1 in exempt) { err("duplicate entry for " $1); next }
    if (NF == 2 && $2 == "exempt") { exempt[$1] = 1; next }
    if ($2 !~ /^[0-9]+$/) { err("budget for " $1 " must be a number or \"exempt\", got \"" $2 "\""); next }
    budget[$1] = $2 + 0
    kind[$1] = (NF == 3) ? "cohesive" : "ratcheted"
    next
  }

  # Pass 2: the measured directories.
  {
    dir = $1
    n = $2 + 0

    for (e in exempt) {
      if (dir == e || index(dir, e "/") == 1) { exempt_used[e] = 1; next }
    }

    declared = (dir in budget)
    max = declared ? budget[dir] : default_max
    cohesive = declared && kind[dir] == "cohesive"
    seen[dir] = 1

    if (mode == "list") {
      if (cohesive) {
        printf "%-46s %4d / %-4d (cohesive, %d to the ceiling)\n", dir, n, max, max - n
      } else {
        printf "%-46s %4d / %-4d (%s)\n", dir, n, max, declared ? "ratcheted" : "default"
      }
      next
    }

    if (n > max) {
      err(dir " holds " n " files, " (cohesive ? "ceiling " : "budget ") max \
          (declared ? " — declared in " budget_file : " — the default"))
      offenders = 1
      next
    }

    if (cohesive && n <= default_max) {
      err(dir " is at " n " files, which is at or under the default " default_max \
          " — delete its cohesive entry; registration is earned by size.")
    }

    # Zero headroom: a ratcheted budget must EQUAL the count it names. Slack is
    # what a forgotten post-split ratchet leaves behind.
    if (declared && !cohesive && n < max) {
      err(dir " is at " n " files but declares a budget of " max " — that is " (max - n) \
          " file(s) of headroom, and ratcheted budgets are zero-headroom by design. Ratchet it to " n \
          " (and append a row to " history_file "), or delete the entry if " n \
          " is at or under the default " default_max " — registration is earned by size.")
    }
  }

  END {
    if (mode == "list") exit 0

    for (d in budget) if (!(d in seen)) {
      err("budget entry \"" d "\" names a directory with no counted files — delete the stale entry, or fix the path")
    }
    for (e in exempt) if (!(e in exempt_used)) {
      err("exempt entry \"" e "\" matched nothing — delete it")
    }

    if (offenders) {
      print "" > "/dev/stderr"
      print "A directory is over its file budget. There are TWO legitimate" > "/dev/stderr"
      print "responses. Pick one, and say which in the PR:" > "/dev/stderr"
      print "" > "/dev/stderr"
      print "  1. SPLIT — the grouping carries more than one reason to change." > "/dev/stderr"
      print "     Swift: pull pure logic into a module of its own that the app or" > "/dev/stderr"
      print "            another module delegates to, or give a feature its own" > "/dev/stderr"
      print "            subfolder (App/Sources/Player/, App/Sources/Import/)." > "/dev/stderr"
      print "     COHESION IS THE TEST, NOT THE NUMBER. A two-file package carved" > "/dev/stderr"
      print "     out to get under the line is a worse outcome than the file that" > "/dev/stderr"
      print "     tripped the gate." > "/dev/stderr"
      print "" > "/dev/stderr"
      print "  2. BUMP — the new file is the same responsibility spelled one" > "/dev/stderr"
      print "     concern wider (another view in an existing feature, another" > "/dev/stderr"
      print "     mix recipe file). Raise the number, a budget or" > "/dev/stderr"
      print "     a cohesive ceiling alike, in:" > "/dev/stderr"
      print "       scripts/package-size-budgets.txt" > "/dev/stderr"
      print "     rewrite the WHY in the comment directly above the entry, and" > "/dev/stderr"
      print "     append a row to:" > "/dev/stderr"
      print "       " history_file > "/dev/stderr"
      print "     \"The gate was in the way\" is not a reason." > "/dev/stderr"
      print "" > "/dev/stderr"
      print "  Not sure which? Run: scripts/check-package-size.sh --list" > "/dev/stderr"
    }

    exit (fail ? 1 : 0)
  }
' "${budget_file}" -
