#!/usr/bin/env bash
# Push the vX.Y.Z tag for a merged release-please PR, then fire release.yml.
#
# Usage:
#   push-release-tag.sh decide   write version=vX.Y.Z to GITHUB_OUTPUT for a
#                                release commit, and version= for any other
#   push-release-tag.sh          tag the head commit, if it is a release
#
# Runs from .github/workflows/release-please.yml on every push to main: first as
# decide, whose answer the workflow reads to choose whether to provision, gate
# and tag, then, for a release commit, as the tag step. The subject rule below is
# the one statement of what a release commit looks like.
#
# Why this exists at all: release-please is configured with
# `skip-github-release: true`, because GitHub treats a PUBLISHED release as
# immutable for asset uploads — if release-please creates and publishes the
# release, the build workflow cannot attach binaries to it afterwards. Skipping
# release creation fixes that, but release-please bundles TAG creation with
# release creation, so both get skipped and no tag ever appears. This script is
# the missing half: it tags the merge commit, and release.yml creates the release
# with its assets in one atomic call.
#
# It also calls `gh workflow run` explicitly rather than relying on the tag push
# to trigger release.yml. A ref pushed with GITHUB_TOKEN is authored by
# github-actions[bot], and GitHub's anti-loop guard suppresses workflow triggers
# from that identity — so `push: tags` would never fire. The workflow_dispatch
# path has no such guard, which is what lets this work without a maintainer PAT.
#
# What makes a commit a release: a subject is one line that anybody can write, so
# it only opens the question. The version it names has to be the one the
# manifest holds at that commit, and the commit has to come from the pull request
# release-please itself labeled as a pending release. Anything less stops here,
# failing the job where a maintainer will see it, because a published release
# cannot be taken back.
#
# Environment:
#   HEAD_COMMIT_MSG  the pushed commit's message, passed as an env var rather
#                    than interpolated into the workflow's run: line, because its
#                    content is attacker-influenceable.
#   GITHUB_OUTPUT    the file the decide step appends its answer to.
#   GH_TOKEN         needs actions:write (workflow run) and pull-requests:write
#                    (label flip); only the tag step reads it.
#   GITHUB_ACTIONS   true on a runner. It runs only there: on a Mac, tagging and
#                    dispatching a release would be a person's or an agent's
#                    slip, as a release is the maintainer's, through the release
#                    pull request, and a failed tag job is re-run in Actions.
set -euo pipefail

if [[ "${GITHUB_ACTIONS:-}" != true ]]; then
  echo "push-release-tag.sh runs only in GitHub Actions (release-please.yml); a release goes out through the release pull request." >&2
  exit 1
fi

readonly manifest=".release-please-manifest.json"
readonly pending_label="autorelease: pending"
readonly head_commit_msg="${HEAD_COMMIT_MSG:?HEAD_COMMIT_MSG is required}"

subject="$(printf '%s\n' "${head_commit_msg}" | head -n1)"

# release-please's merge commit subject, e.g. "chore(main): release 1.4.0": a
# version and nothing after it, so nothing but a version can become a tag name.
version="$(printf '%s\n' "${subject}" \
  | sed -n -E 's/^chore\(main\): release ([0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?)$/\1/p')"

case "${1:-}" in
  decide)
    printf 'version=%s\n' "${version:+v${version}}" >>"${GITHUB_OUTPUT:?GITHUB_OUTPUT is required}"
    exit 0
    ;;
  "") ;;
  *)
    echo "Unknown step '$1'; the only one is decide." >&2
    exit 2
    ;;
esac

if [[ -z "${version}" ]]; then
  echo "Not a release-please release commit; nothing to tag."
  echo "  subject: ${subject}"
  exit 0
fi

readonly tag="v${version}"
head="$(git rev-parse HEAD)"
readonly head

# The commit the tag names on the origin, through an annotated tag to its
# commit, or nothing when there is no such tag. A v* tag can't be moved or
# deleted (the "release tags" ruleset), so one already there decides what
# this run can do.
tagged="$(git ls-remote --tags origin "refs/tags/${tag}" "refs/tags/${tag}^{}" \
  | awk -v ref="refs/tags/${tag}" '$2 == ref "^{}" { peeled = $1 } $2 == ref { plain = $1 }
      END { print (peeled != "" ? peeled : plain) }')"
readonly tagged

if [[ -n "${tagged}" ]]; then
  if [[ "${tagged}" != "${head}" ]]; then
    echo "Tag ${tag} is taken: it names ${tagged}, not this release commit, ${head}. A v* tag can't be moved or deleted, so ${version} can't be released. Ship the next version instead: put a 'Release-As: <next version>' footer on a commit to main, and say in its body why ${tag} was skipped." >&2
    exit 1
  fi
  # A draft isn't published: gh makes a release with assets a draft and
  # publishes it once they're uploaded, so a failed upload leaves one.
  published="$(gh api --paginate "repos/{owner}/{repo}/releases?per_page=100" \
    --jq ".[] | select(.tag_name == \"${tag}\" and (.draft | not)) | .tag_name")"
  if [[ -n "${published}" ]]; then
    echo "Tag ${tag} and its release are published; nothing to do."
    exit 0
  fi
  running="$(gh api "repos/{owner}/{repo}/actions/workflows/release.yml/runs?branch=${tag}&per_page=100" \
    --jq '[.workflow_runs[] | select(.status != "completed")] | length')"
  if ((running > 0)); then
    echo "release.yml is running for ${tag}; nothing to do."
    exit 0
  fi
  # A run that pushed the tag and then failed to dispatch, or a release
  # run that failed: the tag can't go, so the release goes on from it.
  echo "Tag ${tag} names this commit, but nothing released it; releasing it as a fresh run would."
fi

released="$(sed -n -E 's/.*"\."[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' "${manifest}")"

if [[ "${released}" != "${version}" ]]; then
  echo "The subject names ${version} and ${manifest} holds '${released}'; not tagging." >&2
  exit 1
fi

# The pull requests a commit on main came from, rebased or not, narrowed to the
# one release-please labeled.
pr_number="$(gh api "repos/{owner}/{repo}/commits/$(git rev-parse HEAD)/pulls" \
  --jq "[.[] | select(.merged_at != null) | select(any(.labels[]; .name == \"${pending_label}\")) | .number] | first // empty")"

if [[ -z "${pr_number}" ]]; then
  echo "No merged pull request labeled '${pending_label}' holds this commit; not tagging." >&2
  exit 1
fi

if [[ -z "${tagged}" ]]; then
  echo "Tagging $(git rev-parse --short HEAD) as ${tag}, released by pull request #${pr_number}"
  git tag "${tag}"
  git push origin "${tag}"
fi

echo "Dispatching release.yml for ${tag}"
gh workflow run release.yml --ref "${tag}"

# Flip release-please's own bookkeeping label, so its next run sees this release
# as handled rather than still pending. The release is already on its way, so a
# failure here is said out loud and does not undo it.
echo "Marking PR #${pr_number} as tagged"
gh pr edit "${pr_number}" --remove-label "${pending_label}" --add-label 'autorelease: tagged' \
  || echo "Could not relabel PR #${pr_number}; release-please may offer this release again." >&2
