# Design

## Context

`prechecks.yml` checks out the caller's repository in separate Helm and skill jobs. Its callers can grant only `contents: read`, and its action references account for the toolkit's current `act` compatibility. Kafka's standalone workflow combines shared rules with caller-owned files and chooses a single environment file. Docker Buildx already determines local changes in the component selector's `working-tree` mode. The [`common_linter_integration` branch at `b34c78c`](https://github.com/Netcracker/platform-ci-toolkit/tree/b34c78c210e1e8077c6b861cede01b48aff7a0ea/linter) builds a runnable Super-Linter image with bundled configuration and a wrapper that can find either CI platform's checkout.

## Goals / Non-Goals

**Goals**

- Keep bundled rules and the Super-Linter version reproducible at the image digest.
- Preserve the existing repository configuration contract and let users configure filters using Super-Linter's variables.
- Use a single definition of local Git changes for lint and component selection.

**Non-Goals**

- Migrating Kafka's workflows or changing which events run consumer workflows in this change.
- Providing the skill that migrates legacy Super-Linter configuration into `.ci/`.
- Implementing GitLab job templates or running GitLab CI Lint and runner tests.
- Providing strict per-file isolation for tools that lint an entire module or workspace.

## Decisions

### Reuse the common-linter image for both CI platforms

Create a dedicated `platform-ci-toolkit` implementation branch from the latest verified `origin/main`. Bring over the `linter/` build layout, Dockerfile packaging, and wrapper entry point from `common_linter_integration` at `b34c78c210e1e8077c6b861cede01b48aff7a0ea`.

Keep the adopted defaults as a single source tree and copy them into the image at build time. Keep Super-Linter v9.0.0 slim as the initial upstream base and pin the base by digest. Publish the resulting `linter` component through the toolkit's image build while retaining the existing image components. The GitHub action supplies the checkout and scan settings. Other CI systems, such as GitLab, can invoke the wrapper with their own checkout and use the same image and bundled configuration.

Use Kafka's effective linter selections, excludes, and existing rule filenames as the initial compatibility target. Review any differences from the branch's baseline explicitly. The branch also bundles skillcheck and supports a consumer Makefile, while the new lint entry points call Super-Linter directly so they can work with the toolkit's separate skill precheck.

### Resolve repository configuration in the shared wrapper

Build a temporary effective rules directory by overlaying `.ci/linters/` on the image defaults by relative path. Preserve dotfiles and tool-specific filenames. Point `LINTER_RULES_PATH` at the effective directory using the workspace-relative resolution supported by the pinned linter. Keep the checkout's rule files untouched. Rules in the legacy `.github/linters/` directory have no effect on the effective rules.

Select the project file at `.ci/super-linter.env` when present and use the bundled `super-linter.env` otherwise. Accept literal `NAME=value` entries and ignore blank and comment lines. Report the selected path without logging values. Project settings can override the exclusions and linter disables shipped in the defaults. Apply the selected runtime's scan mode, workspace, and reporting settings after loading the environment file so a bundled or project value cannot cancel an explicit full scan.

### Keep GitHub reporting and event handling compatible with prechecks

Run the action in a separate job enabled by default on eligible precheck events. The `super-linter` input defaults to `true`, and callers can set it to `false` to skip the job. Check out the caller's event revision with full Git history on GitHub. Use Super-Linter's native push range and PR comparison, providing the PR base branch when relevant. Forward `full_scan` from the reusable workflow with a default of `false`. Leave the caller in charge of workflow triggers. Use the job result and job summary for reporting, and disable per-linter commit status writes and PR summary comments in the precheck so it works with `contents: read`.

Verify the shared wrapper using local fixtures for the GitHub workspace and `CI_PROJECT_DIR`, which a GitLab job can use to pass its checkout. Exercise explicit full-scan settings and compare equivalent lint results.

### Extract the working-tree selector at the Git boundary

Extract the existing working-tree change collection into a shared helper callable by the lint action and Docker component selector. Keep the selector's published inputs, defaults, outputs, and hosted event modes. Return normalized workspace-relative paths in a format that preserves spaces and Git path boundaries. Docker still maps all changed paths, including deletions, to components. The lint adapter drops paths that no longer exist because it checks current content.

Under `act`, select changes from the runner's caller checkout using the existing `ACT_BASE_REF` convention. Pass the workspace to BuildKit as the build context and the changed-file list as a file mount. This supports the workspace copied by `act` in a regular clone. A linked worktree needs its Git common directory mounted in the runner at the absolute path Git can resolve. Also pass that directory to BuildKit so Git-aware linters can use it. Report missing Git metadata or a missing base ref.

### Apply the local change set through Super-Linter's own filters

The pinned Super-Linter version has no changed-file list input. For local changed-file scans, enable local filesystem discovery with `RUN_LOCAL=true`, `USE_FIND_ALGORITHM=true`, and `VALIDATE_ALL_CODEBASE=true`. The last flag enables filesystem discovery internally and the generated include filter limits file-based checks to the selected paths. Leave `DEFAULT_BRANCH` unset in this mode.

Apply the project include regex to the change list with the same absolute or repository-relative path representation and Bash regex semantics as Super-Linter. Encode the result as escaped, anchored exact-path alternatives using that same path representation. Keep the project exclusion regex and other applicable Super-Linter ignore settings. A local full scan uses the project filters without the generated change restriction. Keep the full workspace available to tools that resolve imports or inspect module configuration.

## Risks / Trade-offs

- **Workspace under `act`.** Verify a copied workspace in a regular clone and a linked worktree with its Git metadata mounted in the runner. Some configured tools and ignore settings also need metadata inside the linter's BuildKit step.
- **File-selection adapter.** Literal paths can contain spaces and regex metacharacters. Test exact matching for both path representations, and surface invalid regexes or file lists beyond runner or container limits without falling back to a full scan.
- **Tools with broader scope.** File selection can choose a Go module for golangci-lint, while pre-commit and other workspace tools can select their own files. Document the distinction so local changed-file runs have clear expectations.
- **Scope of a build gate.** Kafka's current build workflow ignores some paths that its standalone lint workflow covers. When Kafka adopts the action, replace the standalone implementation first to retain those triggers and check for duplicate runs before adding a build gate.

## Migration Plan

Publish the common-linter image and pin its digest in `prechecks.yml`. The workflow passes the same image to the action on GitHub and under `act`. Renovate tracks the image's `main` tag so a digest update only changes the workflow. Callers pinned to an earlier SHA keep that version's behavior until they upgrade. Once they move to a revision containing the default-enabled job, lint failures can block downstream jobs that depend on prechecks. Callers tracking a moving ref pick up the new behavior when that ref advances.

To upgrade the pin while keeping the previous build gates, add this to the reusable workflow call in the same change as the pin update.

```yaml
with:
  super-linter: false
```

Projects adopting the default job move any legacy overrides from `.github/linters/` and `.github/super-linter.env` to their `.ci/` paths before upgrading. A separate migration skill can automate those steps later.
