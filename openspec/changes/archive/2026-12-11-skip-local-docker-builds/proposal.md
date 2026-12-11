# Proposal

## Why

Several images can share the same changed paths. Developers running Docker builds through `act` need a way to omit individual images from local builds while keeping their GitHub Actions builds available.

Callers need one reference for configuring the reusable workflow and predicting which components it builds, which checks it runs, and when it publishes images.

## What Changes

- Add the optional JSON boolean `skip-local-build` to component entries in the file passed through `config-path`.
- Exclude components marked `true` from the Docker build matrix when the workflow runs under `act`. Components with `false` or an omitted flag remain eligible through the existing selector.
- Preserve the existing GitHub Actions selection and publishing behavior for every component.
- Make `docs/docker-buildx.md` the caller guide for the full workflow. Cover setup, every workflow input, and build and publishing behavior on GitHub Actions and under `act`. Keep the existing `config-path` field reference, JSON example, and links.
- Extend the local `act` section with project and home `.actrc` examples and show how to override runner settings, Buildx configuration, and Docker connectivity for a local run.

## Capabilities

### New Capabilities

- `local-docker-build-selection` covers component eligibility under `act` and the reusable workflow's caller guide.

### Modified Capabilities

## Impact

The reusable `.github/workflows/docker-buildx.yml` workflow gains the flag, and `docs/docker-buildx.md` documents the workflow and its configuration. Callers pinned to older workflow revisions need a pin that includes this feature before using it.
