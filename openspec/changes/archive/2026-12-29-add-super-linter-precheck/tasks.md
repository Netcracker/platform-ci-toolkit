# Tasks

## 1. Prepare the implementation branch and package the common-linter image

- [x] 1.1 Create a dedicated `platform-ci-toolkit` implementation branch from the latest `origin/main` in a separate worktree. Verify its starting commit matches the fetched `origin/main` tip and keep the current checkout intact.
- [x] 1.2 Reuse the image packaging from `common_linter_integration` at `b34c78c210e1e8077c6b861cede01b48aff7a0ea` and register the linter component alongside the existing image components. Build from the pinned Super-Linter base. Verify the bundled wrapper, env defaults, and rule files, and confirm the GitHub action uses the published image digest.
- [x] 1.3 Implement per-file rule overrides and whole-file environment selection using `.ci/`. Test bundled defaults, projects with `.ci/` overrides, and projects with legacy `.github/` files both alone and alongside `.ci/` overrides. Verify that legacy settings have no effect, bundled dotfiles resolve, the wrapper leaves project rules untouched, and env values stay out of setup logs.
- [x] 1.4 Verify the shared wrapper using local fixtures for the GitHub workspace and GitLab `CI_PROJECT_DIR`. Check that explicit full scan takes precedence over bundled or project scan defaults and that equivalent settings produce the same findings and exit status.

## 2. Share local change discovery

- [x] 2.1 Extract the Git working-tree change collector and use it from `select-build-components`. Verify the existing inputs and outputs, matrix selection on deletion and rename, and hosted push and PR behavior against the current selector.
- [x] 2.2 Verify the shared collector in a linked Git worktree with a committed branch change, staged and unstaged edits, a deletion, an ignored file, and a non-ignored untracked file. Cover deduplication, filenames containing spaces, an alternate `ACT_BASE_REF`, and a missing base ref.
- [x] 2.3 Wire the local path selector into the linter's file discovery and retain the caller's filters. Verify include and exclude overlap, relative and absolute regex matching, literal filenames with spaces or regex metacharacters, deleted paths, an empty selection, and an explicit local full scan.

## 3. Integrate GitHub

- [x] 3.1 Add the composite action using the common-linter image and wire native GitHub diff modes and `full_scan`. Verify push and PR comparisons, a manual full scan on the default branch, and detection of a failing file using `contents: read`.
- [x] 3.2 Enable the Super-Linter job by default and forward `full_scan` with a default of `false`. Verify changed-file lint with both inputs omitted, suppression with `super-linter: false`, failure propagation, and bypass on releases, tag pushes, and ref deletions.
- [x] 3.3 Document GitHub usage, including how pinned callers can pass `super-linter: false` when upgrading and how eligible jobs otherwise gain a lint gate. Cover the move into `.ci/`, filter precedence, and linked-worktree `act` usage. Verify the examples use the supported paths, inputs, and action reference. Mention that other CI systems, such as GitLab, can run the published image with their own checkout and scan settings.

## 4. Verify end to end

- [x] 4.1 Run the reusable workflow under `act` in a regular clone without `--bind` and in a linked worktree with Git metadata mounted. Verify file-based lint sees committed, staged, unstaged, and untracked changes while honoring project exclusions. Verify a deletion alone does not trigger file lint and a lint failure reaches the caller.
- [x] 4.2 Smoke-test an adopting caller on GitHub and confirm workflow validation, precheck failure propagation, and a successful bypass on a release or tag event. Request independent review of the implementation and rerun affected checks after fixes.

## Workflow follow-up

- Implement a separate skill to migrate legacy Super-Linter rule files and environment settings into `.ci/`.
