#!/usr/bin/env bash
#
# Fail when a tracked file holds a personal detail.
#
# Usage:
#   scripts/check-privacy.sh
#
# The repository is public, and the tools write personal details on their
# own: a path into someone's home folder in a log or a build setting, the
# team signing picks, the organization a new project asks for, the
# "Created by <full name> on <date>." Xcode's file templates write, a
# signing certificate's full name, and each person's own Xcode state, in a
# folder named for their account.
# A path counts as well with JSON's escaped slashes, a backslash before each,
# as JSONEncoder writes it unless told otherwise. The test fixtures' made-up
# homes, /Users/me, /Users/sam and /Users/someone, may stay. It reads the
# files git tracks in the repository it runs in as they are staged, what the
# next commit holds: a scratch file under tmp/ never counts, and an edit not
# yet staged counts once it is. A property list is read as plutil prints
# it, so a binary one is read too, and a key and its value on two lines are
# read as one.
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
scratch="$(mktemp -d)"
readonly scratch
trap 'rm -rf "${scratch}"' EXIT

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

# check_home reports a home folder's path unless it is a made-up home,
# which matches as a whole name: a longer one is someone else's.
#   check_home <where> <home>
check_home() {
  local home="${2//\\/}"
  case "${home}" in
    /Users/me | /Users/sam | /Users/someone) ;;
    *)
      echo "$1: a home folder's path (${home}): write ~, or a made-up home" >&2
      found=$((found + 1))
      ;;
  esac
}

homes="$(matches -o -E '\\?/Users\\?/[A-Za-z0-9._-]+')"
readonly homes
if [[ -n "${homes}" ]]; then
  while IFS=: read -r path line home; do
    check_home "${path}:${line}" "${home}"
  done <<<"${homes}"
fi

# The setting, also for one configuration or SDK, and the team a target's
# signing names: legacy-team-id in Xcode's JSON project, DevelopmentTeam in
# a property-list project's target attributes. A team ID is ten capitals
# and digits, so prose naming the keys is no value.
report "a development team: DEVELOPMENT_TEAM stays empty" \
  -E '(DEVELOPMENT_TEAM(\[[^]]*\])*|legacy-team-id|DevelopmentTeam)"?[[:space:]]*[:=][[:space:]]*"?[A-Z0-9]{10}([^A-Za-z0-9]|$)'
# In the project's own files only: prose naming the setting is no value.
# The JSON project's key is "organization", the property list's
# ORGANIZATIONNAME.
report "an organization's name: the project names none" \
  -E '(ORGANIZATIONNAME|ORGANIZATION_NAME|organizationName|organization)"?[[:space:]]*[:=][[:space:]]*"?[^"[:space:];]' \
  -- '*.xcproj' '*.pbxproj' '*.xcconfig'
# Xcode's templates write "Created by <full name> on <date>." in whatever
# comment the file takes: //, #, ;, or a line of its own inside an XML or
# block comment.
report "a file header naming who created it: leave the header out" \
  -E -e '^[[:space:]]*//[[:space:]]*Created by ' \
  -e '^[[:space:]]*(#|;)?[[:space:]]*Created by .+ on [^[:space:]]+\.$'
# "Apple Development: <name> (<team>)"; the kind alone, or -, names no one,
# whatever follows it.
report "a signing certificate's full name: give its kind alone, or -" \
  -E 'CODE_SIGN_IDENTITY(\[[^]]*\])*"?[[:space:]]*[:=][[:space:]]*"?[^"]*: [^"]*\([A-Z0-9]{10}\)'

# check_property_list reports a team, an organization or a home folder in a
# property list as plutil prints it: "key" => "value". A home in one git
# grep reads was reported above.
#   check_property_list <path>
check_property_list() {
  local path="$1" printed home
  git show ":${path}" >"${scratch}/plist"
  if ! printed="$(plutil -p "${scratch}/plist" 2>/dev/null)"; then
    echo "${path}: plutil can't read it as a property list, so it wasn't checked" >&2
    found=$((found + 1))
    return 0
  fi
  if grep -q -E '"(DEVELOPMENT_TEAM|DevelopmentTeam|teamID)" => "[A-Z0-9]{10}"' <<<"${printed}"; then
    echo "${path}: a development team: DEVELOPMENT_TEAM stays empty" >&2
    found=$((found + 1))
  fi
  if grep -q -E '"(ORGANIZATIONNAME|organizationName)" => "[^"]' <<<"${printed}"; then
    echo "${path}: an organization's name: the project names none" >&2
    found=$((found + 1))
  fi
  [[ "$(head -c 6 "${scratch}/plist")" == bplist ]] || return 0
  while IFS= read -r home; do
    check_home "${path}" "${home}"
  done < <(grep -o -E '/Users/[A-Za-z0-9._-]+' <<<"${printed}" || true)
}

while IFS= read -r -d '' path; do
  case "${path}" in
    xcuserdata/* | */xcuserdata/*)
      echo "${path}: a person's own Xcode state, in a folder named for their account: xcuserdata/ stays out" >&2
      found=$((found + 1))
      ;;
    *.plist) check_property_list "${path}" ;;
    *) ;;
  esac
done < <(git ls-files --cached -z)

if ((found > 0)); then
  echo "check-privacy: ${found} personal detail(s) in tracked files; the repository is public" >&2
  exit 1
fi
echo "check-privacy: no personal details in ${tracked} tracked files"
