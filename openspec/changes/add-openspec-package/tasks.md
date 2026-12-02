# Tasks

## 1. Declare the pinned skill dependencies

- [x] 1.1 Add `agent-packages/openspec/apm.yml` with a `dependencies.apm` list of the 7 OpenSpec skills
  (`openspec-propose`, `openspec-explore`, `openspec-apply-change`, `openspec-archive-change`,
  `openspec-update-change`, `openspec-verify-change`, `openspec-sync-specs`), each as
  `Fission-AI/OpenSpec/skills/<name>#<sha>  # <tag>` and verify the file has exactly 7 entries, each
  matching that string form (no object-form `git:`/`path:` entries).
- [x] 1.2 Point the root `apm.yml` at that sub-package with `- path: ./agent-packages/openspec` and verify
  the root manifest declares no other `dependencies.apm` entries.

## 2. Install and lock

- [x] 2.1 Run `apm install` and verify it reports the local `agent-packages/openspec` dependency plus the 7
  transitively-resolved OpenSpec skills, with no errors.
- [x] 2.2 Verify `apm.lock.yaml` records a `resolved_commit` for each of the 7 skills and that
  `.claude/skills/<name>/SKILL.md` exists for each.

## 3. Wire up Renovate tracking

- [x] 3.1 Add `"github>Netcracker/renovate-config:apm"` to `extends` in `renovate.json` and verify
  `npx --package renovate -- renovate-config-validator renovate.json` passes.

## Workflow follow-up

- Archive this change once the implementation is committed and reviewed.
- Verify the archived result: `openspec validate --strict` and `openspec list --specs` show the
  `openspec-skill-provisioning` capability as part of the main specs.
