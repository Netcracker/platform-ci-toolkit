# Helm Precheck

A minimal, standalone image that runs the Helm chart precheck — `helm lint` followed by `helm template` + `kubeconform` (including per-chart CRD schema validation and `value-profiles/` support) — directly against a checked-out repository.

## What it checks

Every directory containing a `Chart.yaml` under the mounted/checked-out repository (vendored dependency charts under a parent chart's own `charts/` directory are skipped):

- `helm lint`
- `helm template`, once per `value-profiles/*.yaml`/`*.yml` file if present, otherwise once with default values
- the rendered manifests validated with `kubeconform -strict`, including a JSON schema generated from each chart's own CRDs (`<chart>/crds/`)
- no `Role` or `ClusterRole` has `*` in `apiGroups`, `resources` or `verbs` (see [RBAC wildcard check](#rbac-wildcard-check))

Env knobs, forwarded straight to the underlying tools: `HELM_LINT_EXTRA_ARGS`, `HELM_TEMPLATE_EXTRA_ARGS`, `KUBECONFORM_EXTRA_ARGS`.

## RBAC wildcard check

Roles and ClusterRoles must list the exact API groups, resources and verbs they need. For every value profile (or the default values), the precheck scans the `helm template` output — including subcharts, and whatever comes from values, `include` or helpers — and reports each `*` in `apiGroups`, `resources` or `verbs`, written as a block list (`- "*"`) or a flow list (`["*"]`):

```text
[platform-ci-toolkit] === RBAC wildcard check: /ws/redis-operator/charts/helm/redis-operator (value-profiles/aws.yaml) ===
[platform-ci-toolkit] value-profiles/aws.yaml: Role/ClusterRole rules with * in apiGroups, resources or verbs; list the exact values instead:
  redis-operator/templates/role.yaml: kind=Role name=dbaas-redis-operator field=rules[0].resources line: - '*'
  redis-operator/templates/role.yaml: kind=Role name=dbaas-redis-operator field=rules[2].resources line: - '*'
```

Each finding has the profile that produced it, the template it was rendered from, the kind, the rendered name, the rule index and field, and the line content. The parser lives in [`scripts/rbac-wildcards.awk`](scripts/rbac-wildcards.awk).

Any finding fails the precheck; the check cannot be skipped. A pipeline gets it by running the image as shown below, with no extra setup.

## GitHub Actions

The reusable `docker-buildx.yml` workflow runs this check automatically via the `.github/actions/helm-precheck` composite action. To run it directly in a job instead:

```yaml
jobs:
  helm-precheck:
    runs-on: ubuntu-latest
    container:
      image: ghcr.io/netcracker/helm-precheck:latest
      options: --entrypoint=""
    steps:
      - uses: actions/checkout@v4
      - run: /usr/local/bin/helm-lint.sh "$GITHUB_WORKSPACE"
```

## GitLab CI

```yaml
Helm Precheck:
  stage: linter
  image:
    name: ghcr.io/netcracker/helm-precheck:latest
    # GitLab's docker executor runs `script` via its own shell inside the
    # container, so the image's own ENTRYPOINT (a one-shot check that would
    # otherwise exit immediately) must be disabled.
    entrypoint: [""]
  script:
    - /usr/local/bin/helm-lint.sh "$CI_PROJECT_DIR"
```

## Local usage

```sh
docker run --rm -v "$(pwd):/workspace" -w /workspace ghcr.io/netcracker/helm-precheck:latest
```
