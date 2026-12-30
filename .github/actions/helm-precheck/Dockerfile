ARG IMAGE=ghcr.io/netcracker/helm-precheck:main@sha256:8adb8f4f2d06c955b9b7aac37bab1e852f4e22bb90da1af3003edad555f634f6
FROM ${IMAGE}

ARG WORKSPACE=/workspace
ARG HELM_LINT_EXTRA_ARGS
ARG HELM_TEMPLATE_EXTRA_ARGS
ARG KUBECONFORM_EXTRA_ARGS

WORKDIR ${WORKSPACE}
RUN --mount=type=bind,target=. ["/usr/local/bin/helm-lint.sh", "."]
