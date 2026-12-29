# super-linter-precheck Specification

## Purpose

Provide reusable repository linting with one versioned runtime and shared project configuration on GitHub and GitLab,
including changed-file selection in local worktrees.

## Requirements

### Requirement: Share one versioned lint image

The toolkit SHALL publish a runnable Super-Linter image containing the default rules and environment file from one
source tree. The reusable workflow SHALL pass its immutable image pin to the composite action at
`.github/actions/super-linter` through the step environment. GitHub Actions and `act` SHALL use that same pin.
CI consumers such as GitLab can use the same image by digest.

#### Scenario: The toolkit publishes a common-linter release

- **WHEN** the toolkit publishes a linter release
- **THEN** the GitHub action uses an immutable image digest that other CI consumers can reference

### Requirement: Resolve rule overrides by relative path

On both CI platforms, the linter SHALL overlay rules from `.ci/linters/` onto bundled defaults by relative path. It
SHALL preserve existing relative paths and filenames, including dotfiles, and leave project rule files untouched.

#### Scenario: A project overrides one bundled rule

- **WHEN** the project supplies `.ci/linters/.markdownlint.json` and omits `zizmor.yaml`
- **THEN** the linter uses the project's Markdownlint rules and the image's Zizmor rules

#### Scenario: A project has rules only at the legacy path

- **WHEN** the project has rules in `.github/linters/` and no `.ci/linters/` directory
- **THEN** the linter uses bundled rules and ignores the legacy directory

### Requirement: Preserve the project environment override

On both CI platforms, the linter SHALL use `.ci/super-linter.env` when present and the bundled `super-linter.env`
otherwise. It SHALL load the selected file as a whole, read its entries as environment data, and avoid printing its
values.

#### Scenario: The project supplies both environment files

- **WHEN** the project provides both `.ci/super-linter.env` and `.github/super-linter.env`
- **THEN** the linter uses the `.ci/` file as a whole and values omitted from it do not inherit from the bundled or
  legacy file

#### Scenario: A project has only the legacy environment file

- **WHEN** the project provides only `.github/super-linter.env`
- **THEN** the linter uses the bundled env file and ignores the legacy file

### Requirement: Run lint by default in Project Prechecks

`prechecks.yml` SHALL expose a boolean `super-linter` input defaulting to `true` and a boolean `full_scan` input
defaulting to `false`. The lint job SHALL honor `super-linter: false` and the existing release, tag-push, and
ref-deletion bypasses. It SHALL propagate lint failures and support callers that grant only `contents: read`.

#### Scenario: A caller upgrades its toolkit pin and uses the new defaults

- **WHEN** a caller upgrades to a revision containing the lint job and omits both inputs on an eligible event
- **THEN** Super-Linter runs in changed-file mode

#### Scenario: A caller opts out when upgrading its toolkit pin

- **WHEN** a caller upgrades its pin and passes `super-linter: false`
- **THEN** the lint job skips checkout and validation and Helm and skill prechecks follow their existing conditions

#### Scenario: Lint fails for an adopting project

- **WHEN** an enabled lint job reports validation errors
- **THEN** the workflow reports the failure through its job result and a downstream build that requires successful
  prechecks remains blocked

#### Scenario: A release or ref bypass applies

- **WHEN** an enabled caller triggers prechecks on a release, tag push, or deleted ref
- **THEN** the lint job skips checkout and validation

### Requirement: Preserve GitHub scan modes

On GitHub, the action SHALL use Super-Linter's event-aware changed-file selection by default. The standalone action
SHALL support `full_scan`, and the reusable workflow SHALL pass through that input. A full scan SHALL include all
eligible files in the checkout subject to applicable filters.

#### Scenario: Push and pull request runs select changes

- **WHEN** the lint action runs with `full_scan` disabled
- **THEN** a push run uses the pushed commit range and a pull request run uses the PR target branch as its comparison
  base

#### Scenario: A caller requests a full scan on its default branch

- **WHEN** a manual workflow passes `full_scan: true`
- **THEN** the scan includes eligible files even when the changed-file comparison would be empty
- **AND** the explicit scan mode takes precedence over environment file scan defaults

### Requirement: Support GitLab full scans in the shared wrapper

The common-linter wrapper SHALL accept a checkout provided through `CI_PROJECT_DIR` and an explicit full-scan setting.
It SHALL apply the shared configuration and filters and return the linter's exit status.

#### Scenario: The wrapper runs with GitLab workspace settings

- **WHEN** the wrapper runs against a `CI_PROJECT_DIR` checkout in explicit full-scan mode
- **THEN** its lint findings and exit status match an equivalent full scan with GitHub workspace settings

### Requirement: Select changes from the live local worktree

Under `act`, the action SHALL use shared Git change discovery with the Docker selector. It SHALL use `ACT_BASE_REF` when
set and `origin/main` otherwise. It SHALL lint the current versions of changed files, including committed changes since
the merge base, staged and unstaged edits, and non-ignored untracked files.

#### Scenario: A regular clone uses the default act workspace

- **WHEN** `act` copies a regular clone into its runner without `--bind`
- **THEN** the action transfers that checkout to the linter using a BuildKit context
- **AND** the linter uses the shared image and the selected changed files

#### Scenario: A linked worktree contains mixed changes

- **GIVEN** the `act` job can access the worktree, its Git metadata, and the selected base ref
- **WHEN** the worktree contains committed, staged, unstaged, ignored, untracked, and deleted paths
- **THEN** the file-based selection includes existing changed paths and omits ignored untracked paths and deleted paths
- **AND** it reads each selected file from the live working tree

#### Scenario: No eligible local files remain

- **WHEN** a local changed-file run yields an empty selection
- **THEN** the action records a successful no-op

#### Scenario: Git metadata or the base ref is unavailable

- **WHEN** local Git discovery cannot resolve the worktree metadata or selected base ref
- **THEN** the action fails with a diagnostic identifying what is missing

#### Scenario: A caller selects a local full scan

- **WHEN** an `act` run uses `full_scan: true`
- **THEN** the local change-list restriction is bypassed and configured lint filters still apply

### Requirement: Preserve Super-Linter file filters

The action SHALL preserve Super-Linter's `FILTER_REGEX_INCLUDE`, `FILTER_REGEX_EXCLUDE`, and
`STRIP_DEFAULT_WORKSPACE_FOR_REGEX` behavior for file-based checks. Under `act`, changed-file mode SHALL intersect the
changed paths with the configured include filter and apply the configured exclusion. Workspace-wide and module-level
tools retain their own scan scope.

#### Scenario: A project includes and excludes overlapping paths

- **GIVEN** a project filter includes YAML files and excludes a generated directory
- **WHEN** a changed YAML file in that directory matches both filters
- **THEN** file-based checks exclude that file

#### Scenario: Relative-path filtering under act

- **GIVEN** `STRIP_DEFAULT_WORKSPACE_FOR_REGEX=true` and an include regex anchored to a repository-relative directory
- **WHEN** the local change list contains matching and nonmatching paths
- **THEN** file-based checks select only the matching paths subject to the configured exclusion
