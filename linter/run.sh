#!/usr/bin/env bash
set -euo pipefail

fail() {
  printf 'Super-Linter: %s\n' "$*" >&2
  exit 1
}

runtime=${LINTER_RUNTIME:-local}
workspace=${DEFAULT_WORKSPACE:-${CI_PROJECT_DIR:-${GITHUB_WORKSPACE:-/tmp/lint}}}
workspace=$(cd -- "$workspace" && pwd -P) || fail "cannot open the checkout"
if [[ -n "${LINTER_COPY_FROM:-}" ]]; then
  # Linters may write caches, remove logs, or apply fixes. Keep those writes
  # inside the temporary container when linting a developer's live worktree.
  cp -a -- "$LINTER_COPY_FROM/." "$workspace/"
fi
full_scan=${LINTER_FULL_SCAN:-${VALIDATE_ALL_CODEBASE:-}}
full_scan=${full_scan:-$([[ "$runtime" == local ]] && echo true || echo false)}
case "$full_scan" in true|false) ;; *) fail "full scan must be true or false" ;; esac

bundle=${LINTER_BUNDLED_CONFIG:-/etc/platform-ci-toolkit}
config="$workspace/.ci/super-linter.env"
[[ -f "$config" ]] || config="$bundle/super-linter.env"
printf 'Super-Linter: using %s\n' "$config"

declare -A settings=()
while IFS= read -r line || [[ -n "$line" ]]; do
  line=${line%$'\r'}
  [[ "$line" =~ ^[[:space:]]*(#|$) ]] && continue
  [[ "$line" =~ ^([a-zA-Z_][a-zA-Z_0-9]*)=(.*)$ ]] || fail "invalid NAME=value setting in $config"
  name=${BASH_REMATCH[1]}
  case "$name" in
    GITHUB_ACTIONS_CONFIG_FILE|GITHUB_ACTIONS_ZIZMOR_CONFIG_FILE|GITHUB_ACTIONS_COMMAND_ARGS) ;;
    PATH|HOME|BASH_*|ENV|LD_*|GITHUB_*|CI_*)
      fail "unsupported environment key $name in $config"
      ;;
  esac
  settings[$name]=${BASH_REMATCH[2]}
done < "$config"

temp_dir=$(mktemp -d)
trap 'rm -rf -- "$temp_dir"' EXIT
mkdir -- "$temp_dir/rules"
cp -a -- "$bundle/base-linters/." "$temp_dir/rules/"
if [[ -d "$workspace/.ci/linters" ]]; then
  cp -a -- "$workspace/.ci/linters/." "$temp_dir/rules/"
fi
# Keep the existing rule filename even when the project replaces the env file.
settings[MARKDOWN_CONFIG_FILE]=${settings[MARKDOWN_CONFIG_FILE]:-.markdownlint.json}
settings[LINTER_RULES_PATH]=$(realpath --relative-to="$workspace" "$temp_dir/rules")
settings[DEFAULT_WORKSPACE]=$workspace
settings[VALIDATE_ALL_CODEBASE]=$full_scan
settings[MULTI_STATUS]=false
settings[ENABLE_GITHUB_PULL_REQUEST_SUMMARY_COMMENT]=false
settings[ENABLE_GITHUB_ACTIONS_STEP_SUMMARY]=false
settings[RUN_LOCAL]=true
settings[USE_FIND_ALGORITHM]=false

case "$runtime" in
  github)
    settings[RUN_LOCAL]=false
    settings[ENABLE_GITHUB_ACTIONS_STEP_SUMMARY]=true
    settings[DEFAULT_BRANCH]=${LINTER_BASE_BRANCH:-}
    ;;
  working-tree)
    settings[USE_FIND_ALGORITHM]=true
    settings[VALIDATE_ALL_CODEBASE]=true
    settings[DEFAULT_BRANCH]=
    if [[ "$full_scan" == false ]]; then
      # Read the exact Git paths from the host-side selector. NUL separators
      # preserve spaces and punctuation in repository filenames.
      jq -j '.[] | ., "\u0000"' > "$temp_dir/paths"
      include=${settings[FILTER_REGEX_INCLUDE]:-}
      exclude=${settings[FILTER_REGEX_EXCLUDE]:-}
      strip=${settings[STRIP_DEFAULT_WORKSPACE_FOR_REGEX]:-false}
      strip=${strip,,}
      case "$strip" in
        true|false) ;;
        *) fail "STRIP_DEFAULT_WORKSPACE_FOR_REGEX must be true or false" ;;
      esac
      settings[STRIP_DEFAULT_WORKSPACE_FOR_REGEX]=$strip
      for pattern in "$include" "$exclude"; do
        if [[ '' =~ $pattern ]]; then
          continue
        elif [[ $? -eq 2 ]]; then
          fail "invalid Super-Linter file filter"
        fi
      done

      matches=()
      while IFS= read -r -d '' path; do
        [[ -f "$workspace/$path" ]] || continue
        [[ "$path" != *[$'\r\n']* ]] || fail "Super-Linter requires filenames without line breaks"
        if [[ "$strip" == false ]]; then
          path="$workspace/$path"
        fi
        [[ -z "$include" || "$path" =~ $include ]] || continue
        [[ -z "$exclude" || ! "$path" =~ $exclude ]] || continue
        matches+=("$path")
      done < "$temp_dir/paths"

      if (( ${#matches[@]} == 0 )); then
        echo "Super-Linter: no eligible changed files"
        exit 0
      fi
      # Quote every ERE metacharacter in the literal Git paths.
      escaped=$(printf '%s\n' "${matches[@]}" | sed 's/[][\\.^$*+?(){}|]/\\&/g' | paste -sd '|' -)
      if (( $(printf '%s' "$escaped" | wc -c) > 120000 )); then
        fail "changed-file filter exceeds the environment size limit; use a full scan"
      fi
      settings[FILTER_REGEX_INCLUDE]="^($escaped)$"
    fi
    ;;
  local)
    if [[ "$full_scan" == true ]]; then
      settings[USE_FIND_ALGORITHM]=true
      settings[DEFAULT_BRANCH]=
    fi
    ;;
  *) fail "unknown runtime $runtime" ;;
esac

arguments=()
for name in "${!settings[@]}"; do
  arguments+=("$name=${settings[$name]}")
done
env -- "${arguments[@]}" "${LINTER_EXECUTABLE:-/action/lib/linter.sh}"
