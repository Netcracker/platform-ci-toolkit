ARG IMAGE=ghcr.io/netcracker/helm-precheck:main@sha256:a8bec6d79bb95aa4fc1538862f90f5107942d9a63a80721f1e135e06ff0af5ed
FROM ${IMAGE}

ARG WORKSPACE=/workspace
ARG HELM_LINT_EXTRA_ARGS
ARG HELM_TEMPLATE_EXTRA_ARGS
ARG KUBECONFORM_EXTRA_ARGS

WORKDIR ${WORKSPACE}
RUN --mount=type=bind,target=. ["/usr/local/bin/helm-lint.sh", "."]
