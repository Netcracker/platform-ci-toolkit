# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

# Minimal standalone image for the Helm precheck (helm lint + helm template +
# kubeconform, including per-chart CRD schema generation), usable directly in
# a GitLab CI `image:` or GitHub Actions `container:` job.

ARG HELM_IMAGE=alpine/helm:4.3.3@sha256:13e3851111e121f6026f11acfc46417def4a7396afccb4e60c9e3701318083ac
ARG KUBECONFORM_IMAGE=ghcr.io/yannh/kubeconform:v0.8.0@sha256:5103f6f5e89061728aad4ad5a250627dd0fc9b2a92eb876f3762677a4222f9e0
ARG YQ_IMAGE=mikefarah/yq:4.55.1@sha256:fa87b3ad7c976c0bed64906caf15d7038da29b47d70259a613aa7694de6dc71b

# kubeconform's `-schema-location default` is not a local catalog - it is an
# alias for fetching each schema over HTTPS from
# raw.githubusercontent.com/yannh/kubernetes-json-schema. Networks that only
# allowlist specific registries silently drop that traffic, so kubeconform
# hangs instead of failing fast. Vendor the schema set this image's build
# host can reach (GitHub Actions runners have open internet) so validation
# never depends on reaching GitHub at lint time.
ARG GIT_IMAGE=alpine/git@sha256:722ae3d0512ccb8e44e3385f97e1e5714300cc08948250181e9213711d4dd17e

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

FROM alpine@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e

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
