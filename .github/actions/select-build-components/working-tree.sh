#!/usr/bin/env bash
# Emit NUL-delimited paths relative to the worktree root.
set -euo pipefail

base_ref=$1
if ! git rev-parse --show-toplevel >/dev/null; then
  echo 'Cannot read Git metadata. For a linked worktree, mount its common Git directory at the path referenced by .git.' >&2
  exit 1
fi
if ! base=$(git merge-base "$base_ref" HEAD); then
  echo 'Cannot find a merge base with the selected ref. Fetch it or specify another base ref.' >&2
  printf 'Selected base ref: %s\n' "$base_ref" >&2
  exit 1
fi
git diff --no-renames --name-only -z "$base" HEAD --
git diff --cached --no-renames --name-only -z HEAD --
git diff --no-renames --name-only -z --
git ls-files --others --exclude-standard -z
