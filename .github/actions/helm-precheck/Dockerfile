ARG IMAGE=ghcr.io/netcracker/helm-precheck:main@sha256:a2bf14d79088513017058d6e09ec27cc894be0211023c5150bacbfe4815a6381
FROM ${IMAGE}

ARG WORKSPACE=/workspace
ARG HELM_LINT_EXTRA_ARGS
ARG HELM_TEMPLATE_EXTRA_ARGS
ARG KUBECONFORM_EXTRA_ARGS

WORKDIR ${WORKSPACE}
RUN --mount=type=bind,target=. ["/usr/local/bin/helm-lint.sh", "."]
