ARG IMAGE=ghcr.io/netcracker/helm-precheck:main@sha256:890c4809dfee54a506c6f73e155ed06c13945efb4b96681e1dc7e94f6a262133
FROM ${IMAGE}

ARG WORKSPACE=/workspace
ARG HELM_LINT_EXTRA_ARGS
ARG HELM_TEMPLATE_EXTRA_ARGS
ARG KUBECONFORM_EXTRA_ARGS

WORKDIR ${WORKSPACE}
RUN --mount=type=bind,target=. ["/usr/local/bin/helm-lint.sh", "."]
