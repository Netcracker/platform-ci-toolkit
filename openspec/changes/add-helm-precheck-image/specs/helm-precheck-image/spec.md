# Spec Delta

## Purpose

Provides a minimal, standalone Docker image that validates every Helm chart in a checked-out repository (lint, render, and schema-validate), usable directly in CI without the common-linter image.

## ADDED Requirements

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

### Requirement: Repository's own build pipeline is gated on its own Helm precheck
The repository's reusable Docker build workflow SHALL run the Helm precheck against the repository's own checked-out code before selecting which components to build, using the published `helm-precheck` image.

#### Scenario: Reusable Docker build workflow runs
- **WHEN** the repository's `docker-buildx.yml` reusable workflow's `prepare` job runs
- **THEN** it runs the Helm precheck step after checking out the code and before selecting which components to build

### Requirement: Extra tool arguments are exposed through the CI wiring
The `helm-precheck` composite action and the `docker-buildx.yml` reusable workflow SHALL accept optional inputs for extra arguments to `helm lint`, `helm template`, and `kubeconform`, and forward them to the image as the `HELM_LINT_EXTRA_ARGS`, `HELM_TEMPLATE_EXTRA_ARGS`, and `KUBECONFORM_EXTRA_ARGS` environment variables respectively. All three inputs SHALL default to empty so existing callers are unaffected.

#### Scenario: Consumer passes extra helm template arguments
- **WHEN** a consumer calls `docker-buildx.yml` with `helm-template-extra-args` set (for example `--api-versions gateway.networking.k8s.io/v1`)
- **THEN** the precheck runs `helm template` with those arguments for every discovered chart

#### Scenario: Existing callers are unaffected
- **WHEN** a consumer calls the reusable workflow or the composite action without the new inputs
- **THEN** the precheck runs with no extra arguments passed to any of the three tools
