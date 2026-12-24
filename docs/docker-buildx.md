# Docker Buildx

The reusable workflow builds container images from the caller's repository. It can publish images to GitHub Container Registry (GHCR) on GitHub Actions or load them into your Docker daemon when run with `act`.

## Call the workflow

Save a caller workflow such as `.github/workflows/build.yml`. Choose the events the caller should handle and replace `<toolkit-ref>` with a toolkit commit SHA or tag that includes the features you use.

To require Helm lint before images build, follow the [project build workflow guide](build.md).

```yaml
name: Docker images
on:
  push:
  pull_request:
  release:
    types: [published]
  workflow_dispatch:

jobs:
  docker:
    uses: Netcracker/platform-ci-toolkit/.github/workflows/docker-buildx.yml@<toolkit-ref>
    permissions:
      contents: read
      packages: write
    with:
      config-path: .github/docker-build-config.json
```

The caller grants `contents: read` for checkout and `packages: write` for the build job's token. The workflow uses `GITHUB_TOKEN` to authenticate to GHCR when publishing. The caller repository also needs access to any existing package it publishes to, and admin access to a package whose versions it deletes. [GitHub Packages permissions](https://docs.github.com/en/packages/managing-github-packages-using-github-actions-workflows/publishing-and-installing-a-package-with-github-actions)

## Workflow inputs

| Input | Type | Required | Default | Effect |
| --- | --- | --- | --- | --- |
| `config-path` | String | Yes | None | Workspace-relative path to the [JSON component config](#configuration). |
| `publish_docker` | Boolean | No | `false` | Enables GHCR publishing for manual dispatch when `dry-run` is `false`, except on refs starting with `refs/heads/dependabot`. |
| `dry-run` | Boolean | No | `false` | Suppresses publishing on manual dispatch while still building the selected images. |
| `tags` | String | No | `""` | Adds comma-separated tags to each built image on GitHub Actions. |
| `replace-symbol` | String | No | `"_"` | Replaces `/` in the primary tag. An empty value uses `_`. |
| `select-changed-on-main` | Boolean | No | `false` | Uses the push's before-to-head diff on `main`. The default selects every component on `main`. |
| `publish-pull-request` | Boolean | No | `false` | Enables publishing for same-repository pull requests whose actor is not `dependabot[bot]`. |
| `no-cache` | Boolean | No | `false` | Disables Docker layer caching for all builds. Releases, manual dispatch, and `act` already disable it. |
| `replace-existing-version` | Boolean | No | `false` | Enables replacement of package versions matching the primary tag on publishing runs. Publishing releases and manual runs already do this. |

## Configuration

Pass `config-path` to the reusable [Docker Buildx workflow](../.github/workflows/docker-buildx.yml) as a path relative to the checked-out caller workspace. The file contains JSON regardless of its extension. Use the repository-relative path as Git reports it so changes to the config are detected.

| Field | Type | Meaning |
| --- | --- | --- |
| `platforms` | String | Comma-separated target platforms for GitHub Actions builds. Builds under `act` use `linux/amd64`. |
| `components` | Array of objects | Candidate components for the build matrix. |
| `components[].name` | String | Image and package name. The workflow builds `ghcr.io/<owner>/<name>`. |
| `components[].context` | String | Docker build context path in the caller workspace. |
| `components[].file` | String | Dockerfile path in the caller workspace. |
| `components[].build-args` | Optional string | Docker build arguments. Use one `NAME=value` per line for multiple arguments. |
| `components[].changeset` | Optional array of strings | Literal repository-relative path prefixes used for diff-based selection. An empty string in the array matches any changed path. |
| `components[].skip-local-build` | Optional boolean | Set to `true` to skip this component under `act`. Omission and `false` preserve normal selection. GitHub Actions ignores the flag. |

For example, pass `.github/docker-build-config.json` as `config-path` for this file.

```json
{
  "platforms": "linux/amd64,linux/arm64",
  "components": [
    {
      "name": "api",
      "context": "api",
      "file": "api/Dockerfile",
      "changeset": ["api/", "shared/"]
    },
    {
      "name": "worker",
      "context": "worker",
      "file": "worker/Dockerfile",
      "build-args": "RUNTIME_VERSION=22\nBUILD_MODE=production",
      "changeset": ["worker/", "shared/"],
      "skip-local-build": true
    }
  ]
}
```

An all-components run selects every entry. A diff-based run selects components with at least one matching `changeset` prefix. If the config file itself changed, every entry is selected. Under `act`, the workflow uses the working-tree diff by default. Set `LOCAL_BUILD_ALL=true` to select every configured component. Both local modes then remove entries with `"skip-local-build": true`. If no entries remain, the Docker build job is skipped.

## When components build and publish

| Run | Component selection | Image destination |
| --- | --- | --- |
| Push to `main` | All components by default. With `select-changed-on-main`, uses the diff from the event's before SHA to the pushed commit. | GHCR. |
| Other push | Uses the diff from the merge base with the repository's default branch to the pushed commit. | GHCR, except for refs starting with `refs/heads/dependabot`. |
| Pull request | Uses the diff between the PR head and its merge base with the PR base. | GHCR only with `publish-pull-request: true` for a same-repository PR whose actor is not `dependabot[bot]`. |
| Release | All components. | GHCR. |
| Manual dispatch | All components. | GHCR only with `publish_docker: true` and `dry-run: false`, except on refs starting with `refs/heads/dependabot`. |
| Other caller events | All components. | Build only. |
| `act` | Uses local changes by default or selects all configured components with `LOCAL_BUILD_ALL=true`. Both modes remove components marked `skip-local-build: true`. | Local Docker daemon. |

On a branch or tag deletion push, the workflow skips checkout and component selection. Other runs check out the caller's repository and select components. If the selection is empty, the build matrix is skipped. Otherwise, each selected component gets its own build job, and a component failure does not cancel the other matrix jobs.

Non-deletion pushes outside `main` can cancel older runs of the same caller workflow on the same ref. The merge-base diff includes earlier branch changes so the newest run can pick up components from a canceled run. Other runs use a concurrency group specific to the run.

## Images, tags, and package versions

Image names use `ghcr.io/<owner>/<component-name>` in lowercase. The primary tag comes from the release tag on a release, the head branch on a pull request, or the current ref name on other GitHub Actions runs. The workflow replaces `/` in the primary tag using `replace-symbol` and lowercases primary tags on pull requests and pushes outside `main`. The `tags` input adds extra tags. Push and pull request builds also receive OCI labels.

GitHub Actions builds use the platforms from the config and set up QEMU and Buildx. Release and manual runs disable Docker layer caching regardless of whether they publish. Set `no-cache: true` to disable caching on the other GitHub Actions runs as well. The workflow disables Buildx provenance attestations.

On a publishing run, the workflow looks up existing package versions for the primary tag before building when `replace-existing-version` is `true` or the event is a release or manual dispatch. After a successful push, it deletes any version IDs found by that lookup.

## Run locally with `act`

Run `act` from the caller repository root with Docker available. Use `-W` (`--workflows`) to select the caller workflow file and `-P` (`--platform`) to map a `runs-on` label to a local runner image. Both flags are uppercase. Use `-j` (`--job`) to select the caller job ID. For the caller above:

```sh
act -W .github/workflows/build.yml -j docker \
  -P ubuntu-latest=catthehacker/ubuntu:act-latest
```

### Project and user defaults

Put the shared workflow path and job ID in `.actrc` at the caller repository root. Use one option per line:

```text
--workflows=.github/workflows/build.yml
--job=docker
```

Put settings specific to your machine or Docker setup in `~/.actrc`. These can include a runner image, the runner container architecture, a custom Docker socket, and host mounts. If everyone on the project uses the same runner image or architecture, put those two defaults in the project's `.actrc` instead. For example, a personal `~/.actrc` can contain:

```text
--platform=ubuntu-latest=catthehacker/ubuntu:act-latest
--container-architecture=linux/amd64
```

The runner architecture flag controls the job container. The workflow separately sets the Docker image build target to `linux/amd64` under `act`.

`act` reads `act/actrc` in the user config directory (for example, `$XDG_CONFIG_HOME/act/actrc`), then `~/.actrc`, then `.actrc` in the directory you invoke it from, and finally the CLI arguments. Later values override earlier values for single-value flags. Repeatable flags can accumulate. In `act` 0.2.99, the project file accepts a restricted set of flags. Put machine-specific flags such as `--container-options` for host mounts and `--container-daemon-socket` in `~/.actrc` or pass them on the command line. [Configuration order](https://nektosact.com/usage/index.html#configuration-file) · [Project config rules](https://github.com/nektos/act/blob/v0.2.99/cmd/actrc.go)

With those defaults in place, run this from the caller repository root:

```sh
act
```

With no event specified, `act` uses `push`, which the example caller handles. If your caller uses manual dispatch, run `act workflow_dispatch`. [Event selection](https://nektosact.com/usage/index.html#events)

### One-off command-line overrides

If the two `.actrc` files lack a setting or you want a different value for one run, pass it directly on the command line. You can use `-W`, `-j`, and `-P` as in the first example. To dispatch the configured workflow against a different base ref:

```sh
act workflow_dispatch --env ACT_BASE_REF=origin/develop
```

For a caller that handles `push`, build every configured component eligible for local builds with this command.

```sh
act --env LOCAL_BUILD_ALL=true
```

If the caller uses manual dispatch, specify the event.

```sh
act workflow_dispatch --env LOCAL_BUILD_ALL=true
```

### Override variables inside the runner

Pass a one-off value with `--env NAME=value`. For several values, create a local env file such as `.act.env`:

```dotenv
ACT_BASE_REF=origin/develop
BUILDX_CONFIG=/tmp/act-buildx
DOCKER_CONFIG=/tmp/act-docker
```

```sh
act workflow_dispatch --env-file .act.env --env ACT_BASE_REF=origin/main
```

This example uses the project `.actrc` to select the workflow and job. For variables passed to `act`, explicit `--env` values take precedence over the env file. `DOCKER_CONFIG` is the Docker CLI's config directory inside the runner, where it looks for `config.json` and contexts. `BUILDX_CONFIG` is Buildx's config and state directory inside the runner. With `BUILDX_CONFIG` unset, Buildx uses `$DOCKER_CONFIG/buildx` or its default `~/.docker/buildx`. To reuse host configuration files, make them available at a runner-visible path and use that path in the variable. [Docker CLI configuration](https://docs.docker.com/reference/cli/docker/#change-the-docker-directory) · [Buildx configuration](https://docs.docker.com/build/building/variables/#buildx_config)

For a custom BuildKit daemon config, place `buildkitd.default.toml` in the selected Buildx directory. For example, with that file in the project root and a local Docker daemon:

```sh
act workflow_dispatch \
  --env BUILDX_CONFIG=/tmp/act-buildx \
  --container-options "--volume=\"${PWD}/buildkitd.default.toml:/tmp/act-buildx/buildkitd.default.toml:ro\""
```

The source path is on the Docker daemon host. The destination is inside the runner. Keep the Buildx directory writable for builder state even if the TOML file is mounted read-only. The workflow uses [Buildx's default config discovery](https://docs.docker.com/reference/cli/docker/buildx/create/#buildkitd-config) when it creates the builder.

### Override Docker build arguments locally

Set `LOCAL_BUILD_ARGS` to a comma-separated list of runner environment variable names. For example, put these values in a local `.act.env` file and run `act --env-file .act.env` from the caller repository root.

```dotenv
LOCAL_BUILD_ARGS=APK_REPO,MAVEN_REPO
APK_REPO=https://mirror.example.com/alpine
MAVEN_REPO=https://mirror.example.com/maven
```

To reuse these settings across projects, save the same values in `~/.config/act/build.env` and add the following line to your user profile (`~/.actrc`). Replace the example path with the absolute path to your file.

```text
--env-file /Users/alex/.config/act/build.env
```

With the workflow and build job selected in the project's `.actrc`, run `act` from the repository root. Developers and agents using that user profile pick up the file automatically. A project or command-line `--env-file` replaces the user profile's file for that run.

For a single override on the command line, run:

```sh
act --env LOCAL_BUILD_ARGS=APK_REPO --env APK_REPO=https://mirror.example.com/alpine
```

Each selected local build receives the listed arguments under their original names. A local value replaces a matching component `build-args` entry or supplies a new argument. Other entries such as `PG_VERSION=18` keep their configured values. The Dockerfile must declare and use the corresponding `ARG`. Use only non-secret values because build arguments can appear in logs and image metadata.

Use shell variable names and single-line values. Preparation fails if a listed variable is unset. An explicitly empty value overrides the argument with an empty string. A blank or omitted list preserves the component configuration. The list works with either local selection mode and has no effect on hosted builds.

### Choose the Docker daemon and runner socket

Set `DOCKER_HOST` in the shell to select the daemon that starts `act` containers. Use `--container-daemon-socket` to select the socket that `act` mounts at `/var/run/docker.sock` inside the runner. For a local daemon listening on a custom Unix socket, replace the example path with your socket:

```sh
DOCKER_HOST=unix:///run/user/1000/docker.sock act workflow_dispatch \
  --container-daemon-socket=unix:///run/user/1000/docker.sock
```

Here both settings target the same daemon, so the build and image load use the same Docker engine as `act`. A `DOCKER_HOST` value passed with `act --env` applies inside the runner. Use a host shell assignment, as above, to change the endpoint `act` itself connects to. [Custom Docker engine](https://nektosact.com/usage/custom_engine.html) · [Runner socket mount](https://github.com/nektos/act/blob/v0.2.99/pkg/runner/run_context.go#L105-L133)

### What the local run does

By default, local selection includes commits since the merge base with `origin/main`, staged and unstaged changes, and untracked files that Git does not ignore. Make sure the base ref exists locally, or set `ACT_BASE_REF` to compare against a different local ref. With `LOCAL_BUILD_ALL=true`, the selector skips the diff and needs no base ref.

The Helm precheck still runs. After selection, `skip-local-build` removes opted-out components. Buildx builds the remaining images for `linux/amd64` with layer caching disabled and loads them into the local Docker daemon using the `:local` tag. Local runs skip QEMU setup, GHCR login and publishing, extra tags, OCI label generation, and Docker build record uploads.
