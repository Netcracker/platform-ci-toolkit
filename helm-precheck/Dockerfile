# syntax=docker/dockerfile:1

# Minimal standalone image for the Helm precheck (helm lint + helm template +
# kubeconform, including per-chart CRD schema generation), usable directly in
# a GitLab CI `image:` or GitHub Actions `container:` job without the full
# common linter image, Super-Linter, or make.

ARG HELM_IMAGE=alpine/helm:4.3.0@sha256:377d0fc44fb5513cc6efd7b04e5a44d732fa82df2389aa03097f1aa0e103a731
# Same pinned digest as linter/Dockerfile's OPENAPI2JSONSCHEMA_IMAGE build
# arg - bump both together, see openspec/changes/add-helm-precheck-image.
ARG KUBECONFORM_IMAGE=ghcr.io/yannh/kubeconform:v0.8.0@sha256:5103f6f5e89061728aad4ad5a250627dd0fc9b2a92eb876f3762677a4222f9e0

FROM ${HELM_IMAGE} AS helm
FROM ${KUBECONFORM_IMAGE} AS kubeconform

FROM alpine

LABEL org.opencontainers.image.source="https://github.com/netcracker/platform-ci-toolkit"
LABEL org.opencontainers.image.description="Standalone Helm chart precheck (helm lint + helm template + kubeconform)"

# bash: helm-lint.sh needs bash arrays/mapfile. findutils: GNU find, so -L
# behaves the same as it does in the (BusyBox-based) linter image. coreutils:
# GNU mktemp - BusyBox's mktemp (Alpine's default) has no --suffix option,
# which helm-lint.sh relies on so kubeconform sees a .yaml-suffixed input.
RUN apk add --no-cache bash findutils coreutils

COPY --from=helm /usr/bin/helm /usr/local/bin/helm
COPY --from=kubeconform /kubeconform /usr/local/bin/kubeconform
COPY --from=kubeconform /openapi2jsonschema /usr/local/bin/openapi2jsonschema
COPY --chmod=755 linter/scripts/helm-lint.sh /usr/local/bin/helm-lint.sh

ENTRYPOINT ["/usr/local/bin/helm-lint.sh"]
CMD ["."]
