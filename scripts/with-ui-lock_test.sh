#!/usr/bin/env bash
#
# Tests for with-ui-lock.sh, with stand-ins for the screen check and
# caffeinate: a run in turn, a locked screen, one that locks while a run
# waits, a lock or ticket another live run holds (read in another time
# zone too), one left by a process that's gone, a lock folder that is a
# symlink or can't be made, a run stopped while it waits, the lock shared
# by every clone on the Mac, and a person's hold.
#
# Usage:
#   scripts/with-ui-lock_test.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly run="${here}/with-ui-lock.sh"

# shellcheck source=lib/testing.sh
source "${here}/lib/testing.sh"

readonly lock_dir="${workdir}/common"
mkdir -p "${lock_dir}"
# The script with the screen unlocked, no caffeinate, a tenth of a
# second between looks and the lock in its own folder.
readonly poll=0.1
readonly locked_run=(env UI_LOCK_DIR="${lock_dir}" SCREEN_LOCKED=false
  CAFFEINATE="" UI_LOCK_POLL="${poll}" "${run}")
# As long as five of its looks: time for a run that has said it waits
# to keep waiting, or not.
readonly five_looks=0.5

# fresh clears the lock folder between cases.
fresh() {
  rm -rf "${lock_dir:?}"/*
}

# Every case runs within a limit, so a run that waits forever fails its
# case instead of hanging the test.
readonly limit=30

# await_saying <pid> <file> <text> [times] waits until the run <pid> has
# said <text> in <file> [times] times (once if none is given), or has
# ended. A case waits on what a run says, not for a while: the run has
# looked and chosen to wait, however busy the Mac is.
await_saying() {
  local pid="$1" file="$2" text="$3" times="${4:-1}" said=0
  while ((said < times)) && kill -0 "${pid}" 2>/dev/null; do
    sleep 0.05
    said="$(grep -c -- "${text}" "${file}" 2>/dev/null || true)"
    said="${said:-0}"
  done
}

# token_of prints the token a run of the process would hold: its pid and
# when it started, in UTC.
token_of() {
  printf 'pid %s %s' "$1" "$(LC_ALL=C TZ=UTC ps -o lstart= -p "$1")"
}

expect_output pass "a command runs when no one holds the lock" "ran" \
  within "${limit}" "${locked_run[@]}" echo ran
expect_exit 7 "a command that fails exits as it does" \
  within "${limit}" "${locked_run[@]}" bash -c 'exit 7'

# holds_the_lock_while_running fails unless the lock names the run while
# its command runs, and is gone once it ends.
holds_the_lock_while_running() {
  fresh
  "${locked_run[@]}" cat "${lock_dir}/ui-test.lock"
  if [[ -e "${lock_dir}/ui-test.lock" ]]; then
    echo "the lock outlived its run"
    return 99
  fi
}
expect_output pass "the lock is held while the command runs and let go after" \
  "pid " within "${limit}" holds_the_lock_while_running

# refuses_on_locked_screen fails if the command ran or the lock is left.
refuses_on_locked_screen() {
  local status=0
  fresh
  env UI_LOCK_DIR="${lock_dir}" SCREEN_LOCKED=true CAFFEINATE="" \
    "${run}" touch "${workdir}/ran-locked" || status=$?
  if [[ -e "${workdir}/ran-locked" || -e "${lock_dir}/ui-test.lock" ]]; then
    echo "ran, or kept the lock, on a locked screen"
    return 99
  fi
  return "${status}"
}
expect_output 3 "a locked screen runs nothing" "the screen is locked" \
  within "${limit}" refuses_on_locked_screen

# locks_while_waiting holds the lock by a live process, has the screen
# lock while a run waits its turn, lets the lock go, and fails if the run
# ran its command or kept the lock.
locks_while_waiting() {
  local holder answers="${workdir}/screen-answers" said="${workdir}/waiter-said" status=0
  fresh
  rm -f "${workdir}/ran-after-lock" "${answers}" "${said}"
  sleep 30 &
  holder=$!
  printf '%s\nanother run\n' "$(token_of "${holder}")" >"${lock_dir}/ui-test.lock"
  # The screen is unlocked as the run starts, locked once it has waited.
  # shellcheck disable=SC2016 # the stand-in expands it
  printf '#!/usr/bin/env bash\necho >>"%s"\n[[ $(wc -l <"%s") -gt 1 ]]\n' \
    "${answers}" "${answers}" >"${workdir}/screen"
  chmod +x "${workdir}/screen"
  env UI_LOCK_DIR="${lock_dir}" SCREEN_LOCKED="${workdir}/screen" CAFFEINATE="" \
    UI_LOCK_POLL="${poll}" "${run}" touch "${workdir}/ran-after-lock" 2>"${said}" &
  local waiter=$!
  await_saying "${waiter}" "${said}" "waiting for the screen"
  rm -f "${lock_dir}/ui-test.lock"
  kill "${holder}"
  wait "${waiter}" || status=$?
  cat "${said}"
  if [[ -e "${workdir}/ran-after-lock" || -e "${lock_dir}/ui-test.lock" ]]; then
    echo "ran, or kept the lock, once the screen locked"
    return 99
  fi
  return "${status}"
}
expect_output 3 "a screen that locks while a run waits runs nothing" \
  "the screen is locked" within "${limit}" locks_while_waiting

# stopped_while_waiting stops a run waiting its turn, and fails unless it
# exits as TERM asks and leaves no ticket behind.
stopped_while_waiting() {
  local holder waiter said="${workdir}/waiter-said" status=0
  fresh
  sleep 30 &
  holder=$!
  printf '%s\nanother run\n' "$(token_of "${holder}")" >"${lock_dir}/ui-test.lock"
  "${locked_run[@]}" true 2>"${said}" &
  waiter=$!
  await_saying "${waiter}" "${said}" "waiting for the screen"
  kill -TERM "${waiter}"
  wait "${waiter}" || status=$?
  kill "${holder}"
  if [[ -n "$(ls -A "${lock_dir}/ui-test.queue")" ]]; then
    echo "left its ticket: $(ls "${lock_dir}/ui-test.queue")"
    return 99
  fi
  return "${status}"
}
expect_exit 143 "a run stopped while it waits leaves its place in the queue" \
  within "${limit}" stopped_while_waiting

# waits_for <how> [zone] makes another live process hold the lock (<how>
# = lock) or an older place in the queue (<how> = ticket), starts a run,
# in the time zone given if one is, and fails if the run's command starts
# before that process ends, or doesn't after.
waits_for() {
  local how="$1" holder marker="${workdir}/ran-in-turn" said="${workdir}/waiter-said" zone=()
  [[ -z "${2:-}" ]] || zone=(TZ="$2")
  fresh
  rm -f "${marker}" "${said}"
  sleep 30 &
  holder=$!
  if [[ "${how}" == lock ]]; then
    printf '%s\nanother run\n' "$(token_of "${holder}")" >"${lock_dir}/ui-test.lock"
  else
    mkdir -p "${lock_dir}/ui-test.queue"
    printf '%s\nanother run\n' "$(token_of "${holder}")" \
      >"${lock_dir}/ui-test.queue/1-${holder}"
  fi
  env ${zone[@]+"${zone[@]}"} "${locked_run[@]}" touch "${marker}" 2>"${said}" &
  local waiter=$!
  await_saying "${waiter}" "${said}" "with-ui-lock: waiting"
  sleep "${five_looks}"
  if [[ -e "${marker}" ]]; then
    kill "${holder}" "${waiter}" 2>/dev/null || true
    echo "ran while another held the ${how}"
    return 99
  fi
  [[ "${how}" == lock ]] && rm -f "${lock_dir}/ui-test.lock"
  kill "${holder}"
  wait "${holder}" 2>/dev/null || true
  wait "${waiter}"
  [[ -e "${marker}" ]] || {
    echo "never ran after the ${how} was let go"
    return 98
  }
}
expect_exit pass "a run waits while another live run holds the lock" \
  within "${limit}" waits_for lock
# A zone other than the Mac's, as a run with TZ set, or once the Mac's
# zone changes partway through a run, reads the time.
other_zone=Pacific/Auckland
[[ "$(date +%z)" != "$(TZ="${other_zone}" date +%z)" ]] || other_zone=America/New_York
expect_exit pass "a run in another time zone waits while a live run holds the lock" \
  within "${limit}" waits_for lock "${other_zone}"
expect_exit pass "a run waits behind an older live ticket" \
  within "${limit}" waits_for ticket

# says_what_it_waits_for holds the lock, then queues a ticket ahead, while
# a run waits its turn, and prints what the run said.
says_what_it_waits_for() {
  local holder ahead waiter said="${workdir}/said"
  fresh
  sleep 30 &
  holder=$!
  printf '%s\njust ui-tests-in-turn LearnUITests (from 09:00:00)\n' \
    "$(token_of "${holder}")" >"${lock_dir}/ui-test.lock"
  "${locked_run[@]}" true 2>"${said}" &
  waiter=$!
  await_saying "${waiter}" "${said}" "LearnUITests" 2
  sleep 30 &
  ahead=$!
  mkdir -p "${lock_dir}/ui-test.queue"
  printf '%s\na person, from 09:01:00\n' "$(token_of "${ahead}")" \
    >"${lock_dir}/ui-test.queue/1-${ahead}"
  await_saying "${waiter}" "${said}" "waiting behind a run queued first"
  kill "${holder}" "${ahead}"
  wait "${waiter}"
  cat "${said}"
}
expect_output pass "a waiting run says whose run it waits for, every third look" \
  "waiting for the screen: just ui-tests-in-turn LearnUITests (from 09:00:00)" \
  within "${limit}" says_what_it_waits_for
expect_output pass "a waiting run says when a run queued earlier is ahead of it" \
  "waiting behind a run queued first: a person, from 09:01:00" \
  cat "${workdir}/said"
# said_it_again fails unless the run said whose run it waited for more
# than once.
said_it_again() {
  (($(grep -c 'LearnUITests' "${workdir}/said") > 1))
}
expect_exit pass "a waiting run says it again every third look" said_it_again

# takes_over_a_dead_lock leaves a lock naming a process that's gone.
takes_over_a_dead_lock() {
  local gone
  fresh
  true &
  gone=$!
  wait "${gone}"
  printf 'pid %s 1\nan old run\n' "${gone}" >"${lock_dir}/ui-test.lock"
  "${locked_run[@]}" echo ran
}
expect_output pass "a lock left by a process that's gone is taken over" \
  "taking over a lock left by pid" within "${limit}" takes_over_a_dead_lock

# outlives_a_restart <how> leaves a lock (<how> = lock) or an older ticket
# (<how> = ticket) whose pid a live process has since taken, as after a
# restart, and fails unless the run takes its turn anyway.
outlives_a_restart() {
  local how="$1" other stale
  fresh
  sleep 30 &
  other=$!
  stale="pid ${other} Thu Jan  1 00:00:00 2026"
  if [[ "${how}" == lock ]]; then
    printf '%s\nan old run\n' "${stale}" >"${lock_dir}/ui-test.lock"
  else
    mkdir -p "${lock_dir}/ui-test.queue"
    printf '%s\nan old run\n' "${stale}" >"${lock_dir}/ui-test.queue/1-${other}"
  fi
  "${locked_run[@]}" echo ran
  kill "${other}"
}
expect_output pass "a lock whose pid another process took since is taken over" \
  "ran" within "${limit}" outlives_a_restart lock
expect_output pass "a ticket whose pid another process took since is dropped" \
  "ran" within "${limit}" outlives_a_restart ticket

# leaves_a_ticket_being_written puts an empty ticket ahead, as a run
# writing its own would show for a moment, and fails unless a run goes on
# past it without deleting it.
leaves_a_ticket_being_written() {
  fresh
  mkdir -p "${lock_dir}/ui-test.queue"
  : >"${lock_dir}/ui-test.queue/1-1"
  "${locked_run[@]}" echo ran
  [[ -e "${lock_dir}/ui-test.queue/1-1" ]] || {
    echo "deleted a ticket being written"
    return 99
  }
}
expect_output pass "a ticket being written is passed over, never deleted" "ran" \
  within "${limit}" leaves_a_ticket_being_written

# only_first_in_line_takes_over leaves a lock naming a process that's
# gone, with a live run queued ahead of the one it starts. Breaking a dead
# lock while another waiter can take the lock lets both remove it, one of
# them a live run's, so it fails if the run behind touches the dead lock
# before the one ahead leaves, or never runs after.
only_first_in_line_takes_over() {
  local gone ahead waiter marker="${workdir}/ran-behind" said="${workdir}/waiter-said"
  fresh
  rm -f "${marker}" "${said}"
  true &
  gone=$!
  wait "${gone}"
  printf 'pid %s 1\nan old run\n' "${gone}" >"${lock_dir}/ui-test.lock"
  sleep 30 &
  ahead=$!
  mkdir -p "${lock_dir}/ui-test.queue"
  printf '%s\na run ahead\n' "$(token_of "${ahead}")" >"${lock_dir}/ui-test.queue/1-${ahead}"
  "${locked_run[@]}" touch "${marker}" 2>"${said}" &
  waiter=$!
  await_saying "${waiter}" "${said}" "waiting behind a run queued first"
  sleep "${five_looks}"
  if [[ "$(head -1 "${lock_dir}/ui-test.lock" 2>/dev/null)" != "pid ${gone} 1" ]]; then
    kill "${ahead}" "${waiter}" 2>/dev/null || true
    echo "a run behind another broke the dead lock"
    return 99
  fi
  kill "${ahead}"
  wait "${ahead}" 2>/dev/null || true
  wait "${waiter}"
  [[ -e "${marker}" ]] || {
    echo "never ran once first in line"
    return 98
  }
}
expect_exit pass "only the run first in line breaks a dead lock" \
  within "${limit}" only_first_in_line_takes_over

expect_output pass "a run within a run that holds the lock runs at once" "nested" \
  within "${limit}" "${locked_run[@]}" "${run}" echo nested

# leaves_another_runs_lock has the command put another run's token in the
# lock, as a takeover would, and fails if the run's exit removes it.
leaves_another_runs_lock() {
  fresh
  "${locked_run[@]}" bash -c "printf 'pid 1 1\nanother\n' >'${lock_dir}/ui-test.lock'"
  [[ -e "${lock_dir}/ui-test.lock" ]] || {
    echo "removed another run's lock"
    return 99
  }
}
expect_exit pass "a run's exit never removes another run's lock" \
  within "${limit}" leaves_another_runs_lock

# lock_of <dir> prints the lock the status of a run from a folder names,
# with no lock folder set.
lock_of() {
  (cd "$1" && env -u UI_LOCK_DIR "${run}" --status | sed -n 's/.*(the lock: \(.*\))$/\1/p')
}

# shared_by_clones makes two clones of a repository and a worktree of one,
# and fails unless a run from each would use the same lock, the Mac's for
# this user: the screen is the Mac's, not a clone's.
shared_by_clones() {
  local repo="${workdir}/repo" locks
  rm -rf "${repo}" "${workdir}/other-clone" "${workdir}/worktree"
  git init -q "${repo}"
  git -C "${repo}" -c user.name=t -c user.email=t@example.com \
    commit -q --allow-empty -m init
  git clone -q "${repo}" "${workdir}/other-clone"
  git -C "${repo}" worktree add -q "${workdir}/worktree"
  locks="$(
    lock_of "${repo}"
    lock_of "${workdir}/other-clone"
    lock_of "${workdir}/worktree"
  )"
  echo "${locks}"
  [[ "$(sort -u <<<"${locks}")" == "/tmp/practicekit-ui-$(id -u)/ui-test.lock" ]]
}
expect_output pass "every clone and worktree on the Mac shares one lock" \
  "/tmp/practicekit-ui-$(id -u)/ui-test.lock" within "${limit}" shared_by_clones

# holds_for_a_person holds the lock until Return, and fails unless a run
# started meanwhile waited for it.
holds_for_a_person() {
  local marker="${workdir}/ran-after-hold" fifo="${workdir}/return"
  local held="${workdir}/hold-said" said="${workdir}/waiter-said"
  fresh
  rm -f "${marker}" "${fifo}" "${held}" "${said}"
  mkfifo "${fifo}"
  "${locked_run[@]}" --hold <"${fifo}" >"${held}" &
  local holder=$!
  exec 3>"${fifo}"
  await_saying "${holder}" "${held}" "the screen is held from"
  "${locked_run[@]}" touch "${marker}" 2>"${said}" &
  local waiter=$!
  await_saying "${waiter}" "${said}" "waiting for the screen: a person"
  sleep "${five_looks}"
  if [[ -e "${marker}" ]]; then
    exec 3>&-
    echo "a run started during the hold"
    return 99
  fi
  echo >&3
  exec 3>&-
  wait "${holder}"
  wait "${waiter}"
  [[ -e "${marker}" ]] || {
    echo "the run never started after the hold"
    return 98
  }
}
expect_exit pass "a person's hold keeps runs waiting until Return" \
  within "${limit}" holds_for_a_person

# status_of <holder> asks who holds the screen: no one (<holder> = none),
# a live run, or a run that's gone.
status_of() {
  local holder
  fresh
  case "$1" in
    none) ;;
    live)
      sleep 30 &
      holder=$!
      printf '%s\na person, from 09:00:00\n' "$(token_of "${holder}")" \
        >"${lock_dir}/ui-test.lock"
      ;;
    gone) printf 'pid 1 Thu Jan  1 00:00:00 2026\nan old run\n' >"${lock_dir}/ui-test.lock" ;;
    *) return 64 ;;
  esac
  "${locked_run[@]}" --status
}
expect_output pass "the status of a free screen says so" "the screen is free" \
  within "${limit}" status_of none
expect_output 1 "the status of a held screen names who holds it" \
  "the screen is held: a person, from 09:00:00" within "${limit}" status_of live
expect_output pass "the status of a lock left by a run that's gone says it's free" \
  "the screen is free" within "${limit}" status_of gone

# early_return_keeps_the_hold starts a hold while another run holds the
# screen, types Return while the hold waits its turn, and fails unless the
# hold, once it begins, still keeps a run waiting until the next Return.
early_return_keeps_the_hold() {
  local holder hold waiter marker="${workdir}/ran-after-early-return" fifo="${workdir}/early"
  local held="${workdir}/hold-said" said="${workdir}/waiter-said"
  fresh
  rm -f "${marker}" "${fifo}" "${held}" "${said}"
  mkfifo "${fifo}"
  sleep 30 &
  holder=$!
  printf '%s\nanother run\n' "$(token_of "${holder}")" >"${lock_dir}/ui-test.lock"
  "${locked_run[@]}" --hold <"${fifo}" >"${held}" 2>&1 &
  hold=$!
  exec 4>"${fifo}"
  await_saying "${hold}" "${held}" "waiting for the screen: another run"
  echo >&4
  rm -f "${lock_dir}/ui-test.lock"
  kill "${holder}"
  await_saying "${hold}" "${held}" "the screen is held from"
  "${locked_run[@]}" touch "${marker}" 2>"${said}" &
  waiter=$!
  await_saying "${waiter}" "${said}" "waiting for the screen: a person"
  sleep "${five_looks}"
  if [[ -e "${marker}" ]]; then
    exec 4>&-
    echo "a Return typed before the hold began ended it"
    return 99
  fi
  echo >&4
  exec 4>&-
  wait "${hold}"
  wait "${waiter}"
  [[ -e "${marker}" ]] || {
    echo "the run never started after the hold"
    return 98
  }
}
expect_exit pass "a Return typed before a hold begins doesn't end it" \
  within "${limit}" early_return_keeps_the_hold

# in_folder <how> runs with the lock's folder a symlink to a folder (<how>
# = symlink) or in a folder this user can't write in (<how> = unwritable),
# and fails if the command ran.
in_folder() {
  local folder status=0
  rm -rf "${workdir}/real" "${workdir}/linked" "${workdir}/ran-in-folder"
  chmod -R u+w "${workdir}/sealed" 2>/dev/null || true
  rm -rf "${workdir}/sealed"
  case "$1" in
    symlink)
      mkdir -m 700 "${workdir}/real"
      ln -s "${workdir}/real" "${workdir}/linked"
      folder="${workdir}/linked"
      ;;
    unwritable)
      mkdir -m 500 "${workdir}/sealed"
      folder="${workdir}/sealed/lock"
      ;;
    *) return 64 ;;
  esac
  env UI_LOCK_DIR="${folder}" SCREEN_LOCKED=false CAFFEINATE="" UI_LOCK_POLL="${poll}" \
    "${run}" touch "${workdir}/ran-in-folder" || status=$?
  chmod u+w "${workdir}/sealed" 2>/dev/null || true
  if [[ -e "${workdir}/ran-in-folder" ]]; then
    echo "ran with the lock in ${folder}"
    return 99
  fi
  return "${status}"
}
expect_output 1 "a lock folder that is a symlink runs nothing" \
  "isn't this user's own folder" within "${limit}" in_folder symlink
expect_output 1 "a lock folder that can't be made says so, and why" \
  "couldn't make ${workdir}/sealed/lock: Permission denied" \
  within "${limit}" in_folder unwritable

expect_output 2 "no command prints the usage" "Usage:" "${run}"

finish_tests
