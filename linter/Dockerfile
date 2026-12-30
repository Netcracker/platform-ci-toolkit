FROM ghcr.io/super-linter/super-linter:slim-v9.0.0@sha256:7d0b4d3387deaac975e86e0787c7a05a25d530469b27d74c2b4599ab5800d9e4

LABEL org.opencontainers.image.source="https://github.com/Netcracker/platform-ci-toolkit"
LABEL org.opencontainers.image.description="Super-Linter with shared Project Prechecks configuration"

COPY prechecks/base-linters/ /etc/platform-ci-toolkit/base-linters/
COPY super-linter.env /etc/platform-ci-toolkit/super-linter.env
COPY --chmod=755 run.sh /usr/local/bin/run.sh

ENTRYPOINT ["/usr/local/bin/run.sh"]
