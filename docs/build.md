# Project build workflow

Add a workflow such as `.github/workflows/build.yml` to your project. Replace both instances of `<toolkit-ref>` with the same toolkit commit SHA that contains both reusable workflows. Set `config-path` to your project's [Docker build configuration](docker-buildx.md#configuration).

```yaml
name: Build Docker images
on:
  push:
  pull_request:
  workflow_dispatch:

concurrency:
  group: ${{ github.event_name == 'push' && github.ref != 'refs/heads/main' && github.event.deleted != true && format('project-build-{0}-{1}', github.workflow, github.ref) || format('project-build-run-{0}', github.run_id) }}
  cancel-in-progress: ${{ github.event_name == 'push' && github.ref != 'refs/heads/main' && github.event.deleted != true }}

jobs:
  lint:
    uses: Netcracker/platform-ci-toolkit/.github/workflows/prechecks.yml@<toolkit-ref>
    permissions:
      contents: read

  docker:
    needs: lint
    uses: Netcracker/platform-ci-toolkit/.github/workflows/docker-buildx.yml@<toolkit-ref>
    permissions:
      contents: read
      packages: write
    with:
      config-path: .github/docker-build-config.json
```

The lint job validates Helm charts in the project's checkout. If lint fails, GitHub Actions skips the Docker job. See the [Helm precheck inputs](../helm-precheck/README.md#github-actions) for chart validation options and the [Docker Buildx inputs](docker-buildx.md#workflow-inputs) for build and publishing options.

The caller's concurrency group cancels older runs on the same development ref while they are still linting. Without it, an older push could finish lint after a newer push and publish over its tag. Use a distinct group from the one in the called Buildx workflow.

## Upgrade from inline Helm validation

1. Choose a toolkit commit that contains `prechecks.yml` and the updated `docker-buildx.yml`.
2. In the same project change, add the lint job and update the Buildx pin to that commit. Add `needs: lint` to the Buildx job.
3. Move any `helm-lint-extra-args`, `helm-template-extra-args`, or `kubeconform-extra-args` values from the Buildx job's `with` block to the lint job's `with` block. All three inputs are optional.
4. If your workflow publishes development branch tags, apply same-ref cancellation at the caller workflow level. If the caller already cancels pull request runs, retain that behavior when adding the push rule.
