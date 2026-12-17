ARG IMAGE=ghcr.io/netcracker/helm-precheck:main@sha256:ed7765cfd5601bcd7d91ed2cfe9fb8720e4c4a959a9d593eef49a8059b6e4e50
FROM ${IMAGE}

ARG WORKSPACE=/workspace
ARG HELM_LINT_EXTRA_ARGS
ARG HELM_TEMPLATE_EXTRA_ARGS
ARG KUBECONFORM_EXTRA_ARGS

WORKDIR ${WORKSPACE}
RUN --mount=type=bind,target=. ["/usr/local/bin/helm-lint.sh", "."]
