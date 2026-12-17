ARG IMAGE=ghcr.io/netcracker/helm-precheck:main@sha256:1403227e95b2e7a76176cb37176a6068b605d00fefd841ef36a6ee29ec9714c6
FROM ${IMAGE}

ARG WORKSPACE=/workspace
ARG HELM_LINT_EXTRA_ARGS
ARG HELM_TEMPLATE_EXTRA_ARGS
ARG KUBECONFORM_EXTRA_ARGS

WORKDIR ${WORKSPACE}
RUN --mount=type=bind,target=. ["/usr/local/bin/helm-lint.sh", "."]
