ARG IMAGE=ghcr.io/netcracker/helm-precheck:main@sha256:3a25af7cb5abbee5be533bee2fe7808363aff7e295f309e0267251106de8ad5c
FROM ${IMAGE}

ARG WORKSPACE=/workspace
ARG HELM_LINT_EXTRA_ARGS
ARG HELM_TEMPLATE_EXTRA_ARGS
ARG KUBECONFORM_EXTRA_ARGS

WORKDIR ${WORKSPACE}
RUN --mount=type=bind,target=. ["/usr/local/bin/helm-lint.sh", "."]
