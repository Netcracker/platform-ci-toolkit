# Spec Delta

## Purpose

Provides a curated, versioned, Renovate-tracked set of upstream OpenSpec Claude Code skills to contributors
and CI in this repository, without depending on OpenSpec shipping its own APM package.

## ADDED Requirements

### Requirement: Individually pinned skill dependencies
Each OpenSpec skill this repository uses SHALL be declared as its own dependency entry, pinned to a specific
upstream commit, not to the repository or to the shared `skills/` directory as a whole.

#### Scenario: Only the selected skills are installed
- **WHEN** dependencies are installed from the manifest
- **THEN** only the explicitly declared OpenSpec skills are present under the installed skills directory,
  not every skill available in the upstream repository

#### Scenario: Dependency resolves to an exact commit
- **WHEN** a skill dependency is resolved
- **THEN** it resolves to the exact commit pinned in the manifest, not to a mutable branch or moving tag

### Requirement: Renovate-trackable dependency updates
Each skill dependency entry SHALL be expressed in a form that Renovate's built-in APM manager can parse and
update, so new upstream releases surface as update proposals instead of going unnoticed.

#### Scenario: Upstream release is detected
- **WHEN** the upstream skills repository publishes a new release tag
- **THEN** an update proposal is raised that bumps the pinned commit and its associated version label for
  the affected skill dependency

#### Scenario: Update proposals are grouped
- **WHEN** multiple pinned skill dependencies have upstream updates available at the same time
- **THEN** the update proposals for those dependencies are grouped together rather than raised as
  separate, uncoordinated changes
