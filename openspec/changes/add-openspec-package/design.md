# Design

## Context

See proposal.md - Why. OpenSpec (`Fission-AI/OpenSpec`) ships its skills as plain files under
`skills/<name>/SKILL.md` in its own repo, with no `apm.yml` of its own. `apm-cli` (already used in this repo
via its own `apm.yml`/`apm.lock.yaml`) supports installing a path inside another repo as a "virtual
subdirectory" dependency, and separately can auto-detect a whole repo as a `SKILL_BUNDLE` (nested
`skills/<name>/SKILL.md`) that installs every skill under `skills/`. The repo already has a `renovate.json`
extending several `Netcracker/renovate-config` presets, but not the `apm` one.

## Goals / Non-Goals

**Goals:**
- Install exactly the 7 OpenSpec skills this repo's workflow uses, not the other 6 skills currently in
  `Fission-AI/OpenSpec/skills` (e.g. `openspec-onboard`, `openspec-new-change`).
- Keep these pins visible to and updatable by Renovate.
- Pin immutably (commit, not a movable tag).

**Non-Goals:**
- Publishing this repo's own skills as an APM package (not relevant - this repo only consumes).
- Changing how Renovate automerges other dependency types in `renovate.json`.

## Decisions

- **Per-skill virtual-subdirectory entries, not a whole-repo `SKILL_BUNDLE` pin.** `apm-cli`'s `SKILL_BUNDLE`
  auto-detection only triggers against the bare repo root and then installs *every* skill under `skills/`;
  it does not support pointing at the `skills/` directory itself as a short-hand for "all skills," and there
  is no narrower bundle boundary than the repo root. Since only 7 of the 13 skills in `Fission-AI/OpenSpec`
  are wanted, each is declared as its own `owner/repo/skills/<name>#<ref>` entry.
- **String-form dependency entries, not APM's object form (`- git: … / path: … / ref: …`).** Renovate's
  built-in `apm` manager (`lib/modules/manager/apm` in renovatebot/renovate) parses `dependencies.apm` as an
  array of plain strings only; a non-string (object) entry is silently dropped from extraction, so it would
  never be proposed for update. Object form was rejected for this reason even though it would otherwise read
  more naturally for a multi-skill, single-ref dependency.
- **Commit SHA with a trailing `# <tag>` comment, not a bare tag.** A tag is mutable on GitHub; the commit it
  points to is not. Renovate's `apm` manager recovers the tag from the trailing comment to bump the tag
  alongside the SHA (mirrors how `uses: owner/action@<sha> # v4` is handled for GitHub Actions).
- **Extend the existing `renovate.json` with the `Netcracker/renovate-config:apm` preset** rather than adding
  a separate Renovate config file, so these dependencies are grouped and labeled consistently with how
  other Netcracker repos manage APM dependencies.
- **Put the pins in `agent-packages/openspec/apm.yml`, not the repo-root `apm.yml`, and have the root depend
  on it via a local `path:` dependency.** `apm`'s dependency resolver walks a dependency's own
  `dependencies.apm` transitively (not its `devDependencies`), so any repo that depends on
  `Netcracker/platform-ci-toolkit` as a whole would already inherit these 7 skills from a flat root
  `apm.yml`. But a flat root manifest is an all-or-nothing unit: a consumer can only take the entire
  `platform-ci-toolkit` repository, including whatever unrelated packages it accumulates later. Splitting
  into `agent-packages/<name>/` (the same layout `ci-tools.git` and `qubership-ai-packages` already use for
  their multi-package repos) lets a consumer instead depend on
  `Netcracker/platform-ci-toolkit/agent-packages/openspec#<sha>` for just this one package, with the same
  string-form, SHA+tag-comment, transitive-dependency mechanics - `agent-packages/openspec/apm.yml` is
  itself a nested `APM_PACKAGE`, detected and resolved the same way whether reached directly or as a virtual
  subpath. The local `path:` dependency from the root keeps this repo's own Claude Code session installing
  the same skills it did before the split.

## Risks / Trade-offs

- [The repo's own `packageRules` entry automerges `minor`/`patch`/`pin`/`digest`/`pinDigest` updates with no
  `matchDepTypes` restriction, which runs *after* the `apm` preset's rules and therefore overrides that
  preset's `automerge: false` for `depType: apm`.] → Accepted as-is for this change: skill content updates
  will automerge like other dependency bumps in this repo. Not fixed here because it is an existing,
  deliberate repo-wide policy choice, not something introduced by this change.
- [Upstream `Fission-AI/OpenSpec` could rename or remove one of the 7 pinned skill subdirectories in a
  future release.] → Renovate would then fail to resolve the new ref for that entry, surfacing as a failed
  or stalled update PR rather than a silent break - no mitigation needed beyond normal PR review.
