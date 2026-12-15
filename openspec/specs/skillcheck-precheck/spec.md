# skillcheck-precheck Specification

## Purpose

Validate project-authored Agent Skills in the reusable Project Prechecks workflow so callers can catch invalid skills before building images.

## Requirements

### Requirement: Skill validation accepts explicit project directories
Project Prechecks SHALL expose an optional string input named `skill-paths`. It SHALL accept one repository-relative skill or bundle directory per line and ignore blank lines. A separate job SHALL validate the configured directories in the caller's checked-out revision with the published `ghcr.io/netcracker/skillcheck` image.

#### Scenario: Caller supplies multiple directories
- **WHEN** a caller supplies multiple directories in `skill-paths`
- **THEN** the skillcheck job validates each configured directory, including paths containing spaces

#### Scenario: Caller omits skill directories
- **WHEN** `skill-paths` is omitted, empty, or contains only blank lines
- **THEN** the workflow skips skill validation and continues to run Helm precheck under its existing conditions

#### Scenario: Caller invokes prechecks on a deletion push
- **WHEN** a branch or tag deletion triggers the caller
- **THEN** the skillcheck job skips checkout and validation

### Requirement: Invalid skill configuration fails the skillcheck job
The workflow SHALL fail the skillcheck job when a configured directory is missing, resolves outside the caller's checkout, or yields a nonzero exit from the validator.

#### Scenario: Directory is invalid
- **WHEN** a supplied path is absolute, missing, or resolves outside the checkout
- **THEN** the job fails and identifies the invalid path

#### Scenario: Validator reports an error
- **WHEN** the configured directory contains an invalid skill or contains no discoverable skill
- **THEN** the job exposes the validator's diagnostic and fails

### Requirement: Skill validation gates an adopting project's Docker build
A project that configures skill validation and makes its Docker Buildx job depend on Project Prechecks SHALL require both skillcheck and Helm precheck to succeed on build events other than releases and tag pushes. Deletion pushes SHALL continue to skip validation and component selection.

#### Scenario: Release or tag push bypasses prechecks
- **WHEN** a release event or tag push triggers the caller
- **THEN** Project Prechecks skips Helm and skill validation and succeeds
- **AND** the dependent Docker Buildx job can proceed

#### Scenario: Mistral's authored skill is valid
- **WHEN** Mistral supplies its authored APM skill bundle and the published image validates it successfully
- **THEN** the skillcheck job passes and Buildx can start after Helm precheck also succeeds

#### Scenario: An invalid skill is present
- **WHEN** skillcheck fails on an invalid skill and Helm precheck passes
- **THEN** the dependent Docker Buildx job is skipped

### Requirement: Mistral's local act run enforces both prechecks
Mistral's `build.yml` SHALL run through the project's existing `.actrc` with plain `act`. Both prechecks SHALL validate the caller checkout using their published images in that run. The dependent Buildx job SHALL run only after both checks succeed.

#### Scenario: Valid prechecks allow a local image build
- **WHEN** `act` runs with Mistral's existing `.actrc`, valid authored skills and Helm charts, and a change that selects a Docker component
- **THEN** both prechecks succeed before Buildx starts
- **AND** Buildx builds the selected component and loads its image into the local Docker daemon

#### Scenario: An invalid skill blocks the local image build
- **WHEN** the same local run includes an invalid skill in the configured bundle while Helm precheck succeeds
- **THEN** skillcheck fails and the local run exits nonzero
- **AND** the Buildx job never starts
