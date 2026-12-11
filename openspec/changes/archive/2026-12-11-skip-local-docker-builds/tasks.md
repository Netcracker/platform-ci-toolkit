# Tasks

## 1. Workflow and caller documentation

- [x] 1.1 Filter the `prepare` job's selected components before matrix expansion when `env.ACT == 'true'`. Log the effective local selection. Verify that mixed inputs retain entries with an omitted or `false` flag, all-marked and empty inputs yield `[]`, and a run with `ACT` unset passes through the original selection and platforms.
- [x] 1.2 Add the configuration reference to `docs/docker-buildx.md` and link to it from the root `README.md` and the workflow's `config-path` input description. Document every field in the spec, including `file` for the Dockerfile path and `skip-local-build` as an optional `act`-only boolean. Include a complete example and describe diff selection and platform behavior. Verify that the example parses as JSON, the documented fields match the selector and workflow, and the guide is reachable from the README and the input description.
- [x] 1.3 Expand `docs/docker-buildx.md` into the full caller guide, retaining the `Configuration` section and JSON example. Add a caller example, permissions, an input table, and the GitHub Actions and local behavior described in the spec. Verify that the table covers every `workflow_call` input with its declared type, required status, and default, that the behavior matches the workflow and its helper actions, and that the existing documentation links and JSON example still work.
- [x] 1.4 Expand the local `act` section in `docs/docker-buildx.md` with project and home `.actrc` examples, config precedence and restrictions, runner options, `BUILDX_CONFIG` and default BuildKit config discovery, `DOCKER_CONFIG`, and host Docker endpoint and runner socket overrides. Verify example syntax and placement against the relevant `act` and Docker versions, and check that the examples distinguish host paths from runner paths.

## 2. End-to-end verification

- [x] 2.1 Exercise the reusable workflow under `act` on a caller fixture with components that share a changeset. Verify that only the unmarked components get build jobs after a shared-path edit or a config edit, and that marking every selected component skips the build job while preparation still runs.
