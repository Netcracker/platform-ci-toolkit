ARG IMAGE=ghcr.io/netcracker/helm-precheck:main@sha256:25dc27d6823b222ae1fae5b42e90a8520b968f4aae717fe16a1199986d28b559
FROM ${IMAGE}

ARG WORKSPACE=/workspace
ARG HELM_LINT_EXTRA_ARGS
ARG HELM_TEMPLATE_EXTRA_ARGS
ARG KUBECONFORM_EXTRA_ARGS

WORKDIR ${WORKSPACE}
RUN --mount=type=bind,target=. ["/usr/local/bin/helm-lint.sh", "."]
