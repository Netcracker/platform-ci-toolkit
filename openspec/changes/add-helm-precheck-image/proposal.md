# Proposal

## Why

Consumer repositories that ship Helm charts have no quick way to validate them (`helm lint` + `helm template` + `kubeconform`, including CRD schema checks) without pulling in the full common-linter image (Super-Linter, skillcheck, Go toolchain, Makefiles). A minimal, standalone image removes that overhead, and wiring it into this repo's own Docker build pipeline lets the pipeline catch a broken chart in `platform-ci-toolkit` itself before publishing images.

## What Changes

- New standalone `helm-precheck` Docker image (`helm-precheck/Dockerfile`): `helm`, `kubeconform`, `openapi2jsonschema`, and a vendored copy of the `kubernetes-json-schema` catalog baked in at build time (kubeconform's `-schema-location default` otherwise fetches each schema over HTTPS from `raw.githubusercontent.com` at lint time, which networks that allowlist only specific registries silently drop, turning a missing schema into a hang instead of a fast skip).
- New self-contained validation script (`helm-precheck/scripts/helm-lint.sh`): discovers every Helm chart (`Chart.yaml`) under a given directory, runs `helm lint`, generates a JSON schema for each chart's own CRDs, renders with `helm template` (once per `value-profiles/*.yaml` file if present, otherwise once with defaults), and validates the rendered output with `kubeconform -strict`.
- New `helm-precheck/README.md` documenting GitHub Actions, GitLab CI, and local `docker run` usage.
- `.qubership/docker.cfg`: new `helm-precheck` component entry so the existing image build/publish tooling builds and publishes this image alongside the others.
- New composite action `.github/actions/helm-precheck/action.yml` (same shape as the existing `select-build-components` and `prepare-image-tags` actions): runs the published `helm-precheck` image against `$GITHUB_WORKSPACE`.
- `.github/workflows/docker-buildx.yml`: one new step, "Helm precheck", in the `prepare` job between the existing "Checkout" and "Select components to build" steps, so every build of this repo's own images is gated on its own Helm charts (if any) passing the precheck.
- `.github/actions/helm-precheck/action.yml` and `.github/workflows/docker-buildx.yml`: optional `helm-lint-extra-args`, `helm-template-extra-args`, and `kubeconform-extra-args` inputs (default empty), forwarded to the image as `HELM_LINT_EXTRA_ARGS`, `HELM_TEMPLATE_EXTRA_ARGS`, and `KUBECONFORM_EXTRA_ARGS`, so consumers can pass extra arguments (for example `--api-versions`) to the underlying tools without changing the image.

## Capabilities

### New Capabilities
- `helm-precheck-image`: building, publishing, and running the standalone Helm chart precheck (helm lint + helm template + kubeconform, with vendored CRD and Kubernetes schema validation) as its own Docker image, usable directly in CI without the common-linter image.

### Modified Capabilities
(none — no other capability's requirements change; the `docker-buildx.yml` prepare-job step is new behavior added to accommodate the new capability, not a change to an existing documented one)

## Impact

- New: `helm-precheck/Dockerfile`, `helm-precheck/scripts/helm-lint.sh`, `helm-precheck/README.md`, `.github/actions/helm-precheck/action.yml`.
- Modified: `.qubership/docker.cfg` (new component), `.github/workflows/docker-buildx.yml` (new step in the `prepare` job, new optional extra-args inputs), `.github/actions/helm-precheck/action.yml` (new optional extra-args inputs).
- No changes to the common-linter image, Super-Linter/skillcheck integration, or any Makefile-based linting — those are explicitly out of scope for this change.
