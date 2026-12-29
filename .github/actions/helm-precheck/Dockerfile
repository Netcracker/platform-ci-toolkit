ARG IMAGE=ghcr.io/netcracker/helm-precheck:main@sha256:25120553032d60154ad36da960efac32bcafe21271e55286e024bab6b85bc8a2
FROM ${IMAGE}

ARG WORKSPACE=/workspace
ARG HELM_LINT_EXTRA_ARGS
ARG HELM_TEMPLATE_EXTRA_ARGS
ARG KUBECONFORM_EXTRA_ARGS

WORKDIR ${WORKSPACE}
RUN --mount=type=bind,target=. ["/usr/local/bin/helm-lint.sh", "."]
