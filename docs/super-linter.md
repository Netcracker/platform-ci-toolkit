# Super-Linter

Upgrading to a toolkit revision with Super-Linter adds a build gate on eligible events. Pass
`super-linter: false` in the `with` block of the prechecks call when upgrading to retain the
existing gate. Changed-file mode is the default. For a manual full scan, define a boolean
`full_scan` workflow dispatch input and pass it through to prechecks as
`full_scan: ${{ inputs.full_scan || false }}`.

Move linter rule files from `.github/linters/` to `.ci/linters/` and the environment file
from `.github/super-linter.env` to `.ci/super-linter.env` before adopting the new lint job.
The image fills in missing rule files from its bundled defaults. A project env file replaces
the bundled env file as a whole. It accepts literal, unquoted `NAME=value` entries.

Use `FILTER_REGEX_INCLUDE` and `FILTER_REGEX_EXCLUDE` for file-based lint filters. Exclusion
wins when both patterns match. Set `STRIP_DEFAULT_WORKSPACE_FOR_REGEX=true` to match
repository-relative paths such as `^docs/` across runners. Module-level and workspace-wide
tools can inspect more than the selected files.

[`prechecks.yml`](../.github/workflows/prechecks.yml) pins the published common-linter image for
both GitHub Actions and `act`. Renovate tracks the `main` image tag and updates the workflow's
digest after a new image is published. Other CI systems such as GitLab can use the same image
with their own checkout and scan settings.

## Run locally with `act`

In a regular clone, run `act` from the caller repository root with Docker and Buildx available
to the job. Buildx sends the checkout from the runner to the linter, so `--bind` is optional.

```bash
act workflow_dispatch -j lint
```

### Linked worktrees

A linked worktree's `.git` file points outside the checkout. Mount its Git common directory
at the same absolute path inside the runner so the shared Git selector can resolve it.

```bash
git_common_dir=$(git rev-parse --path-format=absolute --git-common-dir)
act workflow_dispatch -j lint \
  --container-options "--volume=\"$git_common_dir:$git_common_dir:ro\"" \
  --env ACT_BASE_REF=origin/main
```

Use the job ID of your workflow's prechecks call in place of `lint`. The Docker daemon running
`act` must be able to access the Git metadata mount for linked worktrees. For either checkout
layout, changed-file mode uses the merge base with `ACT_BASE_REF` (default `origin/main`) and
includes committed, staged, unstaged, and non-ignored untracked changes. The linter scans a
disposable copy of the checkout. A local full scan uses the configured filters across that copy.

When developing the toolkit, use `act --local-repository` to map
`Netcracker/platform-ci-toolkit@<action-sha>` to your local toolkit checkout. Use the action
SHA from [`prechecks.yml`](../.github/workflows/prechecks.yml). A fixture that calls the composite
action directly also needs the `PRECHECKS_SUPER_LINTER_IMAGE` step environment from that workflow.
