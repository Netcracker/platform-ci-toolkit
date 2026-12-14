FROM ghcr.io/netcracker/skillcheck@sha256:121a0a2a86bf4de6ecfd852e8a17660727d7d1cc940108f42a1ee65598fcf4c2

WORKDIR /work
RUN --mount=type=bind,target=/work \
    --mount=type=secret,id=skill_paths,required=true,mode=0444 \
    set -eu; \
    set --; \
    while IFS= read -r -d '' path; do set -- "$@" "$path"; done < /run/secrets/skill_paths; \
    test "$#" -gt 0; \
    exec /usr/local/bin/skillcheck "$@"
