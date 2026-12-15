# Design

## Context

Docker Buildx invokes the Helm precheck after checkout in its `prepare` job. Mistral's `.github/workflows/build.yml` pins that version of Buildx and supplies no Helm-specific inputs. The completed `add-helm-precheck-image` change describes the inline precheck and has yet to sync its capability to the main specs.

## Goals / Non-Goals

Give callers a lint workflow they can run independently or use as a build prerequisite. Preserve the chart validation provided by the existing action and the build and publishing rules for each Mistral event. Changes to the image, chart rules, and Mistral event triggers are outside the scope.

## Decisions

- **Call both workflows from Mistral.** Add a sibling job named `lint` to Mistral's `build.yml` and set `multiplatform_build.needs: lint`. This lets the caller own the build gate and lets other projects invoke lint on its own. Nesting lint inside Buildx would keep validation coupled to every Buildx call.
- **Use the caller workspace.** Expose `prechecks.yml` through `workflow_call`. Run checkout on `ubuntu-latest` with the caller's event revision, `contents: read`, and `persist-credentials: false`. Use the pinned remote composite-action reference already used by Buildx because the workspace contains the caller's files. Skip checkout and action invocation on deletion pushes. The job can then finish without trying to check out the deleted ref, while Buildx's existing deletion handling still produces an empty matrix.
- **Move the Helm inputs with the action step.** Expose the existing three optional string inputs with empty defaults on `prechecks.yml`, forward them as action inputs, and remove them from Buildx. Retaining inactive inputs in Buildx would allow configurations that silently stop applying the supplied arguments.
- **Keep both caller pins in sync.** The old Buildx pin runs the inline precheck. Updating both jobs in one Mistral change ensures the new lint job owns the only invocation.

## Risks / Trade-offs

- The new lint job needs its own runner and checkout. Buildx still downloads any history needed for component selection.
- Callers that upgrade only the Buildx pin lose implicit Helm validation. The project setup guide at `docs/build.md` will show the separate lint job, dependency, and input migration. The Buildx and Helm precheck references will document the inputs for each workflow.
- Mistral already has staged edits to `build.yml`. The downstream rollout must preserve those edits and update only the job wiring and toolkit pin.

## Migration Plan

1. Prepare the toolkit workflow pair and validate both files. The Mistral rollout requires a verified remote commit that contains both changes.
2. Update Mistral in its own checkout once that commit is available. Add the lint job, set the build dependency, and update both pins together. Keep the existing event triggers, permissions for Docker publishing, and other build inputs.
3. Verify a passing lint run allows the existing build job and a failing lint run blocks it. Roll back by restoring the prior Buildx pin and removing the lint job and dependency in the same caller change.

Sync the completed `add-helm-precheck-image` baseline before applying this change's Helm spec delta to the main specifications.
