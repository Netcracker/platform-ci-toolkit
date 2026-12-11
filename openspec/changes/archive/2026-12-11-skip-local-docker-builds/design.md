# Design

## Context

`docker-buildx.yml` runs Helm prechecks, then calls a pinned component selector. Under `act`, the selector uses the working-tree diff and returns all components when the config changes. The workflow uses the resulting JSON as the build matrix and skips that job for `[]`.

## Goals / Non-Goals

Keep the opt-out in the caller's component config and apply it before matrix expansion. Keep the config compatible with existing callers and the workflow aligned with its current `env.ACT == 'true'` convention.

## Decisions

- Filter the selector's output in the `prepare` job using `jq`. Apply the filter only when `env.ACT == 'true'` and remove only entries whose flag is the JSON boolean `true`. Pass the original selection to GitHub Actions and preserve the selector's platform output.
- Filtering in the reusable workflow avoids changing the pinned composite action. A condition on the Docker build step would still start each matrix job and run setup for an opted-out component.
- Supply the filtered array to the existing empty-matrix guard. Preserve `[]` when selection yields no output, including on deleted-branch events. The effective selection should be visible in the local run log.
- Put the caller-facing field reference and a complete JSON example in the `Configuration` section of `docs/docker-buildx.md`. Link to the guide from the root `README.md` and the workflow's `config-path` input description. Use the three existing caller configs to verify the field names and types, including `file` for Dockerfile paths and a string for `build-args`. Document the JSON consumed by the toolkit's selector and workflow.
- Start the guide with a reusable-workflow call example and the caller permissions needed for checkout and publishing. Add an input table sourced from `workflow_call.inputs` and use an event table to show both component selection and publishing conditions. Explain preparation and Helm checks, image naming and tags, platform and cache behavior, package version replacement, concurrency, and the local run workflow. Keep `Configuration` as the target of the existing input link and link to the Helm precheck guide for chart validation details.
- Keep repository-specific workflow and job flags in the project `.actrc` example. Use `~/.actrc` for user defaults and show how `act` loads user config, the invocation directory's project file, and command-line flags. Include runner image and architecture options. Put machine-specific mounts and socket flags in the user config or on the command line to account for project config restrictions in `act` 0.2.99.
- Show `--env` and `--env-file` for runner variables such as `ACT_BASE_REF`, `BUILDX_CONFIG`, and `DOCKER_CONFIG`. For custom BuildKit settings, show how to make a writable Buildx directory available inside the runner and mount `buildkitd.default.toml` into it. Explain host-side `DOCKER_HOST` and the runner socket exposed by `--container-daemon-socket` as separate settings.

## Risks / Trade-offs

Editing a component config currently selects every component. Applying the filter after selection covers config changes and shared paths with the same logic. Test the all-skipped case through `act` to verify that it accepts the empty selection and skips starting a build job.

## Migration Plan

Consumers can opt in by updating their reusable workflow pin to a revision with this feature and adding `"skip-local-build": true` to the desired component entries. Removing the field or setting it to `false` restores its previous local eligibility.
