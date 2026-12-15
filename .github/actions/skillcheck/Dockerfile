FROM ghcr.io/netcracker/skillcheck@sha256:0a6a8096304969f52bf8029dddd256ce1121fe47ffd30509883f83fb79c7c9c4

WORKDIR /work
RUN --mount=type=bind,target=/work \
    --mount=type=secret,id=skill_paths,required=true,mode=0444 \
    set -eu; \
    set --; \
    while IFS= read -r -d '' path; do set -- "$@" "$path"; done < /run/secrets/skill_paths; \
    test "$#" -gt 0; \
    exec /usr/local/bin/skillcheck "$@"
