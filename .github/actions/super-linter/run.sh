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
local_image=
cleanup() {
  if [[ -n "$local_image" ]]; then
    docker image rm "$local_image" >/dev/null 2>&1 || true
  fi
  rm -rf -- "$temp_dir"
}
trap cleanup EXIT

if [[ "${ACT:-}" == true ]]; then
  scan_inputs="$temp_dir/scan-inputs"
  mkdir -- "$scan_inputs"
  changed_files="$scan_inputs/changed-files.json"
  printf '[]\n' > "$changed_files"
  if [[ "$full_scan" == false ]]; then
    (
      cd -- "$workspace"
      bash "$action_dir/../select-build-components/working-tree.sh" "${ACT_BASE_REF:-origin/main}"
    ) | jq -Rs 'split("\u0000") | map(select(length > 0)) | unique' > "$changed_files"
    if jq -e 'length == 0' "$changed_files" >/dev/null; then
      echo 'Super-Linter: no changed files'
      exit 0
    fi
  fi

  # A linked worktree's .git file points outside the checkout. Send its
  # metadata separately so Git-aware tools can also use it in the build.
  git_metadata="$temp_dir/empty"
  mkdir -- "$git_metadata"
  linked_git_dir=
  if [[ -f "$workspace/.git" ]]; then
    if ! git_metadata=$(git -C "$workspace" rev-parse --path-format=absolute --git-common-dir) ||
       ! git_dir=$(git -C "$workspace" rev-parse --absolute-git-dir); then
      echo 'Cannot access the linked worktree Git directory. Check the act Git metadata mount.' >&2
      exit 1
    fi
    linked_git_dir=${git_dir#"$git_metadata"/}
    if [[ "$git_dir" == "$git_metadata" ]]; then
      linked_git_dir=.
    elif [[ "$linked_git_dir" == "$git_dir" ]]; then
      echo 'Cannot find the linked worktree Git directory inside its common Git directory.' >&2
      exit 1
    fi
  fi
  builder=$(docker context show)
fi

image=${LINTER_IMAGE:-}
if [[ -n "$image" ]]; then
  if [[ ! "$image" =~ ^[a-zA-Z0-9][a-zA-Z0-9./:_-]*@sha256:[0-9a-f]{64}$ ]]; then
    echo 'The common-linter image reference must be pinned by digest' >&2
    exit 1
  fi
elif [[ "${ACT:-}" == true ]]; then
  # The Docker builder resolves FROM by name, including locally built images.
  local_image="platform-ci-toolkit/act-super-linter:${temp_dir##*.}"
  docker buildx build --builder "$builder" --platform linux/amd64 \
    --load --tag "$local_image" "$action_dir/../../../linter"
  image=$local_image
else
  docker build --platform linux/amd64 --iidfile "$temp_dir/image-id" "$action_dir/../../../linter"
  image=$(cat "$temp_dir/image-id")
fi

if [[ "${ACT:-}" == true ]]; then
  docker buildx build \
    --builder "$builder" \
    --platform linux/amd64 \
    --file "$action_dir/Dockerfile" \
    --build-context "git-metadata=$git_metadata" \
    --build-context "scan-inputs=$scan_inputs" \
    --build-arg "IMAGE=$image" \
    --build-arg "LINTER_FULL_SCAN=$full_scan" \
    --build-arg "LINKED_GIT_DIR=$linked_git_dir" \
    --no-cache --progress=plain --output type=cacheonly \
    "$workspace"
  exit
fi

docker run --rm --interactive --platform linux/amd64 \
  --workdir /github/workspace \
  --env GITHUB_WORKSPACE=/github/workspace \
  --env DEFAULT_WORKSPACE=/github/workspace \
  --env "LINTER_FULL_SCAN=$full_scan" \
  --mount "type=bind,source=$workspace,target=/github/workspace" \
  --mount "type=bind,source=$GITHUB_EVENT_PATH,target=/github/event.json,readonly" \
  --mount "type=bind,source=$GITHUB_STEP_SUMMARY,target=/github/step-summary" \
  --env GITHUB_EVENT_PATH=/github/event.json \
  --env GITHUB_STEP_SUMMARY=/github/step-summary \
  --env GITHUB_ACTIONS=true \
  --env GITHUB_EVENT_NAME --env GITHUB_SHA --env GITHUB_REF --env GITHUB_REPOSITORY \
  --env GITHUB_RUN_ID --env GITHUB_SERVER_URL --env GITHUB_API_URL \
  --env "LINTER_BASE_BRANCH=${LINTER_BASE_BRANCH:-}" \
  --env LINTER_RUNTIME=github \
  --entrypoint /usr/local/bin/run.sh "$image" < /dev/null
