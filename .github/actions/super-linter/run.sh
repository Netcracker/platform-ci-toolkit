#!/usr/bin/env bash
set -euo pipefail

action_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
workspace=$(cd -- "${LINTER_WORKSPACE:-$GITHUB_WORKSPACE}" && pwd -P)
full_scan=${LINTER_FULL_SCAN:-false}
case "$full_scan" in
  true|false) ;;
  *) echo 'full_scan must be true or false' >&2; exit 1 ;;
esac

temp_dir=$(mktemp -d)
trap 'rm -rf -- "$temp_dir"' EXIT

runtime=github
docker_args=(
  --rm --interactive --platform linux/amd64
  --workdir /github/workspace
  --env GITHUB_WORKSPACE=/github/workspace
  --env DEFAULT_WORKSPACE=/github/workspace
  --env "LINTER_FULL_SCAN=$full_scan"
)
input=/dev/null
if [[ "${ACT:-}" == true ]]; then
  runtime=working-tree
  docker_args+=(
    --mount "type=bind,source=$workspace,target=/github/source,readonly"
    --env LINTER_COPY_FROM=/github/source
  )
  if [[ "$full_scan" == false ]]; then
    input="$temp_dir/changed-files.json"
    (
      cd -- "$workspace"
      bash "$action_dir/../select-build-components/working-tree.sh" "${ACT_BASE_REF:-origin/main}"
    ) | jq -Rs 'split("\u0000") | map(select(length > 0)) | unique' > "$input"
    if jq -e 'length == 0' "$input" >/dev/null; then
      echo 'Super-Linter: no changed files'
      exit 0
    fi
  fi

  # Some linters still consult Git during filesystem scans. Preserve the target
  # of the linked worktree's .git file inside the lint container.
  if [[ -f "$workspace/.git" ]]; then
    common_git_dir=$(git -C "$workspace" rev-parse --path-format=absolute --git-common-dir) || {
      echo 'Cannot access the linked worktree Git directory. Check the act bind mounts.' >&2
      exit 1
    }
    docker_args+=(--mount "type=bind,source=$common_git_dir,target=$common_git_dir,readonly")
  fi
else
  docker_args+=(
    --mount "type=bind,source=$workspace,target=/github/workspace"
    --mount "type=bind,source=$GITHUB_EVENT_PATH,target=/github/event.json,readonly"
    --mount "type=bind,source=$GITHUB_STEP_SUMMARY,target=/github/step-summary"
    --env GITHUB_EVENT_PATH=/github/event.json
    --env GITHUB_STEP_SUMMARY=/github/step-summary
    --env GITHUB_ACTIONS=true
    --env GITHUB_EVENT_NAME --env GITHUB_SHA --env GITHUB_REF --env GITHUB_REPOSITORY
    --env GITHUB_RUN_ID --env GITHUB_SERVER_URL --env GITHUB_API_URL
    --env "LINTER_BASE_BRANCH=${LINTER_BASE_BRANCH:-}"
  )
fi

image=${LINTER_IMAGE:-}
if [[ -n "$image" ]]; then
  if [[ ! "$image" =~ ^[a-zA-Z0-9][a-zA-Z0-9./:_-]*@sha256:[0-9a-f]{64}$ ]]; then
    echo 'The common-linter image reference must be pinned by digest' >&2
    exit 1
  fi
else
  docker build --platform linux/amd64 --iidfile "$temp_dir/image-id" "$action_dir/../../../linter"
  image=$(cat "$temp_dir/image-id")
fi
docker run "${docker_args[@]}" --env "LINTER_RUNTIME=$runtime" \
  --entrypoint /usr/local/bin/run.sh "$image" < "$input"
