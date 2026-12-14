# Spec Delta

## ADDED Requirements

### Requirement: Project build workflow setup guide

The toolkit SHALL provide a guide at `docs/build.md`, linked from the root README, for configuring a project workflow that calls reusable lint and Docker Buildx jobs.

#### Scenario: A caller configures a project build workflow

- **WHEN** a caller uses the guide to configure a project workflow such as `.github/workflows/build.yml`
- **THEN** the guide shows how to pin both calls to the same toolkit revision, grant each job its permissions, and require lint to pass before building
- **AND** it links to the Docker Buildx and Helm precheck references for workflow inputs

#### Scenario: A caller upgrades from inline Helm validation

- **WHEN** a caller upgrades from a Buildx revision with an inline Helm precheck
- **THEN** the guide shows how to update both calls together and move any Helm tool arguments to the lint job

## MODIFIED Requirements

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
- **AND** the local instructions explain the default base ref, the `ACT_BASE_REF` override, and the per-component opt-out

#### Scenario: A caller customizes a local act run

- **WHEN** a caller sets defaults for a project or overrides settings for a local run
- **THEN** the guide shows project-root and home `.actrc` examples and explains lookup order, command-line overrides, and project file restrictions on host access flags
- **AND** the guide shows how to select a runner image and architecture and pass runner environment variables using `--env` or `--env-file`
- **AND** the guide explains how to use runner-visible paths for `BUILDX_CONFIG` and `DOCKER_CONFIG`, including default discovery of `buildkitd.default.toml`
- **AND** the guide shows how to choose the host Docker endpoint with `DOCKER_HOST` and configure the socket exposed to the runner with `--container-daemon-socket`

### Requirement: Per-component opt-out for act builds

The reusable Docker Buildx workflow SHALL accept an optional JSON boolean `skip-local-build` on each component in the config supplied through `config-path`. During an `act` run, the workflow SHALL remove selected components whose flag is JSON boolean `true` from the Docker build matrix. During other runs, the workflow SHALL ignore the flag for component selection and publishing.

#### Scenario: Changed components share a path

- **WHEN** an `act` run selects several components for the same changed path and their flags are `true`, `false`, or omitted
- **THEN** only the components with `false` or omitted flags get Docker build jobs

#### Scenario: The component config changes

- **WHEN** an `act` run selects all components because the config file changed
- **THEN** only components without a JSON boolean `true` flag get Docker build jobs

#### Scenario: All selected components opt out

- **WHEN** an `act` run selects only components marked `skip-local-build: true`
- **THEN** preparation reports an empty matrix and the Docker build job is skipped
- **AND** the empty matrix does not affect any lint job invoked by the caller

#### Scenario: GitHub Actions selects a marked component

- **WHEN** a GitHub Actions run selects a component marked `skip-local-build: true`
- **THEN** the workflow builds the component and applies the existing publishing rules for the event
