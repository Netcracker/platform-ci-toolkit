# Tasks

## 1. Add skill validation to Project Prechecks

- [x] 1.1 Verify a published `ghcr.io/netcracker/skillcheck` digest and run it against the authored Mistral bundle at `agent-packages/troubleshoot-qubership-mistral/.apm/skills`. Record the digest, validator output, and exit status for use in CI.
  - Verified `sha256:121a0a2a86bf4de6ecfd852e8a17660727d7d1cc940108f42a1ee65598fcf4c2` on linux/amd64 against Mistral commit `2ebd6a0c99998aa1a715e41d7dcfcd58c5c8bbe1`. Output was `PASS  troubleshoot-qubership-mistral` and `Summary: 1 skill checked, 1 valid, 0 failed, 0 skipped, 0 problems`. Exit status 0.
- [x] 1.2 Add the optional `skill-paths` input and independent skillcheck job to `.github/workflows/prechecks.yml`. Use the verified image digest. Validate workflow syntax and exercise omitted, blank, multiple, and space-containing inputs, invalid and out-of-checkout paths, and deletion pushes. Confirm that Helm precheck still runs as before.
- [x] 1.3 Update `docs/build.md` and `skill-validator/README.md` with the optional input, a caller example, and the build gate. Document local invocation through the caller's `.actrc`. Verify the links and that the example uses an input declared by the reusable workflow.

## 2. Adopt and verify the skill check in Mistral

- [x] 2.1 Once the toolkit revision is available to GitHub Actions, update Mistral's `.github/workflows/build.yml` to pass the authored bundle path and use that revision for both reusable workflows. Validate the YAML and confirm the build still uses `needs: prechecks` with the existing triggers and publishing settings.
- [x] 2.2 In an isolated Mistral checkout, preserve the project's existing `.actrc` and use a fixture change that selects at least one Docker component. Run `act` with the configured runner and Docker daemon. Confirm both published validators read the caller's files and pass. Verify Buildx builds the selected component and loads its image into the local daemon.
  - Plain `act` exited 0. Both published validators passed before Buildx built the operator transfer component. Docker inspection confirmed the `linux/amd64` image `ghcr.io/netcracker/qubership-mistral-operator-transfer-img-skillcheck-fixture:local` with digest `sha256:8721f2ecab7436cf381a514fee58d2247c57040bf870cdb3c65d2b80557472f2`. The isolated caller used a local copy of the updated prechecks workflow and a prepopulated cache of pinned GitHub actions.
- [x] 2.3 Keep the same `.actrc` and component change, introduce an invalid skill in the isolated bundle, and rerun `act`. Verify Helm precheck passes, skillcheck reports the invalid skill, the command exits nonzero, and no Buildx job starts. Remove the invalid fixture with the isolated checkout.
  - Plain `act` exited 1. Helm passed for the chart and both value profiles, and skillcheck reported the invalid fixture's missing description. The Buildx workflow never started. The isolated caller used a local copy of the updated prechecks workflow before publication.
