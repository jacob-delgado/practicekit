# shellcheck shell=bash
#
# Readers of what the app ships, for the gates and the release's SBOM: the
# NOTICE's components, the packages Package.resolved pins, the folders of
# vendored code and the models the app downloads. Sourced, never run:
#
#   # shellcheck source=lib/notice.sh
#   source "${here}/lib/notice.sh"
#
# Each reader prints one line a thing, its fields separated by the ASCII
# unit separator (US, \037, `$'\037'` in bash), which no field can hold:
# the NOTICE's reader refuses a control character but a tab, and a JSON
# record's (`record_fields`) one anywhere. A tab, as whitespace, would
# let `read` run two fields together where one is empty. The repository
# readers take the repository's root and read the files git would
# commit (tracked, or new and not ignored), as the gates do. A
# reader that can't read what it reads fails, saying why, as its caller
# (its script's name first), so a caller reads it whole first, where
# `set -e` stops on its failure (`pins="$(resolved_pins "${root}")"`),
# never in a process substitution, whose status bash drops.

# notice_separator is the separator between a reader's fields.
readonly notice_separator=$'\037'

# notice_controls matches a control character but a tab, which the
# NOTICE's reader reads as a space: the separator among them, which in a
# line of the NOTICE would make what follows it the next field.
readonly notice_controls=$'[\001-\010\013-\037\177]'

# notice_components prints each component a NOTICE lists, with what its
# lines say of it:
#   name, version, note, license, supplier, source, text
# A component starts at a bulleted line at the margin, "- <name>
# <version> (<note>)", its version and note each optional, and runs on
# over the indented lines below it. Three of those a machine reads:
# "SPDX-License-Identifier: <expression>", "Supplier: <name>" and
# "Source: <URL>". The text is the component's lines joined by spaces,
# so a path wrapped at a space is still whole. A NOTICE holding a control
# character but a tab is refused, as it could forge a component's fields.
#   notice_components <notice>
notice_components() {
  local control
  if control="$(LC_ALL=C grep -n -m 1 "${notice_controls}" "$1")"; then
    echo "$(basename "$0" .sh): line ${control%%:*} of $1 holds a control character, which could forge a component's fields: remove it" >&2
    return 1
  fi
  awk -v US="${notice_separator}" '
    function flush() {
      if (name != "") {
        print name US version US note US license US supplier US source US text
      }
      name = version = note = license = supplier = source = text = ""
    }
    /^- [^ ]/ {
      flush()
      rest = substr($0, 3)
      if (match(rest, / [0-9(]/)) {
        name = substr(rest, 1, RSTART - 1)
        rest = substr(rest, RSTART + 1)
      } else {
        name = rest
        rest = ""
      }
      if (rest ~ /^[0-9]/) {
        version = rest
        sub(/ .*/, "", version)
        rest = substr(rest, length(version) + 2)
      }
      note = rest
      sub(/^[(]/, "", note)
      sub(/[)]$/, "", note)
      text = $0
      gsub(/\t/, " ", text)
      next
    }
    /^[[:space:]]+[^[:space:]]/ && name != "" {
      line = $0
      sub(/^[[:space:]]+/, "", line)
      gsub(/\t/, " ", line)
      if (line ~ /^SPDX-License-Identifier: /) license = substr(line, 26)
      else if (line ~ /^Supplier: /) supplier = substr(line, 11)
      else if (line ~ /^Source: /) source = substr(line, 9)
      text = text " " line
      next
    }
    /^[^[:space:]]/ { flush() }
    END { flush() }
  ' "$1"
}

# notice_license_paths prints each license text the NOTICE's lines on
# standard input name in the app, Licenses/<folder>/<file>, one a line in
# the order named: nothing when they name none, and a failure when they
# can't be read.
#   notice_license_paths <notice
notice_license_paths() {
  grep -o -E 'Licenses/[A-Za-z0-9._-]+/[A-Za-z0-9_-]+([.][A-Za-z0-9_-]+)*' || (($? == 1))
}

# notice_models prints each model the NOTICE lists, a component whose
# Source is on huggingface.co, where the app's models are published:
#   source, revision
# its revision the one commit, 40 lowercase hexadecimal digits standing
# alone, its lines name, or nothing when they name none or several.
# SeparationTests' ModelNoticeTests holds these to the models the app
# downloads (ModelAsset.all), each at the commit its address pins.
#   notice_models <notice>
notice_models() {
  local listing name source text revisions revision
  listing="$(notice_components "$1")" || return 1
  while IFS="${notice_separator}" read -r name _ _ _ _ source text; do
    [[ -n "${name}" && "${source}" == "https://huggingface.co/"* ]] || continue
    revisions="$(grep -o -E '[0-9A-Za-z]+' <<<"${text}" | grep -x -E '[0-9a-f]{40}' | sort -u)" \
      || (($? == 1)) || return 1
    revision=""
    if [[ -n "${revisions}" && "${revisions}" != *$'\n'* ]]; then
      revision="${revisions}"
    fi
    printf '%s%s%s\n' "${source}" "${notice_separator}" "${revision}"
  done <<<"${listing}"
}

# repository_files lists the files under a repository that git would
# commit: tracked, or new and not ignored.
#   repository_files <root> [pathspec...]
repository_files() {
  local base="$1"
  shift
  git -C "${base}" ls-files --cached --others --exclude-standard --deduplicate -- "$@"
}

# source_url prints a repository's address as NOTICE's Source line gives
# it: without a trailing ".git" or slash.
#   source_url <url>
source_url() {
  local url="${1%/}"
  echo "${url%.git}"
}

# record_fields prints a record's fields joined by the unit separator,
# from the record as jq -c gives it: a JSON array of strings, on one
# line. It fails on anything else, and on a field holding a control
# character, a line break or the separator itself among them, which
# would split the record or move its fields. Each record a reader takes
# from jq goes through it, one line at a time, so no value can forge one.
#   record_fields <record>
record_fields() {
  jq -r 'if type == "array" and all(.[]; type == "string" and (test("[[:cntrl:]]") | not))
    then join("\u001f") else error("not a record of plain strings") end' <<<"$1" 2>/dev/null
}

# resolved_pins prints each package a Package.resolved of the app's
# packages (Packages/*) pins:
#   resolved file, address (as source_url gives it), version, revision
# It fails on a Package.resolved that isn't of version 2 or 3, with its
# list of pins (.pins), and on a pin with no location, as a registry
# package's is: an older file (SwiftPM reads one by its version, so a
# .pins beside version 1's own would be a decoy), one jq can't parse,
# or such a pin would otherwise read as pinning nothing; and on a pin
# whose location, version or revision holds a control character.
#   resolved_pins <root>
resolved_pins() {
  local base="$1" files resolved pins pin fields location version revision
  files="$(repository_files "${base}" 'Packages/*/Package.resolved')" || return 1
  while IFS= read -r resolved; do
    [[ -n "${resolved}" ]] || continue
    if ! pins="$(jq -r 'if (.version | IN(2, 3)) and (.pins | type) == "array" then .pins[] else error("no list of pins") end
      | if (.location // "") == "" then error("\(.identity // "a package") is pinned with no location")
        else [.location, (.state.version // ""), (.state.revision // "")] | tojson end' \
      "${base}/${resolved}")"; then
      echo "$(basename "$0" .sh): ${resolved} has pins jq can't read: a Package.resolved of version 2 or 3 lists them in .pins, each at its location (a registry package has none)" >&2
      return 1
    fi
    while IFS= read -r pin; do
      [[ -n "${pin}" ]] || continue
      if ! fields="$(record_fields "${pin}")"; then
        echo "$(basename "$0" .sh): ${resolved} has a pin whose location, version or revision holds a control character: ${pin}" >&2
        return 1
      fi
      IFS="${notice_separator}" read -r location version revision <<<"${fields}"
      printf '%s\037%s\037%s\037%s\n' "${resolved}" "$(source_url "${location}")" "${version}" "${revision}"
    done <<<"${pins}"
  done <<<"${files}"
}

# vendored_folders prints each folder of vendored code in the app's
# packages: a folder in a ThirdParty/ of Packages/*, but licenses/, which
# holds the license texts of package dependencies.
#   vendored_folders <root>
vendored_folders() {
  repository_files "$1" 'Packages/*/ThirdParty/*/*' \
    | awk -F/ 'NF > 4 && $4 != "licenses" { print $1 "/" $2 "/" $3 "/" $4 }' | sort -u
}
