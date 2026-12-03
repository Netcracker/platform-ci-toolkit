# Tasks

## 1. Extract the shared Helm precheck script

- [x] 1.1 Create `linter/scripts/helm-lint.sh` by moving `run_helm_lint`'s body out of `linter/run.sh`: a standalone, executable script (own shebang, `set -euo pipefail`) taking the directory to scan as `$1` (default `.` when omitted), reading `HELM_LINT_EXTRA_ARGS` / `HELM_TEMPLATE_EXTRA_ARGS` / `KUBECONFORM_EXTRA_ARGS` from the environment exactly as today, with no reference to `/tmp/lint`. Verify by running it directly (`./linter/scripts/helm-lint.sh <path-to-a-repo-with-charts>`) against a local chart fixture and confirming it finds the chart, runs `helm lint` + `helm template` + `kubeconform`, and exits non-zero when a check fails.
- [x] 1.2 Update `linter/run.sh`'s `run_helm_lint` to resolve `/tmp/lint` as before and exec `linter/scripts/helm-lint.sh "/tmp/lint"` (installed at a fixed path in the image, e.g. `/usr/local/bin/helm-lint.sh`) instead of running the inline function. Verify by diffing `run.sh` before/after to confirm only the `helm-lint` case changed and no other case (`super-linter`, `skillcheck`, `all`) was touched.
- [x] 1.3 Update `linter/Dockerfile` to `COPY --chmod=755 scripts/helm-lint.sh /usr/local/bin/helm-lint.sh` alongside the existing `COPY run.sh`. Verify with `docker build` on `linter/` and confirm `/usr/local/bin/helm-lint.sh` exists and is executable in the built image.
- [x] 1.4 Build the `linter` image locally and run `helm-lint` (and `all`) against a fixture repo with at least one chart (including one with `crds/` and one with `value-profiles/`) to confirm behavior is unchanged from before the extraction (same pass/fail outcome, same kubeconform/CRD/value-profile handling).

## 2. Build the standalone `helm-precheck` image

- [x] 2.1 Create `helm-precheck/Dockerfile`: `FROM alpine`, install `bash` and `findutils` via `apk`; `COPY --from=alpine/helm:4.3.0@sha256:377d0fc44fb5513cc6efd7b04e5a44d732fa82df2389aa03097f1aa0e103a731 /usr/bin/helm /usr/local/bin/helm`; `COPY --from=ghcr.io/yannh/kubeconform:v0.8.0@sha256:5103f6f5e89061728aad4ad5a250627dd0fc9b2a92eb876f3762677a4222f9e0` both `/kubeconform` and `/openapi2jsonschema` into `/usr/local/bin/`; `COPY --chmod=755 linter/scripts/helm-lint.sh /usr/local/bin/helm-lint.sh`; set `ENTRYPOINT ["/usr/local/bin/helm-lint.sh"]` and `CMD ["."]`; add a comment next to the kubeconform digest noting it must stay in sync with `linter/Dockerfile`'s `OPENAPI2JSONSCHEMA_IMAGE` pin. Verify with `docker build -f helm-precheck/Dockerfile .` (context repo root) succeeding.
- [x] 2.2 Run the built image locally (`docker run --rm -v <fixture-repo>:/work -w /work <image>`) against the same fixture repo from 1.4 (chart with `crds/`, chart with `value-profiles/`, a nested vendored chart under `charts/`) and confirm identical pass/fail behavior to the `linter` image's `helm-lint` case: charts discovered, vendored chart skipped, CRD instances validated, each value-profile rendered and validated, correct non-zero exit on an injected failure.
- [x] 2.3 Confirm image size/content is minimal: verify with `docker history` or `docker run --rm <image> sh -c 'which make skillcheck go'` that none of `make`, `skillcheck`, or `go` are present.

## 3. Wire up publishing

- [x] 3.1 Add a `helm-precheck` entry to `.qubership/docker.cfg`'s `components` array (`"name": "helm-precheck"`, `"dockerfile": "helm-precheck/Dockerfile"`, `"platforms": "linux/amd64"`), relying on the existing default `"context": "."`. Verify by running the config through `netcracker/qubership-workflow-hub/actions/docker-config-resolver` locally (or by inspecting the JSON) to confirm the new component appears in the resolved component list alongside `linter` and `skillcheck`.
- [x] 3.2 Verify `.github/workflows/dev-docker-build-multiple-images.yml` and `.github/workflows/docker-release.yaml` need no changes: confirm both read `needs.*.outputs.config`/`packages` and iterate `fromJson(...)` as a matrix with no hardcoded component list.
- [ ] 3.3 Trigger (or dry-run, per the workflow's `dry-run` input) `dev-docker-build-multiple-images.yml` on this branch and confirm a build job for `helm-precheck` appears in the matrix and completes.

## 4. Document standalone usage

- [x] 4.1 Add a usage doc (e.g. `helm-precheck/README.md` or a new section in `linter/docs/usage.md`) showing a GitLab CI job using `image: ghcr.io/netcracker/helm-precheck:<tag>` directly (no `entrypoint: [""]` override needed, no Makefile) and a GitHub Actions job using `container: { image: ghcr.io/netcracker/helm-precheck:<tag> }`, both relying on the checkout already being the job's working directory. Verify by having someone unfamiliar with the change follow the doc's example syntax and confirm it is internally consistent with `helm-precheck/Dockerfile`'s `ENTRYPOINT`/`CMD`.
- [x] 4.2 Update `linter/AGENTS.md`'s Layout section to mention `linter/scripts/helm-lint.sh` as the shared script and `helm-precheck/` as the standalone image that consumes it. Verify by re-reading the file for consistency with the actual directory layout after tasks 1-2.

## Workflow follow-up

- Archive this change after the `helm-precheck` image has been built, published, and confirmed usable directly in at least one real CI job.
