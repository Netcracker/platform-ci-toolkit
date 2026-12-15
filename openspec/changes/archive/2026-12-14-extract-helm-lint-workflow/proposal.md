# Proposal

## Why

Helm validation currently runs inside the toolkit's Docker Buildx workflow. Qubership Mistral needs to call lint directly from its own build workflow and require it to pass before building or publishing images.

## What Changes

- Add a reusable `.github/workflows/prechecks.yml` that checks out the caller's repository and invokes the existing Helm precheck composite action.
- **BREAKING** Move the Helm precheck and its three optional tool-argument inputs out of `docker-buildx.yml`. Callers upgrading to the new revision must add a lint job if they rely on Helm validation and pass any custom tool arguments to that job.
- Use Mistral's `.github/workflows/build.yml` as the first downstream caller. Its Docker build job will depend on lint, with both workflows pinned to the same toolkit revision.
- Add `docs/build.md` as the project setup and migration guide. Update the Buildx and Helm precheck references for their respective workflow inputs.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `helm-precheck-image` moves GitHub Actions validation and tool arguments to the reusable lint workflow and defines how adopting projects gate their builds. The baseline for this capability is in the completed `add-helm-precheck-image` change, pending sync to the main specs.
- `local-docker-build-selection` updates the Buildx guide requirements and describes local preparation after Helm validation moves to a caller job.

## Impact

Toolkit files include `.github/workflows/prechecks.yml` and `.github/workflows/docker-buildx.yml`. Documentation changes include `docs/build.md`, the root README, `docs/docker-buildx.md`, and `helm-precheck/README.md`. The downstream rollout touches `.github/workflows/build.yml` in `Netcracker/qubership-mistral`. The Docker image and composite action continue to provide the existing Helm validation.
