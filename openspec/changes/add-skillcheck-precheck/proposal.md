# Proposal

## Why

Project Prechecks validates Helm charts today. Projects that publish Agent Skills need the same build gate for invalid skills. Mistral has an authored skill bundle suitable for verifying the integration.

## What Changes

- Add a separate `skillcheck` job to `.github/workflows/prechecks.yml` using the published `ghcr.io/netcracker/skillcheck` image.
- Add an optional `skill-paths` input for repository-relative skill or bundle directories. Callers can omit it to keep running Helm precheck alone.
- Make the Helm and skillcheck images read the caller's workspace under `act` when the Docker daemon is on another host.
- Configure Mistral to pass its authored skill bundle and retain its Buildx dependency on Project Prechecks.
- Document the input and verify that Mistral's authored skill passes in the published image and an invalid skill blocks Buildx.

## Capabilities

### New Capabilities

- `skillcheck-precheck` covers opt-in Agent Skill validation in Project Prechecks and the downstream build gate.

### Modified Capabilities

None.

## Impact

The toolkit changes affect `.github/workflows/prechecks.yml`, `docs/build.md`, and the skill validator's CI documentation. Downstream adoption affects Mistral's `.github/workflows/build.yml`. The integration uses the existing validator executable and its published container image.
