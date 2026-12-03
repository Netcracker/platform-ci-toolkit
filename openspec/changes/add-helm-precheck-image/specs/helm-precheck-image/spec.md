# Spec Delta

## Purpose

Provides a minimal, standalone container image that validates Helm charts (`helm lint` + `helm template` + `kubeconform`, including the chart's own CRDs) directly in a CI job, without requiring the full common linter image or a Makefile.

## ADDED Requirements

### Requirement: Standalone chart discovery and validation
The image SHALL discover every Helm chart (a directory containing `Chart.yaml`) under a given directory and validate each one with `helm lint` followed by `helm template` + `kubeconform`, without requiring Super-Linter, `skillcheck`, a Go toolchain, `make`, or any other tool not needed for this check.

#### Scenario: Directory contains one or more charts
- **WHEN** the image is run against a directory that contains one or more `Chart.yaml` files
- **THEN** it runs `helm lint` and `helm template` + `kubeconform` against every discovered chart and exits non-zero if any chart fails any of those checks

#### Scenario: Directory contains no charts
- **WHEN** the image is run against a directory with no `Chart.yaml` anywhere under it
- **THEN** it reports that no charts were found and exits zero

### Requirement: Vendored chart dependencies are not double-validated
A chart whose parent directory is named `charts` and whose grandparent directory is itself a chart (has its own `Chart.yaml`) SHALL be treated as a vendored dependency of that parent chart and skipped, since it is already covered by validating the parent.

#### Scenario: Chart vendored via `helm dependency update`
- **WHEN** a discovered chart's path matches `<parent-chart>/charts/<dependency>` and `<parent-chart>/Chart.yaml` exists
- **THEN** the dependency chart is skipped and not separately linted or validated

#### Scenario: Chart directory coincidentally named `charts`
- **WHEN** a discovered chart's parent directory is named `charts` but that parent's own parent has no `Chart.yaml`
- **THEN** the chart is treated as a normal, independent chart and is validated

### Requirement: Chart-owned CRDs are structurally validated, not skipped
For a chart that ships Custom Resource Definitions under its own `crds/` directory, the image SHALL generate a validation schema for each shipped CRD and use it so that rendered instances of that CRD are checked against its structure, rather than being silently ignored.

#### Scenario: Chart renders an instance of its own CRD
- **WHEN** a chart ships a CRD under `<chart>/crds/` and its rendered output includes an instance of that CRD's kind
- **THEN** that instance is validated against the CRD's own schema and reported as a failure if it does not conform

#### Scenario: Rendered resource has no schema anywhere
- **WHEN** a rendered resource's kind has no schema in the built-in catalog and is not a CRD shipped by that chart's own `crds/`
- **THEN** that resource is reported as skipped (not validated), not as a failure

### Requirement: Deployment value profiles are exercised when present
When a chart provides `value-profiles/*.yaml` (or `.yml`), the image SHALL render and validate the chart once per profile instead of once against the chart's raw default `values.yaml`.

#### Scenario: Chart has value profiles
- **WHEN** a chart has one or more files under `<chart>/value-profiles/`
- **THEN** the image runs `helm template` + validation once per profile file, and a failure in any profile fails that chart's check

#### Scenario: Chart has no value profiles
- **WHEN** a chart has no `value-profiles/` directory
- **THEN** the image runs `helm template` + validation once using the chart's default values, as before

### Requirement: Runs directly in CI without a build tool
The image SHALL be usable as the container for a CI job (a GitLab CI `image:` or a GitHub Actions `container:` job) that runs this check directly against the checked-out repository, with no Makefile, `make` target, or other build tool required.

#### Scenario: Used as a GitLab CI job image
- **WHEN** a GitLab CI job sets this image as `image:` and the job's working directory contains the checked-out repository
- **THEN** running the image's default command validates every chart under that checkout and the job fails if any chart fails validation

#### Scenario: Used as a GitHub Actions container job
- **WHEN** a GitHub Actions job runs a step inside this image as its `container:` and the repository has been checked out into the job workspace
- **THEN** running the image's default command validates every chart under the workspace and the step fails if any chart fails validation

### Requirement: Published as an independently versioned image
The image SHALL be built and published as its own artifact, separate from the common linter image, through the project's existing image build/release automation.

#### Scenario: Image is published
- **WHEN** the project's Docker build automation runs (dev build on push, or a tagged release)
- **THEN** the standalone Helm precheck image is built and published to the project's container registry under its own name and tag, independent of the `linter` image's tag
