# Platform CI Toolkit

## Workflows

- [Project Prechecks](helm-precheck/README.md#github-actions) validates Helm charts with the reusable prechecks workflow.
- [Project build setup](docs/build.md) shows how to run Helm lint before building container images.
- [Docker Buildx](docs/docker-buildx.md) builds and optionally publishes container images on GitHub Actions and supports local builds with `act`.
