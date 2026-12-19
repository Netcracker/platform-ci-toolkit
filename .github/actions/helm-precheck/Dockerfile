ARG IMAGE=ghcr.io/netcracker/helm-precheck:main@sha256:623fdaafacc60ab5064f4de5fdee2a8d402479ae31107b0a92231f3f657b0aac
FROM ${IMAGE}

ARG WORKSPACE=/workspace
ARG HELM_LINT_EXTRA_ARGS
ARG HELM_TEMPLATE_EXTRA_ARGS
ARG KUBECONFORM_EXTRA_ARGS

WORKDIR ${WORKSPACE}
RUN --mount=type=bind,target=. ["/usr/local/bin/helm-lint.sh", "."]
