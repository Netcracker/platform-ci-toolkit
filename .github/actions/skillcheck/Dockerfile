FROM ghcr.io/netcracker/skillcheck:0.3.0

WORKDIR /work
RUN --mount=type=bind,target=/work \
    --mount=type=secret,id=skill_paths,required=true,mode=0444 \
    set -eu; \
    set --; \
    while IFS= read -r -d '' path; do set -- "$@" "$path"; done < /run/secrets/skill_paths; \
    test "$#" -gt 0; \
    exec /usr/local/bin/skillcheck "$@"
