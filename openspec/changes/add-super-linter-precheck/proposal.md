# Proposal

## Why

Projects such as Qubership Kafka carry their own Super-Linter workflow and fetch shared rules from a moving branch on each run. The toolkit can reuse the image packaging from `common_linter_integration` so GitHub Actions and other CI systems such as GitLab can use the same versioned defaults and linter binaries.

## What Changes

- Reuse the runnable common-linter image packaging with one source for the bundled rules and default environment file.
- Use the published image from a GitHub composite action and verify the shared wrapper with GitLab full-scan settings.
- Enable Super-Linter by default in Project Prechecks and keep `full_scan` defaulting to `false`. Callers can pass `super-linter: false` when upgrading their toolkit pin to retain their existing build gates.
- Use `.ci/linters/` and `.ci/super-linter.env` as the sole project override paths. Projects adopting the action move their legacy configuration to these locations and keep their existing rule filenames and Super-Linter filters.
- Share Git change discovery with the Docker component selector so local lint can see committed branch changes, staged and unstaged edits, and non-ignored untracked files.

## Capabilities

### New Capabilities

- `super-linter-precheck` provides image-backed repository lint with shared defaults and project overrides on GitHub, GitLab, and under `act`.

### Modified Capabilities

## Impact

The toolkit change affects the common-linter image, its build configuration, and the GitHub action and prechecks workflow. GitLab projects can use the image in their own lint jobs. The Docker selector continues to emit the same component matrix and platform outputs. The migration skill and Kafka workflow migration are separate follow-up work.
