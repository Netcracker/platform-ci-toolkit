# Helm Precheck Image Specification

## Purpose

Provides a minimal, standalone Docker image that validates every Helm chart in a checked-out repository (lint, render, and schema-validate), usable directly in CI without the common-linter image.

## Requirements

### Requirement: Discover and lint every chart
The image SHALL discover every directory containing a `Chart.yaml` under a given directory (default the current directory) and run `helm lint` against each one, skipping charts vendored as a dependency under another chart's own `charts/` directory.

#### Scenario: Repository with multiple charts
- **WHEN** the image is run against a directory containing several independent Helm charts
- **THEN** it runs `helm lint` against each chart and reports a non-zero exit code if any chart fails lint

#### Scenario: Vendored dependency chart is skipped
- **WHEN** a chart directory is nested under another chart's `charts/` directory
- **THEN** the image does not lint it separately, since it is already covered by its parent chart

### Requirement: Render and validate chart output
For each discovered chart, the image SHALL render it with `helm template` and validate the rendered manifests with `kubeconform -strict`, reporting a non-zero exit code if rendering fails or any rendered resource is invalid.

#### Scenario: Chart renders invalid resources
- **WHEN** a chart's rendered output contains a resource that violates its Kubernetes schema
- **THEN** the image reports the invalid resource and exits with a non-zero code

#### Scenario: Chart has multiple value profiles
- **WHEN** a chart has a `value-profiles/` directory containing one or more values files
- **THEN** the image renders and validates the chart once per profile file instead of once with only the chart's default values

### Requirement: Validate a chart's own CRDs
When a chart ships Custom Resource Definitions under its own `crds/` directory, the image SHALL generate a JSON schema from each CRD and use it to validate any instance of that CRD's kind found in the chart's rendered output.

#### Scenario: Chart renders an instance of its own CRD
- **WHEN** a chart ships a CRD under `crds/` and its rendered output includes an instance of that CRD's kind
- **THEN** the image validates that instance against a schema generated from the CRD, instead of skipping it as an unknown kind

### Requirement: Schema validation does not depend on network access at lint time
The image SHALL validate standard Kubernetes resource kinds against a schema catalog bundled inside the image at build time, without making a network request to fetch that catalog while running the precheck.

#### Scenario: Precheck runs on a network that blocks the public schema catalog
- **WHEN** the image validates a standard Kubernetes resource (for example a `Deployment` or `Service`) on a network that cannot reach `raw.githubusercontent.com`
- **THEN** validation still completes using the catalog bundled in the image, instead of hanging or failing while waiting for that network request

### Requirement: Image is built and published through the repository's existing tooling
The image SHALL be registered as a component of this repository's existing Docker build/publish configuration, so it is built and published through the same CI tooling as the repository's other images.

#### Scenario: Repository's Docker images are built
- **WHEN** the repository's Docker build tooling runs
- **THEN** it includes the `helm-precheck` image as one of the images it builds and publishes

### Requirement: Extra tool arguments are exposed through the CI wiring
The `helm-precheck` composite action and `prechecks.yml` SHALL accept optional `helm-lint-extra-args`, `helm-template-extra-args`, and `kubeconform-extra-args` inputs. They SHALL default to empty and reach the image as `HELM_LINT_EXTRA_ARGS`, `HELM_TEMPLATE_EXTRA_ARGS`, and `KUBECONFORM_EXTRA_ARGS` respectively.

#### Scenario: Consumer passes extra helm template arguments
- **WHEN** a consumer calls `prechecks.yml` with `helm-template-extra-args` set to an option such as `--api-versions gateway.networking.k8s.io/v1`
- **THEN** the precheck runs `helm template` with those arguments for every discovered chart

#### Scenario: Existing callers are unaffected
- **WHEN** a consumer calls the lint workflow or composite action without extra arguments
- **THEN** the precheck runs with no extra arguments passed to any tool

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
