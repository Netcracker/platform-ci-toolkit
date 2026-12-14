# Design

## Context

`prechecks.yml` currently runs one Helm job. Mistral's `.github/workflows/build.yml` calls Project Prechecks and makes Buildx depend on that call. The public `ghcr.io/netcracker/skillcheck` image exposes the validator as its entrypoint and uses `/work` as its working directory. The validator accepts skill and bundle directories and exits nonzero for invalid skills or directories with no discoverable skills.

## Goals

Run the two validation jobs independently and use their combined result as Mistral's existing build gate. Validate Mistral's authored skill bundle and make both validator images read the caller's checkout under `act`.

## Decisions

- **Use an opt-in, newline-delimited input.** `skill-paths` defaults to an empty string. Each nonblank line names a directory relative to the caller's checkout. Explicit paths let Mistral select its authored APM bundle and let callers choose their own layout without scanning generated or dependency copies. Newlines preserve paths that contain spaces.
- **Keep the validation jobs independent.** Give `skillcheck` its own caller checkout with read-only repository permissions and disabled credential persistence. Guard deletion pushes and skip validation entirely when no targets are configured. The existing caller dependency waits for the reusable workflow as a whole.
- **Pass paths as arguments to the image.** The skillcheck composite action verifies that each configured directory resolves inside the checkout and skips Buildx when no paths remain. It passes a NUL-delimited path file to its static Dockerfile through a BuildKit secret mount. The Dockerfile mounts the checkout read-only at `/work` and passes each path as a separate argument to the pinned validator image. Warnings remain visible and validation errors fail the job.
- **Validate Mistral's authored bundle.** Pass `agent-packages/troubleshoot-qubership-mistral/.apm/skills` from Mistral's prechecks job. Its immediate skill directory holds the source `SKILL.md` and references. Mistral's generated `.agents` and `.claude` copies can be regenerated independently and would duplicate checks of the same authored skill.
- **Run through Mistral's existing `.actrc`.** It selects `.github/workflows/build.yml` and the `multiplatform_build` job. The `needs: prechecks` dependency includes both validation jobs before Buildx. Run `act` from the Mistral root using the configured runner and Docker daemon. The default `push` event is supported by the caller. Use a component change in an isolated checkout to ensure the pass case exercises a real build and local image load.
- **Transfer the caller workspace with Buildx.** Both prechecks send the caller's checkout to the configured Docker context for GitHub CI and `act`. Each mounts the checkout read-only in a build stage based on its published validator image. Dockerfile-specific ignore files keep the caller's image build exclusions from hiding charts or skills.

## Risks / Trade-offs

- A caller that enables skill validation gets an additional runner, checkout, and image pull. Callers without configured targets skip the validator.
- A configured directory with no skills fails by design, so a renamed bundle path cannot silently disable validation.
- The local exploration identified the authored bundle, inspected its format, and confirmed that `act -l` lists prechecks before Buildx. Earlier local Helm tests used an isolated runner setup. Acceptance requires both published validators to see the caller's files on the configured Docker daemon, followed by a real local Buildx build in the passing case.

## Migration Plan

1. Implement and verify the toolkit workflow. Verify that its exact revision is available to GitHub Actions before updating Mistral.
2. Set Mistral's optional input and update both toolkit pins together. Keep the existing `needs: prechecks` dependency.
3. In an isolated Mistral checkout with the existing `.actrc`, run `act` against the authored bundle and confirm Buildx loads a selected image locally. Rerun with an invalid skill and the same component selection setup. Confirm Helm succeeds, skillcheck fails, and Buildx never starts. Removing the optional input disables skill validation for the caller if rollback is needed.
