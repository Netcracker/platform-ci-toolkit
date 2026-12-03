# Proposal

## Why

The Helm precheck (`helm lint` + `helm template` + `kubeconform`, with CRD schemas generated via `openapi2jsonschema`) only exists today inside the common linter image (`ghcr.io/netcracker/linter`), driven by `run.sh`'s `helm-lint` case and the consumer `common.mk` template. A consumer that wants only the Helm check in a GitLab CI or GitHub Actions job must still pull the full Super-Linter-based image, vendor `common.mk`, and run it through `make`. That is unnecessary weight (Go toolchain, golangci-lint, Super-Linter itself) for a job that only wants to validate Helm charts, and it forces a Makefile dependency on consumers that would rather call the check directly from their CI YAML.

## What Changes

- Extract the chart-discovery-and-validation logic (`run_helm_lint` in `linter/run.sh`) into a standalone, reusable shell script (`linter/scripts/helm-lint.sh`) that takes a directory to scan as its argument, with no dependency on `/tmp/lint`, Super-Linter, or `make`. `linter/run.sh`'s `helm-lint` case becomes a thin caller of this script, so behavior for existing consumers of the `linter` image is unchanged.
- Add a new `helm-precheck/Dockerfile` building a minimal image containing only `helm`, `kubeconform`, `openapi2jsonschema`, and `helm-lint.sh` — no Super-Linter, no `skillcheck`, no Go toolchain, no `make`.
- Register the new image as a component in `.qubership/docker.cfg` (alongside `linter` and `skillcheck`) so the existing config-driven `dev-docker-build-multiple-images.yml` and `docker-release.yaml` workflows build and publish it automatically; no new GitHub workflow file is needed.
- Document how to run the published image directly as a GitLab CI `image:` job and a GitHub Actions `container:` job, without a Makefile.

## Capabilities

### New Capabilities
- `helm-precheck-image`: a minimal, standalone container image that runs the Helm chart precheck (`helm lint` + `helm template` + `kubeconform`, with per-chart CRD schema generation) directly against a mounted/checked-out repository, independent of the common linter image and `make`.

### Modified Capabilities
- None. The existing `helm lint` + `kubeconform` behavior inside the `linter` image is relocated to a shared script, not changed; no in-flight spec exists yet for that behavior to delta against (`add-helm-lint-check` has not been archived).

## Impact

- **New files**: `helm-precheck/Dockerfile`, `linter/scripts/helm-lint.sh`, usage docs for the new image.
- **Changed files**: `linter/run.sh` (delegates to the extracted script), `linter/Dockerfile` (copies the shared script instead of embedding the logic), `.qubership/docker.cfg` (new `helm-precheck` component).
- **New published artifact**: `ghcr.io/netcracker/helm-precheck`, built/published by the existing config-driven Docker workflows.
- **No breaking change**: `linter` image behavior and the `common.mk` `lint-helm` target are unaffected.
