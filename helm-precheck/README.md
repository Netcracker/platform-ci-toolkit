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

Roles and ClusterRoles must list the exact API groups, resources and verbs they need. For every chart, the precheck scans the templates of the chart and of its subcharts under `charts/`, and reports each `*` in `apiGroups`, `resources` or `verbs`, written as a block list (`- "*"`) or a flow list (`["*"]`):

```text
[platform-ci-toolkit] === RBAC wildcard check: /ws/redis-operator/charts/helm/redis-operator ===
[platform-ci-toolkit] Role/ClusterRole rules with * in apiGroups, resources or verbs; list the exact values instead:
  redis-operator/charts/helm/redis-operator/templates/role.yaml:12: kind=Role name=dbaas-redis-operator field=resources line: - '*'
  redis-operator/charts/helm/redis-operator/templates/role.yaml:24: kind=Role name=dbaas-redis-operator field=resources line: - '*'
```

Each finding has the template path (relative to the checked directory) and line, the kind, the name as written in the template, the field and the line content.

Any finding fails the precheck; the check cannot be skipped. A pipeline gets it by running the image as shown below, with no extra setup.

## GitHub Actions

The reusable `docker-buildx.yml` workflow runs this check automatically via the `.github/actions/helm-precheck` composite action. Pass the env knobs as workflow inputs:

```yaml
jobs:
  docker:
    uses: Netcracker/platform-ci-toolkit/.github/workflows/docker-buildx.yml@<ref>
    with:
      config-path: .github/docker-build-config.json
      helm-template-extra-args: >-
        --api-versions gateway.networking.k8s.io/v1
        --api-versions networking.k8s.io/v1/Ingress
```

To run the image as a job container instead:

```yaml
jobs:
  helm-precheck:
    runs-on: ubuntu-latest
    container:
      image: ghcr.io/netcracker/helm-precheck:main
      options: --entrypoint=""
      env:
        HELM_TEMPLATE_EXTRA_ARGS: --api-versions gateway.networking.k8s.io/v1 --api-versions networking.k8s.io/v1/Ingress
    steps:
      - uses: actions/checkout@v4
      - run: /usr/local/bin/helm-lint.sh "$GITHUB_WORKSPACE"
```

## GitLab CI

```yaml
Helm Precheck:
  stage: linter
  image:
    name: ghcr.io/netcracker/helm-precheck:main
    # GitLab's docker executor runs `script` via its own shell inside the
    # container, so the image's own ENTRYPOINT (a one-shot check that would
    # otherwise exit immediately) must be disabled.
    entrypoint: [""]
  script:
    - /usr/local/bin/helm-lint.sh "$CI_PROJECT_DIR"
```

## Local usage

```sh
docker run --rm -v "$(pwd):/workspace" -w /workspace ghcr.io/netcracker/helm-precheck:main
```
