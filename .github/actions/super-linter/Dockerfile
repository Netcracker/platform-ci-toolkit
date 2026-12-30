ARG IMAGE
FROM ${IMAGE}

ARG LINTER_FULL_SCAN
ARG LINKED_GIT_DIR
WORKDIR /github/workspace
# BuildKit discards writes to the workspace mount when the step ends.
RUN --mount=type=bind,target=/github/workspace,rw \
    --mount=type=bind,from=git-metadata,target=/github/git-metadata \
    --mount=type=bind,from=scan-inputs,target=/github/scan-inputs \
    if [ -n "$LINKED_GIT_DIR" ]; then \
        export GIT_DIR="/github/git-metadata/$LINKED_GIT_DIR"; \
        export GIT_WORK_TREE="$PWD"; \
    fi; \
    GITHUB_WORKSPACE="$PWD" DEFAULT_WORKSPACE="$PWD" \
        LINTER_RUNTIME=working-tree \
        /usr/local/bin/run.sh < /github/scan-inputs/changed-files.json
