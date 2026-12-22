#!/usr/bin/env bash
#
# Fail if a journal version on main lost its entry in the record of journal
# versions, or its entry changed other than by a raw value added.
#
# Usage:
#   scripts/check-journal-versions.sh
#
# The record (journal.versions.txt, beside the journal's shape listing) holds
# an entry for each Journal.schemaVersion: its layout's fingerprint and its
# stored enums' raw values. `just journal-shape` appends an entry when the
# version is raised and rewrites the newest, so on a branch the newest follows
# the code: its version hasn't shipped. A version lands when it reaches main,
# and its entry is frozen there, since a store keeps its version's layout and
# its rows the raw values they were written with. So each entry main records
# must be here, with its fingerprint and every raw value main's has; a raw
# value added is harmless, and the entries after main's are the branch's own.
#
# JOURNAL_VERSIONS_BASE names main: origin/main unless set, as CI sets it for
# a pull request (its base) and a push to main (main before it). A base git
# can't read fails; a main with no record passes, having no version to keep.
set -euo pipefail

readonly record="Packages/PracticeKit/Tests/JournalTests/Shape/journal.versions.txt"
# Seams for the test: the repository root and the main to compare with.
root="${JOURNAL_VERSIONS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
readonly root
readonly base="${JOURNAL_VERSIONS_BASE:-origin/main}"

usage() {
  sed -n '3,7p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
}

# entries prints a record's entries a line each, as "fingerprint <version>
# <hash>" and "value <version> <column> <raw value>"; a line it can't read
# prints "unreadable <line number>".
entries() {
  awk '
    /^#/ || NF == 0 { next }
    $1 == "version" && NF == 2 && $2 ~ /^[0-9]+$/ { version = $2; next }
    $1 == "fingerprint" && NF == 2 && version != "" { print "fingerprint", version, $2; next }
    $1 == "enum" && NF >= 3 && $2 ~ /:$/ && version != "" {
      column = substr($2, 1, length($2) - 1)
      values = $0
      sub(/^enum [^ ]+ /, "", values)
      count = split(values, value, /, /)
      for (i = 1; i <= count; i++) print "value", version, column, value[i]
      next
    }
    { print "unreadable", NR }
  '
}

# unreadable fails, naming the first line of a record's entries it couldn't
# read.
#   unreadable <entries> <where>
unreadable() {
  local line
  line="$(awk '$1 == "unreadable" { print $2; exit }' <<<"$1")"
  if [[ -n "${line}" ]]; then
    echo "check-journal-versions: Line ${line} of $2 can't be read." >&2
    exit 2
  fi
}

# changes prints what changed of main's entries (the first file) in this
# record's (the second), main's versions in order, a sentence each.
#   changes <main's entries> <this record's entries>
changes() {
  awk '
    function lost(version, column, values) {
      if (values != "") {
        printf "Journal version %s is on main and a stored enum lost or renamed a raw value ", version
        printf "(%s: %s): raise Journal.schemaVersion, put back the entry main has for %s, ", column, values, version
        print "then run just journal-shape."
      }
    }
    NR == FNR && $1 == "fingerprint" { versions[++count] = $2; main_print[$2] = $3; next }
    NR == FNR && $1 == "value" {
      ++values; value_version[values] = $2; value_column[values] = $3; value_raw[values] = $4
      next
    }
    NR == FNR { next }
    $1 == "fingerprint" { kept_print[$2] = $3 }
    $1 == "value" { kept[$2 SUBSEP $3 SUBSEP $4] = 1 }
    END {
      for (v = 1; v <= count; v++) {
        version = versions[v]
        if (!(version in kept_print)) {
          printf "Journal version %s is on main and its entry is gone: ", version
          printf "put back the entry main has for %s.\n", version
          continue
        }
        if (kept_print[version] != main_print[version]) {
          printf "Journal version %s is on main and its layout changed: raise Journal.schemaVersion, ", version
          printf "put back the entry main has for %s, then run just journal-shape.\n", version
        }
        column = ""
        gone = ""
        for (i = 1; i <= values; i++) {
          if (value_version[i] != version) continue
          if (value_column[i] != column) {
            lost(version, column, gone)
            column = value_column[i]
            gone = ""
          }
          if (!((version SUBSEP column SUBSEP value_raw[i]) in kept)) {
            gone = gone (gone == "" ? "" : ", ") value_raw[i]
          }
        }
        lost(version, column, gone)
      }
    }
  ' "$1" "$2"
}

if (($# > 0)); then
  usage
  exit 2
fi

if ! git -C "${root}" rev-parse --verify --quiet "${base}^{commit}" >/dev/null; then
  echo "check-journal-versions: git can't read ${base}, the main to compare with: fetch it, or name it in JOURNAL_VERSIONS_BASE." >&2
  exit 2
fi
if ! git -C "${root}" cat-file -e "${base}:${record}" 2>/dev/null; then
  echo "check-journal-versions: ${base} records no journal versions yet, so none is on main to keep."
  exit 0
fi
main_entries="$(git -C "${root}" show "${base}:${record}" | entries)"
unreadable "${main_entries}" "${base}:${record}"
count="$(awk '$1 == "fingerprint"' <<<"${main_entries}" | wc -l | tr -d ' ')"
if ((count == 0)); then
  echo "check-journal-versions: ${base} records no journal versions yet, so none is on main to keep."
  exit 0
fi

if [[ -z "$(git -C "${root}" ls-files -- "${record}")" || ! -f "${root}/${record}" ]]; then
  echo "check-journal-versions: ${record} isn't tracked, but ${base} has it: put it back." >&2
  exit 1
fi
here_entries="$(entries <"${root}/${record}")"
unreadable "${here_entries}" "${record}"

found="$(changes <(printf '%s\n' "${main_entries}") <(printf '%s\n' "${here_entries}"))"
if [[ -n "${found}" ]]; then
  while IFS= read -r change; do
    echo "check-journal-versions: ${change}" >&2
  done <<<"${found}"
  echo "  The entries main has: git show ${base}:${record}" >&2
  exit 1
fi
echo "check-journal-versions: Journal versions on ${base} keep their entries: ${count} compared."
