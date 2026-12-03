# Helm precheck image

A minimal, standalone image that runs the Helm chart precheck — `helm lint` followed by `helm template` + `kubeconform` (including per-chart CRD schema validation and `value-profiles/` support) — directly against a checked-out repository. No Super-Linter, `skillcheck`, Go toolchain, or `make` required.

It is published as `ghcr.io/netcracker/helm-precheck` and shares its validation logic (`linter/scripts/helm-lint.sh`) with the `linter` image's `lint-helm` target, so behavior is identical whichever image a consumer uses.

## What it checks

Every directory containing a `Chart.yaml` under the mounted/checked-out repository:

- `helm lint` on the chart.
- `helm template` rendered output validated with `kubeconform`, once per `<chart>/value-profiles/*.yaml` (or `.yml`) when present, otherwise once with default values.
- Instances of CRDs the chart ships under its own `<chart>/crds/` are validated structurally (schema generated with `openapi2jsonschema`), instead of being skipped.
- Charts vendored under another chart's `charts/` directory (via `helm dependency update`) are skipped — they are already covered by their parent chart's check.

The container's default command (`CMD ["."]`) scans the directory it is run from. Exit code is non-zero if any chart fails any check.

Env knobs, forwarded straight to the underlying tools: `HELM_LINT_EXTRA_ARGS`, `HELM_TEMPLATE_EXTRA_ARGS`, `KUBECONFORM_EXTRA_ARGS`.

## GitLab CI

Internal GitLab CI runners cannot pull from `ghcr.io` directly; use the internal registry mirror, same as the `linter` image (see `linter/docs/usage.md`):

```yaml
Helm Precheck:
  stage: linter
  image:
    name: artifactorycn.netcracker.com:17152/netcracker/helm-precheck:latest
    # GitLab's docker executor runs `script` via its own shell inside the
    # container, so the image's own ENTRYPOINT (a one-shot check that would
    # otherwise exit immediately) must be disabled, same as the linter image.
    entrypoint: [""]
  script:
    - /usr/local/bin/helm-lint.sh "$CI_PROJECT_DIR"
```

## GitHub Actions

```yaml
jobs:
  helm-precheck:
    runs-on: ubuntu-latest
    container:
      image: ghcr.io/netcracker/helm-precheck:latest
      # Same reason as the GitLab example: disable the one-shot ENTRYPOINT so
      # the container stays up for the step to run inside it.
      options: --entrypoint=""
    steps:
      - uses: actions/checkout@v4
      - name: Run Helm precheck
        run: /usr/local/bin/helm-lint.sh "$GITHUB_WORKSPACE"
```

A `container:` job's working directory is already the checkout, so `helm-lint.sh "$GITHUB_WORKSPACE"` scans the whole repository.

## Local usage

```bash
docker run --rm -v "$(pwd)":/work -w /work ghcr.io/netcracker/helm-precheck:latest
```
