# Design

## Context

See proposal.md - Why. This repo already builds and publishes several images driven by `.qubership/docker.cfg` component entries, consumed by a reusable `docker-buildx.yml` GitHub Actions workflow (`workflow_call`) with two existing composite actions (`select-build-components`, `prepare-image-tags`) used from within its `prepare` and `multiplatform_build` jobs. Since that workflow is called from other repositories, any composite action it uses from this same repo must be referenced by an absolute `owner/repo/path@<pinned-sha>` `uses:` (a relative `./path` resolves against the *caller's* checkout, not this repo's), not a local path.

An earlier attempt at this change built the Helm precheck logic as a thin wrapper shared with a separate, much larger "common linter" image (Super-Linter + skillcheck + a Go toolchain + Makefiles), inherited from a different in-progress branch. That coupling is dropped here: this change adds only the standalone image and its own wiring.

## Goals / Non-Goals

**Goals:**
- A Helm chart precheck that runs as a single, minimal Docker image, with no dependency on any other image or directory in this repo.
- Schema validation that never depends on reaching an external host at lint time.
- The precheck wired into this repo's own build pipeline as a gate, following the same conventions (`.qubership/docker.cfg` component, composite action) already used by its sibling actions.

**Non-Goals:**
- No changes to a general-purpose common-linter image, Super-Linter, skillcheck, or Makefile-based linting - none of that exists in this repo as of this change.
- No standalone reusable GitHub Actions workflow file for the Helm precheck (e.g. `.github/workflows/helm-precheck.yml`). Consumers that want to run only the precheck, outside `docker-buildx.yml`, use the published image directly (documented in `helm-precheck/README.md`); only the `docker-buildx.yml` wiring is in scope here.
- No GitLab CI template is added to this repo for the precheck (the image itself is usable from any GitLab CI job directly; see `helm-precheck/README.md`).

## Decisions

- **Vendor the Kubernetes JSON schema catalog at build time instead of using kubeconform's `-schema-location default`.** `default` is an alias for fetching each schema over HTTPS from `raw.githubusercontent.com/yannh/kubernetes-json-schema` per resource kind. On a network that only allowlists specific registries, that traffic is silently dropped, and kubeconform hangs for the job's full timeout instead of failing fast - observed in practice once a chart actually rendered resources (a chart rendering zero resources never triggers a schema fetch, so it looks fine until a real one runs). The Dockerfile adds a pinned `alpine/git` build stage that does a sparse, shallow, blobless clone of just the one directory `-strict` mode resolves to (`master-standalone-strict`, ~64 MB) and copies it into the final image; the script points `-schema-location` at that local path. The image's own build host (GitHub Actions) has open internet, so the fetch happens once at build time, not on every consumer's run.
  - Alternative considered: keep `-schema-location default` and tell consumers to allowlist `raw.githubusercontent.com`. Rejected - it depends on network policy outside this repo's control and fails silently (a hang, not an error) when that policy doesn't match.
- **Make the script self-contained inside `helm-precheck/` rather than shared with another image's directory.** The script has no behavior that depends on anything outside `helm-precheck/`; keeping it there removes the cross-directory `COPY` the earlier attempt needed and lets the Dockerfile's build context be `helm-precheck/` itself (matches the existing `skillcheck` component's convention: `context` and `dockerfile` both scoped to the component's own directory).
- **Wire the precheck into `docker-buildx.yml`'s `prepare` job as a new step, not a new reusable workflow.** This repo's own Docker images are built by that one reusable workflow; adding the precheck as a step there means every build of this repo's own images is already gated on it, with no separate workflow for consumers of this repo to additionally wire up. A consumer repository that wants only the Helm precheck (not this repo's Docker build pipeline) runs the published image directly - see `helm-precheck/README.md`.
- **Pin the new composite action the same way the other two steps in that job already do, with a TODO to re-pin after merge.** `docker-buildx.yml` is called from other repositories, so its composite actions need a `uses: Netcracker/platform-ci-toolkit/.github/actions/<name>@<sha>` reference, not a relative path. At the time this change is authored, no commit on the remote yet contains `.github/actions/helm-precheck/`, so the placeholder SHA (copied from the sibling steps, which both point at the commit that merged them into `main`) does not resolve. This mirrors the project's own precedent (`3f43572 fix: pin internal Buildx actions to a commit`, committed after that merge): pin to a commit already on `main` rather than to a feature-branch commit that a later rebase or squash-merge could make unreachable.

## Risks / Trade-offs

- [The placeholder pinned SHA in `docker-buildx.yml`'s "Helm precheck" step doesn't resolve until this change is merged to `main`] -> A TODO comment next to it names the exact fix (re-pin to the `main` commit this change merges as, same as `3f43572`); any pipeline run that exercises this step before that follow-up commit will fail to resolve the action.
- [Vendoring the schema catalog adds ~64 MB and a build-time network dependency on `github.com`] -> Accepted: the image's own build host (GitHub Actions) has open internet, and the resulting image still only needs to be built once per release, not once per consumer run.
