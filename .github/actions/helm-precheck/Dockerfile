ARG IMAGE=ghcr.io/netcracker/helm-precheck:main@sha256:1263807544863832de1fc0d1c54c856bfab733767c578a14e09ff5b4f134f578
FROM ${IMAGE}

ARG WORKSPACE=/workspace
ARG HELM_LINT_EXTRA_ARGS
ARG HELM_TEMPLATE_EXTRA_ARGS
ARG KUBECONFORM_EXTRA_ARGS

WORKDIR ${WORKSPACE}
RUN --mount=type=bind,target=. ["/usr/local/bin/helm-lint.sh", "."]
