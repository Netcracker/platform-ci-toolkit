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

The lint job validates Helm charts in the project's checkout. Projects that also publish Agent Skills can add `skill-paths` to the lint job.

```yaml
  lint:
    uses: Netcracker/platform-ci-toolkit/.github/workflows/prechecks.yml@<toolkit-ref>
    permissions:
      contents: read
    with:
      skill-paths: |
        agent-packages/troubleshoot-qubership-mistral/.apm/skills
        team skills
```

Set one repository-relative skill or bundle directory per line. Paths can contain spaces. Project Prechecks ignores blank lines and skips skill validation when the input is omitted or blank. The Docker job waits for Project Prechecks and is skipped if either validation fails. See the [Helm precheck inputs](../helm-precheck/README.md#github-actions), the [skillcheck report and exit codes](../skill-validator/README.md#exit-codes), and the [Docker Buildx inputs](docker-buildx.md#workflow-inputs).

If the caller's `.actrc` selects the build workflow and Docker job, run `act` from the caller repository root. The Docker job's `needs: lint` includes the prechecks in the local run. See [project and user defaults](docker-buildx.md#project-and-user-defaults).

The caller's concurrency group cancels older runs on the same development ref while they are still linting. Without it, an older push could finish lint after a newer push and publish over its tag. Use a distinct group from the one in the called Buildx workflow.

## Skip prechecks on releases and tag pushes

The optional boolean `skip` input defaults to `false`. Set it on the Project Prechecks job according to the caller's event policy. This example bypasses Helm and skillcheck on a release or a tag push. Merge the job fields into the caller example above and enable the events your workflow needs.

```yaml
jobs:
  lint:
    with:
      skip: >-
        ${{ github.event_name == 'release' ||
            (github.event_name == 'push' && startsWith(github.ref, 'refs/tags/')) }}

  docker:
    needs: lint
```

When `skip` is true, the Helm job logs the bypass without checking out the repository, and the skillcheck job is skipped. Project Prechecks succeeds, so Buildx can proceed with its usual `needs: lint` dependency. Other builds require Helm and any configured skill validation to pass. Branch and tag deletion pushes skip validation and component selection.

GitHub reports a tag push as a `push` event with a `refs/tags/` ref. Mistral listens for release creation and branch pushes. Callers that also enable tag pushes can get two runs if they create a tag and a release for it.

## Upgrade from inline Helm validation

1. Choose a toolkit commit that contains `prechecks.yml` and the updated `docker-buildx.yml`.
2. In the same project change, add the lint job and update the Buildx pin to that commit. Add `needs: lint` to the Buildx job.
3. Move any `helm-lint-extra-args`, `helm-template-extra-args`, or `kubeconform-extra-args` values from the Buildx job's `with` block to the lint job's `with` block. All three inputs are optional.
4. If your workflow publishes development branch tags, apply same-ref cancellation at the caller workflow level. If the caller already cancels pull request runs, retain that behavior when adding the push rule.
