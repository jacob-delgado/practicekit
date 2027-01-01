#!/usr/bin/env bash
#
# Tests for with-ui-lock.sh, with stand-ins for the screen check and
# caffeinate: a run in turn, a locked screen, a lock or ticket another
# live run holds, one left by a process that's gone, the lock shared by a
# clone's worktrees, and a person's hold.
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
# The script with the screen unlocked, no caffeinate, a one-second poll
# and the lock in its own folder.
readonly locked_run=(env UI_LOCK_DIR="${lock_dir}" SCREEN_LOCKED=false
  CAFFEINATE="" UI_LOCK_POLL=1 "${run}")

# fresh clears the lock folder between cases.
fresh() {
  rm -rf "${lock_dir:?}"/*
}

expect_output pass "a command runs when no one holds the lock" "ran" \
  "${locked_run[@]}" echo ran
expect_exit 7 "a command that fails exits as it does" \
  "${locked_run[@]}" bash -c 'exit 7'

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
  "pid " holds_the_lock_while_running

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
  refuses_on_locked_screen

# waits_for <how> makes another live process hold the lock (<how> = lock)
# or an older place in the queue (<how> = ticket), starts a run, and fails
# if the run's command starts before that process ends, or doesn't after.
waits_for() {
  local how="$1" holder marker="${workdir}/ran-in-turn"
  fresh
  rm -f "${marker}"
  sleep 30 &
  holder=$!
  if [[ "${how}" == lock ]]; then
    printf 'pid %s 1\nanother run\n' "${holder}" >"${lock_dir}/ui-test.lock"
  else
    mkdir -p "${lock_dir}/ui-test.queue"
    echo "another run" >"${lock_dir}/ui-test.queue/1-${holder}"
  fi
  "${locked_run[@]}" touch "${marker}" &
  local waiter=$!
  sleep 3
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
expect_exit pass "a run waits while another live run holds the lock" waits_for lock
expect_exit pass "a run waits behind an older live ticket" waits_for ticket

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
  "taking over a lock left by pid" takes_over_a_dead_lock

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
expect_exit pass "a run's exit never removes another run's lock" leaves_another_runs_lock

# shared_by_worktrees runs from a worktree of a repository, with no lock
# folder named, and prints where its lock was: the repository's own git
# folder, which every worktree shares.
shared_by_worktrees() {
  local repo="${workdir}/repo"
  rm -rf "${repo}" "${workdir}/worktree"
  git init -q "${repo}"
  git -C "${repo}" -c user.name=t -c user.email=t@example.com \
    commit -q --allow-empty -m init
  git -C "${repo}" worktree add -q "${workdir}/worktree"
  cd "${workdir}/worktree"
  env SCREEN_LOCKED=false CAFFEINATE="" "${run}" \
    bash -c "ls '${repo}/.git/ui-test.lock' && echo shared"
}
expect_output pass "every worktree of a clone shares one lock" "shared" \
  shared_by_worktrees

# holds_for_a_person holds the lock until Return, and fails unless a run
# started meanwhile waited for it.
holds_for_a_person() {
  local marker="${workdir}/ran-after-hold" fifo="${workdir}/return"
  fresh
  rm -f "${marker}" "${fifo}"
  mkfifo "${fifo}"
  "${locked_run[@]}" --hold <"${fifo}" &
  local holder=$!
  exec 3>"${fifo}"
  sleep 2
  "${locked_run[@]}" touch "${marker}" &
  local waiter=$!
  sleep 3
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
expect_exit pass "a person's hold keeps runs waiting until Return" holds_for_a_person

expect_output 2 "no command prints the usage" "Usage:" "${run}"

finish_tests
