ARG IMAGE=ghcr.io/netcracker/helm-precheck:main@sha256:1f2764d528e8db1a15da8d9e3470ff39805370c175da4a9bc9287739f65ff147
FROM ${IMAGE}

ARG WORKSPACE=/workspace
ARG HELM_LINT_EXTRA_ARGS
ARG HELM_TEMPLATE_EXTRA_ARGS
ARG KUBECONFORM_EXTRA_ARGS

WORKDIR ${WORKSPACE}
RUN --mount=type=bind,target=. ["/usr/local/bin/helm-lint.sh", "."]
