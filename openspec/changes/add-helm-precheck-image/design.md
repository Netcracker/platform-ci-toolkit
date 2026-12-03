# Design

## Context

See `proposal.md` - Why. Today the Helm precheck logic lives entirely inside `run_helm_lint()` in `linter/run.sh` (~110 lines), built on top of `ghcr.io/super-linter/super-linter:slim-v9` by `linter/Dockerfile`, which already carries `helm` (from the base image, originally `alpine/helm`) and `kubeconform` (from the base image), plus `openapi2jsonschema` added by a dedicated `COPY --from=` stage pinned to `ghcr.io/yannh/kubeconform:v0.8.0@sha256:5103f6f5e89061728aad4ad5a250627dd0fc9b2a92eb876f3762677a4222f9e0`. Image publishing is config-driven: `.qubership/docker.cfg` lists named `components` (currently `skillcheck`, `linter`), and both `.github/workflows/dev-docker-build-multiple-images.yml` (push/PR, dev tags) and `.github/workflows/docker-release.yaml` (tagged releases) read that file and fan out a build-and-publish job per component via `netcracker/qubership-workflow-hub/actions/docker-action`. Adding a component to that list is enough to get both workflows to build and publish it - neither workflow needs to change.

## Goals / Non-Goals

**Goals:**
- One shell script is the single source of truth for "discover charts under a directory and validate each with `helm lint` + `helm template` + `kubeconform`", used unmodified by both the existing `linter` image and the new standalone image, so the two cannot drift behaviorally.
- The new image needs no `/tmp/lint` convention, no Super-Linter, no `make`: given a directory (default `.`), it runs the check and exits non-zero on any chart failure, so it drops straight into a GitLab CI `image:` or GitHub Actions `container:` job.
- Reuse the existing config-driven Docker build/publish pipeline instead of writing a new one.

**Non-Goals:**
- Changing the Helm precheck's behavior (discovery rules, CRD schema generation, value-profiles convention, exit-code semantics). This change only relocates and re-packages it; see `specs/helm-precheck-image/spec.md` for the behavior contract, which mirrors the existing `run_helm_lint` behavior.
- Multi-arch (`arm64`) build for the new image. See Decisions.
- Changing how the `linter` image's `common.mk` / `lint-helm` target is consumed; that path is unaffected.

## Decisions

### Extract `run_helm_lint`'s body into `linter/scripts/helm-lint.sh`, called by both images
`run_helm_lint` does not depend on anything Super-Linter-specific; its only coupling to `run.sh` is reading `/tmp/lint` as a hardcoded starting path. Pulling the discovery/validation loop into `linter/scripts/helm-lint.sh <dir>` (argument defaults to `.` when omitted) with no other changes gives a script that:
- `linter/run.sh`'s `helm-lint` case can exec with whatever path it already resolved (`/tmp/lint`), keeping existing `linter` image behavior byte-for-byte identical (same `HELM_LINT_EXTRA_ARGS` / `HELM_TEMPLATE_EXTRA_ARGS` / `KUBECONFORM_EXTRA_ARGS` env knobs, same output).
- The new `helm-precheck` image can use directly as its `ENTRYPOINT`, with `CMD ["."]`.

Alternative considered: copy-paste the loop into a second Dockerfile/script. Rejected - the existing `add-helm-lint-check` design already flags one latent `find`-without-`-L` gap from an earlier copy-paste (`warn_if_missing_go_proxy`); duplicating ~110 lines of chart-discovery bash into a second image guarantees the same class of drift the first time either copy is touched.

`linter/Dockerfile` switches its `COPY run.sh` step to also `COPY scripts/helm-lint.sh`, and `run.sh` execs it instead of the inline function.

### New image has no `/tmp/lint` indirection; it validates the directory it's given
`run.sh`'s `/tmp/lint` symlink dance exists because Super-Linter hardcodes `/tmp/lint` as its workspace path and the same image also needs to run locally via a bind mount. The standalone image runs nothing but `helm-lint.sh`, which takes its target directory as a plain argument (`CMD ["."]`, i.e., the container's `WORKDIR`). A GitLab CI `image:` job's working directory is already the checkout (`$CI_PROJECT_DIR`), and a GitHub Actions `container:` job's working directory is already `$GITHUB_WORKSPACE` - both are the default `WORKDIR` for a container job in each system, so no path translation is needed. Simpler than reproducing the `/tmp/lint` convention for an image that doesn't share `run.sh`'s multi-workspace constraint.

### Minimal image: `alpine` base, three `COPY --from=` stages, nothing built from source
Same approach already used for `openapi2jsonschema` in `linter/Dockerfile` (binaries lifted from upstream images, no build stage):
- `helm`: `COPY --from=alpine/helm:4.3.0@sha256:377d0fc44fb5513cc6efd7b04e5a44d732fa82df2389aa03097f1aa0e103a731 /usr/bin/helm /usr/local/bin/helm` (verified path inside that image).
- `kubeconform` + `openapi2jsonschema`: both already ship in `ghcr.io/yannh/kubeconform` (see `add-helm-lint-check` design.md's "CRD schemas... from the kubeconform image itself" decision); `COPY --from=` the same pinned digest already used by `linter/Dockerfile`'s `OPENAPI2JSONSCHEMA_IMAGE` build arg (`ghcr.io/yannh/kubeconform:v0.8.0@sha256:5103f6f5e89061728aad4ad5a250627dd0fc9b2a92eb876f3762677a4222f9e0`), picking up both `/kubeconform` and `/openapi2jsonschema` this time instead of only the latter.
- Base stage: plain `alpine` (not Super-Linter's much larger image) plus `bash` and `findutils` (GNU `find`) from `apk`, since this image has no reason to inherit Super-Linter's BusyBox toolchain. `helm-lint.sh`'s `find -L` still works unchanged against GNU `find`, so the script needs no branching between the two images.

Alternative considered: build `openapi2jsonschema` from source (`yannh/kubeconform`'s own Go module) to get a from-scratch minimal image. Rejected for the same reason the existing design rejected it: adds a clone + Go build stage for a binary already published, pinned, and reachable via `COPY --from=`.

### `helm-precheck/Dockerfile`, build context stays repo root (`.`)
`.qubership/docker.cfg`'s global default is already `"context": "."`; `linter` and `skillcheck` are the ones that override it to their own subdirectory. The new component takes the default context and sets only `"dockerfile": "helm-precheck/Dockerfile"`, so that Dockerfile can `COPY linter/scripts/helm-lint.sh` from the shared location without duplicating it into `helm-precheck/`.

### Single platform (`linux/amd64`), matching the `linter` component
The pinned `kubeconform`/`openapi2jsonschema` digest already in use is the `amd64` manifest (confirmed: `docker manifest inspect ghcr.io/yannh/kubeconform:v0.8.0 --verbose` lists that exact digest under `"architecture": "amd64"`), matching why the existing `linter` component already sets `"platforms": "linux/amd64"` instead of the config's multi-arch default. The new component sets the same override. Building `arm64` would need a second pinned digest per `COPY --from=` stage (`alpine/helm` publishes one; `kubeconform` does too) and `--platform=$TARGETPLATFORM` plumbing for no current consumer need.

### New `.qubership/docker.cfg` component: `helm-precheck`
```json
{
  "name": "helm-precheck",
  "dockerfile": "helm-precheck/Dockerfile",
  "platforms": "linux/amd64"
}
```
Appended to the existing `components` array. No change to `dev-docker-build-multiple-images.yml` or `docker-release.yaml` - both already iterate `fromJson(needs.resolve-config.outputs.config)` / `load-config.outputs.packages`, so the new component is picked up by the existing matrix on the next push/release.

## Risks / Trade-offs

- **[Risk]** The `kubeconform`/`openapi2jsonschema` digest is now pinned in two places (`linter/Dockerfile`'s `OPENAPI2JSONSCHEMA_IMAGE` arg and `helm-precheck/Dockerfile`), so a future bump to one is easy to forget in the other, producing a version mismatch between the two images' precheck behavior. → Same drift risk the `add-helm-lint-check` design already accepted for the existing pin; mitigate by bumping both in the same commit and noting the pairing in both Dockerfiles with a comment.
- **[Risk]** `linter/scripts/helm-lint.sh` is now a public contract for two Dockerfiles; a change meant only for one image's behavior (e.g., a `linter`-image-specific workaround) could leak into the other. → Keep the script generic (directory-in, exit-code-out, same env knobs); anything image-specific stays in that image's Dockerfile or in `run.sh`'s path resolution before it calls the script.
- **[Trade-off]** No `arm64` build for `helm-precheck`, consistent with `linter` today. → Revisit if a consumer needs it; would require pinning per-arch digests for both `COPY --from=` stages.

## Migration Plan

- No runtime migration: this adds a new image and a new published artifact; the `linter` image's behavior and the `common.mk` `lint-helm` target are unchanged (verified by the shared-script extraction keeping `run.sh`'s call path identical).
- Rollout: merge the `linter/scripts/helm-lint.sh` extraction and `linter/Dockerfile` update first (no behavior change), then add `helm-precheck/Dockerfile` and the `docker.cfg` entry. The next dev push builds and publishes `ghcr.io/netcracker/helm-precheck:<ref>`; the next tagged release publishes a versioned tag.
- Rollback: drop the `helm-precheck` entry from `docker.cfg` to stop publishing it; no state to clean up. Reverting the `run.sh` extraction would require re-inlining `helm-lint.sh`'s body, since nothing else depends on the script's existence.
