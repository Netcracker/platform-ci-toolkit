# Local Docker Build Selection Specification

## Purpose

Describe how to call and configure the reusable Buildx workflow and give developers per-component control over which Docker images are built through `act`.

## Requirements

### Requirement: Reusable Buildx workflow guide

The toolkit SHALL provide a caller guide at `docs/docker-buildx.md` that covers every declared workflow input and the workflow's behavior on GitHub Actions and under `act`. The guide SHALL include the existing `config-path` reference.

#### Scenario: A caller configures the reusable workflow

- **WHEN** a caller uses the guide to set up a workflow job
- **THEN** the guide provides a reusable-workflow call example, caller permissions, and the type, required status, default where declared, and effect of each `workflow_call` input
- **AND** the guide explains build preparation and links to `docs/build.md` for setting up a project workflow with lint

#### Scenario: A caller checks build and publishing behavior

- **WHEN** a caller checks what will happen for a push, pull request, release, manual dispatch, or local `act` run
- **THEN** the guide explains component selection, when build jobs are skipped, publishing and local loading, and the conditions for package version replacement
- **AND** the guide explains image naming, tag rules, platforms, caching, and concurrency
- **AND** the local instructions explain the default base ref, the `ACT_BASE_REF` and `LOCAL_BUILD_ALL` overrides, and the per-component opt-out

#### Scenario: A caller customizes a local act run

- **WHEN** a caller sets defaults for a project or overrides settings for a local run
- **THEN** the guide shows project-root and home `.actrc` examples and explains lookup order, command-line overrides, and project file restrictions on host access flags
- **AND** the guide shows how to select a runner image and architecture and pass runner environment variables using `--env` or `--env-file`
- **AND** the guide explains how to use runner-visible paths for `BUILDX_CONFIG` and `DOCKER_CONFIG`, including default discovery of `buildkitd.default.toml`
- **AND** the guide shows how to choose the host Docker endpoint with `DOCKER_HOST` and configure the socket exposed to the runner with `--container-daemon-socket`

### Requirement: Buildx configuration reference

The toolkit SHALL document the reusable workflow's `config-path` format in a dedicated workflow guide linked from the root README. The reference SHALL include a complete JSON example, a field list with types and optionality, and the selection and platform behavior for GitHub Actions and `act`.

#### Scenario: A caller creates a component config

- **WHEN** a caller prepares the file passed through `config-path`
- **THEN** the reference identifies the input as a workspace-relative path to a JSON file and documents these fields

| Field | Type | Use |
| --- | --- | --- |
| `platforms` | String | Comma-separated target platforms for GitHub Actions. Builds under `act` use `linux/amd64`. |
| `components` | Array of objects | Candidate components for the build matrix. |
| `components[].name` | String | Image and package name. The workflow constructs the image under `ghcr.io/<owner>/`. |
| `components[].context` | String | Docker build context path. |
| `components[].file` | String | Dockerfile path. |
| `components[].build-args` | Optional string | Docker build arguments, with one `NAME=value` per line for multiple arguments. |
| `components[].changeset` | Optional array of strings | Literal repository-relative path prefixes used in diff-based selection. An empty prefix matches any changed path. |
| `components[].skip-local-build` | Optional boolean | A value of `true` opts the component out of builds under `act`. Omitting it has the same effect as `false`. |

#### Scenario: A caller checks how components are selected

- **WHEN** a caller reads the selection rules
- **THEN** the reference explains that an all-components run selects every entry, while a diff-based run selects entries with a matching prefix or all entries if the config itself changed
- **AND** it explains that `act` uses the working-tree diff by default, selects all configured components with `LOCAL_BUILD_ALL=true`, and applies the opt-out after either selection
- **AND** it explains that GitHub Actions ignores `skip-local-build`

### Requirement: Local Docker build argument overrides

Under `act`, the reusable Buildx workflow SHALL forward the runner variables named in the comma-separated `LOCAL_BUILD_ARGS` list as Docker build arguments to each eligible component. The guide SHALL document both `--env` and `--env-file` usage.

#### Scenario: A developer overrides and adds arguments

- **WHEN** a component sets `APK_REPO` and `PG_VERSION` and the developer lists `APK_REPO,MAVEN_REPO`
- **THEN** the local build receives the runner values for `APK_REPO` and `MAVEN_REPO` and the configured `PG_VERSION`
- **AND** the overrides apply after either diff-based or all-component selection and respect `skip-local-build`

#### Scenario: The list is absent or blank, or the build runs on GitHub Actions

- **WHEN** the list is absent or blank under `act`, or the workflow runs on GitHub Actions
- **THEN** each component retains its original build arguments

#### Scenario: A developer supplies invalid overrides

- **WHEN** a listed name is invalid, its variable is unset, or its value contains a line break
- **THEN** preparation fails before image builds start
- **AND** an explicitly empty single-line value is accepted as an empty argument when the list is otherwise valid

### Requirement: Per-component opt-out for act builds

The reusable Docker Buildx workflow SHALL accept an optional JSON boolean `skip-local-build` on each component in the config supplied through `config-path`. During an `act` run, the workflow SHALL remove selected components whose flag is JSON boolean `true` from the Docker build matrix. During other runs, the workflow SHALL ignore the flag for component selection and publishing.

#### Scenario: Changed components share a path

- **WHEN** an `act` run selects several components for the same changed path and their flags are `true`, `false`, or omitted
- **THEN** only the components with `false` or omitted flags get Docker build jobs

#### Scenario: The component config changes

- **WHEN** an `act` run selects all components because the config file changed
- **THEN** only components without a JSON boolean `true` flag get Docker build jobs

#### Scenario: A caller explicitly selects all components locally

- **WHEN** an `act` run sets `LOCAL_BUILD_ALL=true`
- **THEN** the initial selection includes all configured components regardless of the working-tree diff
- **AND** only components without a JSON boolean `true` flag get Docker build jobs

#### Scenario: All selected components opt out

- **WHEN** an `act` run selects only components marked `skip-local-build: true`
- **THEN** preparation reports an empty matrix and the Docker build job is skipped
- **AND** the empty matrix does not affect any lint job invoked by the caller

#### Scenario: GitHub Actions selects a marked component

- **WHEN** a GitHub Actions run selects a component marked `skip-local-build: true`
- **THEN** the workflow builds the component and applies the existing publishing rules for the event

### Requirement: Project build workflow setup guide

The toolkit SHALL provide a guide at `docs/build.md`, linked from the root README, for configuring a project workflow that calls reusable lint and Docker Buildx jobs.

#### Scenario: A caller configures a project build workflow

- **WHEN** a caller uses the guide to configure a project workflow such as `.github/workflows/build.yml`
- **THEN** the guide shows how to pin both calls to the same toolkit revision, grant each job its permissions, and require lint to pass before building
- **AND** it links to the Docker Buildx and Helm precheck references for workflow inputs

#### Scenario: A caller upgrades from inline Helm validation

- **WHEN** a caller upgrades from a Buildx revision with an inline Helm precheck
- **THEN** the guide shows how to update both calls together and move any Helm tool arguments to the lint job
