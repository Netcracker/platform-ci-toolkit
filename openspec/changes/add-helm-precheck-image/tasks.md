# Tasks

## 1. Standalone image

- [x] 1.1 Write `helm-precheck/scripts/helm-lint.sh`: discover charts, run `helm lint`, generate CRD schemas with `openapi2jsonschema`, render with `helm template` (once per `value-profiles/*.yaml` file if present), validate with `kubeconform -strict`. Verify by running it directly against a repository with multiple real charts (including one with CRDs and one with `value-profiles/`) and confirming the reported summary matches expectations for each chart.
- [x] 1.2 Write `helm-precheck/Dockerfile`: `helm`, `kubeconform`, `openapi2jsonschema`, a pinned `alpine/git` build stage that vendors the `master-standalone-strict` Kubernetes JSON schema catalog, and the script from 1.1. Point `helm-lint.sh`'s `kubeconform` invocation at the vendored local schema path instead of `-schema-location default`. Verify with `docker build` and confirm the resulting image runs `helm-lint.sh` as its entrypoint.
- [x] 1.3 Verify schema validation does not depend on network access: run the built image against a chart that renders standard Kubernetes resources and confirm validation completes without any outbound request to `raw.githubusercontent.com`.
- [x] 1.4 Write `helm-precheck/README.md` documenting GitHub Actions, GitLab CI, and local `docker run` usage.

## 2. Build and publish wiring

- [x] 2.1 Add a `helm-precheck` component entry to `.qubership/docker.cfg` (context and dockerfile scoped to `helm-precheck/`). Verify the component entry matches the shape of the existing `skillcheck` entry.

## 3. Pipeline gate

- [x] 3.1 Add `.github/actions/helm-precheck/action.yml`, a composite action that runs the published `helm-precheck` image against `$GITHUB_WORKSPACE`, matching the shape of the existing `select-build-components` and `prepare-image-tags` actions.
- [x] 3.2 Add a "Helm precheck" step to `docker-buildx.yml`'s `prepare` job, between the existing "Checkout" and "Select components to build" steps, using the action from 3.1. Pin it with a placeholder SHA and a TODO noting it must be re-pinned to the actual `main` commit after this change merges (same as `3f43572` did for the other two composite actions).
- [x] 3.3 Expose the image's extra-args env knobs as `helm-lint-extra-args`, `helm-template-extra-args`, and `kubeconform-extra-args` inputs on the composite action and the reusable workflow, forwarded to the image via `docker run -e`.

## Workflow follow-up

- After this change merges to `main`, push a follow-up commit re-pinning the `uses:` SHA in the "Helm precheck" step to that `main` commit (PR #42 merged as `e411827`; until the pin is re-pinned, the step still points at `18995b9`, which predates the action's extra-args inputs, so any passed values are silently dropped by the pinned action).
- Archive this change once the above follow-up has landed.
