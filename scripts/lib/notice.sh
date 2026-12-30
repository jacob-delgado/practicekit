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
# unit separator (US, \037, `$'\037'` in bash), which no field holds: a
# tab, as whitespace, would let `read` run two fields together where one
# is empty. The
# repository readers take the repository's root and read the files git
# would commit (tracked, or new and not ignored), as the gates do. A
# reader that can't read what it reads fails, saying why, as its caller
# (its script's name first), so a caller reads it whole first, where
# `set -e` stops on its failure (`pins="$(resolved_pins "${root}")"`),
# never in a process substitution, whose status bash drops.

# notice_separator is the separator between a reader's fields.
readonly notice_separator=$'\037'

# notice_components prints each component a NOTICE lists, with what its
# lines say of it:
#   name, version, note, license, supplier, source, text
# A component starts at a bulleted line at the margin, "- <name>
# <version> (<note>)", its version and note each optional, and runs on
# over the indented lines below it. Three of those a machine reads:
# "SPDX-License-Identifier: <expression>", "Supplier: <name>" and
# "Source: <URL>". The text is the component's lines joined by spaces,
# so a path wrapped at a space is still whole.
#   notice_components <notice>
notice_components() {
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

# resolved_pins prints each package a Package.resolved of the app's
# packages (Packages/*) pins:
#   resolved file, address (as source_url gives it), version, revision
# It fails on a Package.resolved without a list of pins (.pins), as
# versions 2 and 3 give them, and on a pin with no location, as a
# registry package's is: an older file, one jq can't parse, or such a
# pin would otherwise read as pinning nothing.
#   resolved_pins <root>
resolved_pins() {
  local base="$1" files resolved pins location version revision
  files="$(repository_files "${base}" 'Packages/*/Package.resolved')" || return 1
  while IFS= read -r resolved; do
    [[ -n "${resolved}" ]] || continue
    if ! pins="$(jq -r 'if (.pins | type) == "array" then .pins[] else error("no list of pins") end
      | if (.location // "") == "" then error("\(.identity // "a package") is pinned with no location")
        else [.location, (.state.version // ""), (.state.revision // "")] | join("\u001f") end' \
      "${base}/${resolved}")"; then
      echo "$(basename "$0" .sh): ${resolved} has pins jq can't read: a Package.resolved of version 2 or 3 lists them in .pins, each at its location (a registry package has none)" >&2
      return 1
    fi
    while IFS="${notice_separator}" read -r location version revision; do
      [[ -n "${location}" ]] || continue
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

# model_sources prints each place the packages' sources make a
# ModelAsset, a model the app downloads: the file, and the source's
# address, its string literals joined, or nothing when the source isn't
# string literals alone joined by + (an interpolation, a name), which no
# reader could check. A place is `ModelAsset(`, `ModelAsset.init(` or
# `: ModelAsset = .init(`, line breaks anywhere, and `Self(`, `Self.init(`
# or `: Self = .init(` in a file that declares or extends ModelAsset; its
# source is what follows `source:`, up to `files:`.
#   file, address
#   model_sources <root>
model_sources() {
  local base="$1" files file status=0
  files="$(git -C "${base}" grep --untracked -l -E 'ModelAsset' -- 'Packages/*/Sources/*.swift')" || status=$?
  ((status <= 1)) || return 1
  while IFS= read -r file; do
    [[ -n "${file}" ]] || continue
    awk -v file="${file}" -v US="${notice_separator}" '
      { text = text " " $0 }
      END {
        place = ":[[:space:]]*ModelAsset[[:space:]]*=[[:space:]]*[.]init[(]|ModelAsset[[:space:]]*([.]init)?[(]"
        if (text ~ /(struct|extension)[[:space:]]+ModelAsset[^A-Za-z0-9_.]/) {
          place = place "|:[[:space:]]*Self[[:space:]]*=[[:space:]]*[.]init[(]|Self([.]init)?[(]"
        }
        while (match(text, place)) {
          text = substr(text, RSTART + RLENGTH)
          arguments = text
          if (match(arguments, place)) arguments = substr(arguments, 1, RSTART - 1)
          print file US address(arguments)
        }
      }
      function address(arguments,    from, to, rest, url) {
        from = index(arguments, "source:")
        to = index(arguments, "files:")
        if (from == 0 || to < from) return ""
        rest = substr(arguments, from + 7, to - from - 7)
        url = ""
        while (match(rest, /"[^"]*"/)) {
          if (substr(rest, 1, RSTART - 1) !~ /^[[:space:]+]*$/) return ""
          url = url substr(rest, RSTART + 1, RLENGTH - 2)
          rest = substr(rest, RSTART + RLENGTH)
        }
        if (rest !~ /^[[:space:],]*$/ || url ~ /[\\]/) return ""
        return url
      }
    ' "${base}/${file}" || return 1
  done <<<"${files}"
}

# model_repository prints the repository a model's address is under, its
# host and its first two path parts: https://<host>/<owner>/<name>.
#   model_repository <url>
model_repository() {
  sed -E 's#^(https?://[^/]+/[^/]+/[^/]+).*#\1#' <<<"$1"
}

# model_revision prints the commit a model's address pins, its first
# path part of 40 hexadecimal digits, or nothing.
#   model_revision <url>
model_revision() {
  grep -o -E '/[0-9a-f]{40}(/|$)' <<<"$1" | head -n 1 | tr -d '/' || true
}
