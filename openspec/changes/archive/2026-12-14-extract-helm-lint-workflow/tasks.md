# Tasks

## 1. Extract the toolkit workflow

- [x] 1.1 Add `.github/workflows/prechecks.yml` with `workflow_call`, the existing pinned Helm precheck action, and the three optional tool-argument inputs. Validate YAML and GitHub Actions syntax. Check that a caller revision is linted with and without custom arguments, an invalid chart fails the job, and a deletion push skips checkout and validation.
- [x] 1.2 Remove the inline Helm step and its three inputs from `docker-buildx.yml`. Validate the workflow syntax and confirm that a Docker-only call performs component selection without Helm validation and still skips the build for an empty matrix or a deletion push.
- [x] 1.3 Add `docs/build.md` with a project workflow example and migration steps. Link it from the root README and the Buildx guide. Update `helm-precheck/README.md` and `docs/docker-buildx.md` for their respective inputs. Verify that the links resolve and the example uses matching pins, the lint dependency, and inputs declared by each workflow.

## 2. Adopt the lint workflow in Mistral

- [x] 2.1 Identify a toolkit commit available to GitHub Actions that contains the reusable Helm precheck workflow and the updated `docker-buildx.yml`. Verify both workflow files at the exact commit before changing the caller's pins.
- [x] 2.2 In the Mistral checkout, preserve the staged edits and update `.github/workflows/build.yml` with a sibling lint job, `needs: lint` on `multiplatform_build`, and the verified toolkit commit on both calls. Validate the workflow and review the diff for unchanged triggers, build inputs, and publishing permissions.
- [x] 2.3 Verify the composed workflow with a passing chart and a failing chart. Confirm the passing case invokes Helm validation once and proceeds to the build. Confirm the failing case skips the build job.

The Mistral rollout was verified at toolkit commit `111cb3d`, which exposes the workflow as `lint.yml`. The file was renamed to `prechecks.yml` after that verification.

## Workflow follow-up

- Sync the completed `add-helm-precheck-image` delta to establish the baseline before syncing or archiving this change.
