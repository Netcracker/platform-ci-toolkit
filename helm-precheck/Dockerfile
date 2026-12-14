# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

# Minimal standalone image for the Helm precheck (helm lint + helm template +
# kubeconform, including per-chart CRD schema generation), usable directly in
# a GitLab CI `image:` or GitHub Actions `container:` job.

ARG HELM_IMAGE=alpine/helm:4.3.2@sha256:848e0fe16e2dfbc19af48a87c6e046f414b0fe5b61c7552f9070f80de896316b
ARG KUBECONFORM_IMAGE=ghcr.io/yannh/kubeconform:v0.8.0@sha256:5103f6f5e89061728aad4ad5a250627dd0fc9b2a92eb876f3762677a4222f9e0
ARG YQ_IMAGE=mikefarah/yq:4.54.3@sha256:7834187596ad56fd5a81436114e0b0b9dd54c91bb43946d1f7145b2be5f9c3d2

# kubeconform's `-schema-location default` is not a local catalog - it is an
# alias for fetching each schema over HTTPS from
# raw.githubusercontent.com/yannh/kubernetes-json-schema. Networks that only
# allowlist specific registries silently drop that traffic, so kubeconform
# hangs instead of failing fast. Vendor the schema set this image's build
# host can reach (GitHub Actions runners have open internet) so validation
# never depends on reaching GitHub at lint time.
ARG GIT_IMAGE=alpine/git@sha256:ce087d67decd00fb9a8c9207b963500de6bd89f590104ea4eb58e0cd1fff07dc

FROM ${HELM_IMAGE} AS helm
FROM ${KUBECONFORM_IMAGE} AS kubeconform
FROM ${YQ_IMAGE} AS yq

FROM ${GIT_IMAGE} AS k8s-schema
# Sparse, shallow, blobless clone: only the one directory `-strict` mode
# actually uses (kubeconform always resolves `default` to
# master-standalone-strict since helm-lint.sh always passes -strict).
RUN git clone --filter=blob:none --no-checkout --depth 1 \
        https://github.com/yannh/kubernetes-json-schema.git /schema \
    && cd /schema \
    && git sparse-checkout init --cone \
    && git sparse-checkout set master-standalone-strict \
    && git checkout

FROM alpine@sha256:69447917796609cfd4bc55d0e4989e311549510ca3c5ee4eb768e25dce5f78bc

LABEL org.opencontainers.image.source="https://github.com/netcracker/platform-ci-toolkit"
LABEL org.opencontainers.image.description="Standalone Helm chart precheck (helm lint + helm template + kubeconform + RBAC wildcard check)"

# bash: helm-lint.sh needs bash arrays/mapfile. findutils: GNU find, so -L
# follows a symlinked starting path. coreutils: GNU mktemp - BusyBox's
# mktemp (Alpine's default) has no --suffix option, which helm-lint.sh
# relies on so kubeconform sees a .yaml-suffixed input.
RUN apk add --no-cache bash findutils coreutils

COPY --from=helm /usr/bin/helm /usr/local/bin/helm
COPY --from=kubeconform /kubeconform /usr/local/bin/kubeconform
COPY --from=kubeconform /openapi2jsonschema /usr/local/bin/openapi2jsonschema
COPY --from=yq /usr/bin/yq /usr/local/bin/yq
COPY --from=k8s-schema /schema/master-standalone-strict /usr/share/kubernetes-json-schema/master-standalone-strict
COPY --chmod=755 scripts/helm-lint.sh /usr/local/bin/helm-lint.sh

ENTRYPOINT ["/usr/local/bin/helm-lint.sh"]
CMD ["."]
