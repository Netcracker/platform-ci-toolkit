# Spec Delta

## ADDED Requirements

### Requirement: Reusable workflow validates the caller's Helm charts
The toolkit SHALL expose `.github/workflows/prechecks.yml` as a reusable workflow that validates the calling repository's checked-out charts using the published Helm precheck image. It SHALL propagate validation failures and skip checkout and validation on branch or tag deletion pushes.

#### Scenario: Project invokes lint independently
- **WHEN** a project calls `prechecks.yml` for a pull request
- **THEN** the precheck validates the charts at the project's checked-out event revision without running an image build

#### Scenario: Chart validation fails
- **WHEN** the Helm precheck reports a validation failure
- **THEN** the lint job fails

#### Scenario: Branch or tag is deleted
- **WHEN** the caller invokes lint on a push with a deleted ref
- **THEN** checkout and Helm validation are skipped

### Requirement: Project build workflow gates Docker builds on Helm lint
A project that adopts Helm validation in its build workflow, such as `.github/workflows/build.yml`, SHALL call the toolkit lint and Docker Buildx workflows as separate jobs pinned to the same toolkit revision. The Docker build job SHALL depend on lint succeeding.

#### Scenario: Lint passes
- **WHEN** the project's lint job succeeds on a build event with a checked-out revision
- **THEN** the Docker workflow can select and build components under its existing rules
- **AND** the run invokes the Helm precheck once

#### Scenario: Lint fails
- **WHEN** an invalid chart fails the project's lint job
- **THEN** the Docker workflow job is skipped and publishes no images

## MODIFIED Requirements

### Requirement: Extra tool arguments are exposed through the CI wiring
The `helm-precheck` composite action and `prechecks.yml` SHALL accept optional `helm-lint-extra-args`, `helm-template-extra-args`, and `kubeconform-extra-args` inputs. They SHALL default to empty and reach the image as `HELM_LINT_EXTRA_ARGS`, `HELM_TEMPLATE_EXTRA_ARGS`, and `KUBECONFORM_EXTRA_ARGS` respectively.

#### Scenario: Consumer passes extra helm template arguments
- **WHEN** a consumer calls `prechecks.yml` with `helm-template-extra-args` set to an option such as `--api-versions gateway.networking.k8s.io/v1`
- **THEN** the precheck runs `helm template` with those arguments for every discovered chart

#### Scenario: Existing callers are unaffected
- **WHEN** a consumer calls the lint workflow or composite action without extra arguments
- **THEN** the precheck runs with no extra arguments passed to any tool

## REMOVED Requirements

### Requirement: Repository's own build pipeline is gated on its own Helm precheck
**Reason**: Helm validation belongs to the reusable lint workflow. A caller owns the dependency between lint and Docker Buildx.

**Migration**: Add a sibling job calling `prechecks.yml`, move the three Helm-specific inputs to that job when used, and add a dependency from the Docker Buildx job to lint wherever validation must gate the build.
