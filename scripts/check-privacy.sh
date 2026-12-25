#!/usr/bin/env bash
#
# Fail when a tracked file holds a personal detail.
#
# Usage:
#   scripts/check-privacy.sh
#
# The repository is public, and the tools write personal details on their
# own: a path into someone's home folder in a log or a build setting, the
# team signing picks, the organization a new project asks for, and the
# "Created by <full name> on <date>" atop every file Xcode's templates make.
# A path counts as well with JSON's escaped slashes, a backslash before each,
# as JSONEncoder writes it unless told otherwise. The test fixtures' made-up
# homes, /Users/me, /Users/sam and /Users/someone, may stay. It reads the
# files git tracks in the repository it runs in as they are staged, what the
# next commit holds: a scratch file under tmp/ never counts, and an edit not
# yet staged counts once it is.
set -euo pipefail

usage() {
  sed -n '5,6p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
}

if (($# != 0)); then
  usage
  exit 2
fi

if ! root="$(git rev-parse --show-toplevel 2>/dev/null)"; then
  echo "check-privacy: not in a git repository, so nothing was checked" >&2
  exit 1
fi
cd "${root}"

tracked="$(git ls-files | wc -l | tr -d ' ')"
readonly tracked
if ((tracked == 0)); then
  echo "check-privacy: git tracks no files here, so nothing was checked" >&2
  exit 1
fi

found=0

# matches prints git grep's path:line:text for each staged line that
# matches, and nothing when none does; any other failure of git's stops the
# gate.
#   matches <git grep argument...>
matches() {
  local status=0
  git grep --cached -n -I "$@" || status=$?
  if ((status > 1)); then
    echo "check-privacy: git grep failed (${status})" >&2
    exit 1
  fi
}

# report prints each match, path and line, with what it holds, and counts it.
#   report <what> <git grep argument...>
report() {
  local what="$1" lines path line rest
  shift
  lines="$(matches "$@")"
  [[ -n "${lines}" ]] || return 0
  while IFS=: read -r path line rest; do
    echo "${path}:${line}: ${what}" >&2
    found=$((found + 1))
  done <<<"${lines}"
}

# A made-up home matches as a whole name: a longer one is someone else's.
homes="$(matches -o -E '\\?/Users\\?/[A-Za-z0-9._-]+')"
readonly homes
if [[ -n "${homes}" ]]; then
  while IFS=: read -r path line home; do
    home="${home//\\/}"
    case "${home}" in
      /Users/me | /Users/sam | /Users/someone) ;;
      *)
        echo "${path}:${line}: a home folder's path (${home}): write ~, or a made-up home" >&2
        found=$((found + 1))
        ;;
    esac
  done <<<"${homes}"
fi

# The setting, also for one configuration or SDK, and the team a target's
# signing names in Xcode's JSON project.
report "a development team: DEVELOPMENT_TEAM stays empty" \
  -E '(DEVELOPMENT_TEAM(\[[^]]*\])*|legacy-team-id)"?[[:space:]]*[:=][[:space:]]*"?[A-Za-z0-9]'
# In the project's own files only: prose naming the setting is no value.
# The JSON project's key is "organization", the property list's
# ORGANIZATIONNAME.
report "an organization's name: the project names none" \
  -E '(ORGANIZATIONNAME|ORGANIZATION_NAME|organizationName|organization)"?[[:space:]]*[:=][[:space:]]*"?[^"[:space:];]' \
  -- '*.xcproj' '*.pbxproj' '*.xcconfig'
report "a file header naming who created it: leave the header out" \
  -E '^[[:space:]]*//[[:space:]]*Created by '

if ((found > 0)); then
  echo "check-privacy: ${found} personal detail(s) in tracked files; the repository is public" >&2
  exit 1
fi
echo "check-privacy: no personal details in ${tracked} tracked files"
