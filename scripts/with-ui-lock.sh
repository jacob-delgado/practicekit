#!/usr/bin/env bash
#
# Runs a command that takes over the Mac's screen, a UI test run, once no
# other such run on this Mac holds it. UI tests drive the one screen and
# keyboard focus, so two runs at once fail each other. The lock is the
# Mac's, not a clone's: it lives in /tmp/practicekit-ui-<user id>, which
# every clone and worktree shares and a restart clears.
#
# Usage:
#   scripts/with-ui-lock.sh <command> [argument...]
#     runs the command in its turn; exits as it does, 3 on a locked screen
#   scripts/with-ui-lock.sh --hold
#     holds the screen for a person, until Return or 45 minutes
#   scripts/with-ui-lock.sh --status
#     says who holds the screen; exits 0 when no one does, 1 when a run does
#
# First come, first served: each waiter files a ticket, <epoch>-<pid>, in
# ui-test.queue, and only the oldest live one may take ui-test.lock, so
# runs back to back can't shut out one that queued earlier. A ticket's
# first line, and the lock's, is its run's token: its pid and when that
# process started, so a pid another process takes after a restart doesn't
# pass for the run. The exit trap removes the lock only while it holds
# this run's token, which the command finds in UI_LOCK_TOKEN: a run it
# starts in turn goes at once. A lock or ticket whose process is gone is
# taken over, the lock only by the run first in line. A waiting run says
# what it waits for when that changes, and again every third look (a
# minute).
#
# A locked screen fails every UI test ("Failed to activate"), so nothing
# runs then. The command runs under caffeinate, so the Mac doesn't sleep
# or lock the screen partway.
#
# Seams: UI_LOCK_DIR replaces the folder the lock and queue live in;
# SCREEN_LOCKED replaces the screen check (a command that exits 0 when
# the screen is locked); CAFFEINATE replaces `caffeinate -dimsu`, empty
# for none; UI_LOCK_POLL replaces the 20 seconds between looks.
set -euo pipefail

usage() {
  sed -n '/^# Usage:/,/^#$/{/^#$/d;s/^# \{0,1\}//;p;}' "$0" >&2
  exit 2
}

(($# >= 1)) || usage

lock_dir="${UI_LOCK_DIR:-/tmp/practicekit-ui-$(id -u)}"
readonly lock_dir
readonly lock="${lock_dir}/ui-test.lock" queue="${lock_dir}/ui-test.queue"
readonly poll="${UI_LOCK_POLL:-20}"
readonly hold_seconds=2700
# process_start prints when a process started, or nothing once it's gone:
# in UTC, as ps prints it in the reader's zone, and a run reading another's
# token may have TZ set, or the Mac may change zone while it waits.
#   process_start <pid>
process_start() {
  LC_ALL=C TZ=UTC ps -o lstart= -p "$1" 2>/dev/null || true
}

token="pid $$ $(process_start $$)"
readonly token
ticket=""
ahead=""

# screen_locked exits 0 when the screen is locked.
screen_locked() {
  if [[ -n "${SCREEN_LOCKED:-}" ]]; then
    "${SCREEN_LOCKED}"
    return
  fi
  ioreg -n Root -d1 -a | plutil -extract IOConsoleUsers xml1 -o - - \
    | grep -q CGSSessionScreenIsLocked
}

# release drops this run's ticket, and the lock while it holds this run's
# token.
# shellcheck disable=SC2329 # the traps call it
release() {
  [[ -z "${ticket}" ]] || rm -f "${queue}/${ticket}" "${queue}/.${ticket}"
  if [[ -e "${lock}" ]] && [[ "$(head -1 "${lock}")" == "${token}" ]]; then
    rm -f "${lock}"
  fi
}

# holder_alive exits 0 while the run a token names goes on: its pid is a
# process that started when the token says.
#   holder_alive <token>
holder_alive() {
  local rest="${1#pid }" pid start
  [[ "$1" == "pid "* ]] || return 1
  pid="${rest%% *}"
  start="${rest#* }"
  [[ -n "${start}" && "$(process_start "${pid}")" == "${start}" ]]
}

# first_in_queue exits 0 when this run's ticket is the oldest live one,
# dropping the tickets of runs that are gone. An empty ticket is passed
# over, not dropped: a run that wrote one some other way may be writing
# it. When another is older, it leaves that run's label in ${ahead}.
first_in_queue() {
  local entry holder tickets=()
  shopt -s nullglob
  tickets=("${queue}"/*)
  shopt -u nullglob
  # shellcheck disable=SC2310 # holder_alive only returns a status
  while read -r entry; do
    [[ -n "${entry}" ]] || continue
    holder="$(head -1 "${queue}/${entry}" 2>/dev/null || true)"
    [[ -n "${holder}" ]] || continue
    if holder_alive "${holder}"; then
      ahead="$(sed -n 2p "${queue}/${entry}" 2>/dev/null || true)"
      [[ "${entry}" == "${ticket}" ]]
      return
    fi
    rm -f "${queue}/${entry}"
  done < <(printf '%s\n' ${tickets[@]+"${tickets[@]##*/}"} | sort -t- -k1,1n -k2,2n)
  return 0
}

# break_dead_lock takes a lock whose holder is gone out of the way. It
# moves the lock aside, atomically, and deletes it only if it still names
# that holder; a lock that changed hands meanwhile goes back.
#   break_dead_lock <the dead holder's token>
break_dead_lock() {
  local dead="$1" aside="${lock}.stale.$$"
  mv "${lock}" "${aside}" 2>/dev/null || return 0
  if [[ "$(head -1 "${aside}")" == "${dead}" ]]; then
    echo "with-ui-lock: taking over a lock left by pid $(awk '{print $2}' <<<"${dead}"), which is gone" >&2
    rm -f "${aside}"
  else
    mv -n "${aside}" "${lock}" || true
  fi
}

# take_lock waits its turn, then creates the lock atomically (noclobber
# opens it O_EXCL), so two runs can never both hold it. Only the run first
# in line may break a lock whose holder is gone: were any waiter to, one
# could remove the lock another had just taken.
#   take_lock <label>
take_lock() {
  local label="$1" holder waiting_for said="" looks=0 made
  # Made by whichever run comes first; another may make it at once.
  if ! made="$(mkdir -m 700 "${lock_dir}" 2>&1)" && [[ ! -d "${lock_dir}" ]]; then
    echo "with-ui-lock: couldn't make ${lock_dir}: ${made##*: }; set UI_LOCK_DIR to a folder this user can write in" >&2
    exit 1
  fi
  # Another user's folder of the same name would let them hold this
  # user's runs, or read their labels.
  if [[ ! -O "${lock_dir}" || -L "${lock_dir}" ]]; then
    echo "with-ui-lock: ${lock_dir} isn't this user's own folder; remove it, or set UI_LOCK_DIR" >&2
    exit 1
  fi
  mkdir -p "${queue}"
  ticket="$(date +%s)-$$"
  trap release EXIT
  trap 'release; exit 130' INT
  trap 'release; exit 143' TERM
  trap 'release; exit 129' HUP
  # Written aside and moved in whole, so no run reads it half written.
  printf '%s\n%s\n' "${token}" "${label}" >"${queue}/.${ticket}"
  mv "${queue}/.${ticket}" "${queue}/${ticket}"
  # shellcheck disable=SC2310 # first_in_queue and holder_alive only return a status
  while :; do
    if first_in_queue; then
      if (
        set -o noclobber
        printf '%s\n%s\n' "${token}" "${label}" >"${lock}"
      ) 2>/dev/null; then
        rm -f "${queue}/${ticket}"
        ticket=""
        return 0
      fi
      holder="$(head -1 "${lock}" 2>/dev/null || true)"
      if [[ -n "${holder}" ]] && ! holder_alive "${holder}"; then
        break_dead_lock "${holder}"
        continue
      fi
      waiting_for="waiting for the screen: $(sed -n 2p "${lock}" 2>/dev/null || true)"
    else
      waiting_for="waiting behind a run queued first: ${ahead}"
    fi
    if [[ "${waiting_for}" != "${said}" ]] || ((looks % 3 == 0)); then
      echo "with-ui-lock: ${waiting_for}" >&2
      said="${waiting_for}"
    fi
    looks=$((looks + 1))
    sleep "${poll}"
  done
}

# say_status says who holds the screen, and exits 1 while a run does.
say_status() {
  local holder
  holder="$(head -1 "${lock}" 2>/dev/null || true)"
  # shellcheck disable=SC2310 # holder_alive only returns a status
  if [[ -n "${holder}" ]] && holder_alive "${holder}"; then
    echo "with-ui-lock: the screen is held: $(sed -n 2p "${lock}") (the lock: ${lock})"
    exit 1
  fi
  echo "with-ui-lock: the screen is free (the lock: ${lock})"
  exit 0
}

[[ "$1" != --status ]] || say_status

# A command the lock's holder runs already has the screen, so a run it
# starts in turn (a recipe calling another) goes at once: waiting would
# wait on itself.
# shellcheck disable=SC2310 # holder_alive only returns a status
if [[ "$1" != --hold && -n "${UI_LOCK_TOKEN:-}" ]] \
  && [[ "$(head -1 "${lock}" 2>/dev/null || true)" == "${UI_LOCK_TOKEN}" ]] \
  && holder_alive "${UI_LOCK_TOKEN}"; then
  exec "$@"
fi

if [[ "$1" == --hold ]]; then
  take_lock "a person, from $(date +%T)"
  # A Return typed while the hold waited its turn asked for nothing yet.
  while read -r -t 1 _; do :; done
  echo "with-ui-lock: the screen is held from $(date +%T); press Return to let UI runs go on"
  read -r -t "${hold_seconds}" _ || true
  echo "with-ui-lock: released at $(date +%T)"
  exit 0
fi

# locked_screen_refuses exits when the screen is locked.
locked_screen_refuses() {
  # shellcheck disable=SC2310 # screen_locked only returns a status
  if screen_locked; then
    echo "with-ui-lock: the screen is locked, so UI tests can't run; unlock it and run again" >&2
    exit 3
  fi
}

locked_screen_refuses
take_lock "$* (from $(date +%T))"
# The screen may have locked while the run waited its turn.
locked_screen_refuses
export UI_LOCK_TOKEN="${token}"
caffeinate=()
read -r -a caffeinate <<<"${CAFFEINATE-caffeinate -dimsu}"
status=0
${caffeinate[@]+"${caffeinate[@]}"} "$@" || status=$?
exit "${status}"
