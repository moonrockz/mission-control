# Tasks

## 1. Leadership and personal priorities

- [x] 1.1 Add the vocabulary and reviewed scoped roles. Verify direct write refusal, stale and invalid edits, file recovery, role identifiers and round trips.
- [x] 1.2 Add seven persona choices to both clients and verify priorities and existing saved choices.

## 2. People

- [x] 2.1 Add navigation, directory, teams, organization, roles and responsibilities. Verify projectless entry, shared edits, read-only review context and personal boundaries.
- [x] 2.2 Update guides and screenshots, regenerate the bundle and run the affected unit, law, acceptance and browser checks.

## Verification

Before the branch update, Linux checks passed for lint, validation, the site, affected packages and laws, both CLI launch targets and all three browser engines. The 731 server and CLI tests passed together after earlier worker and trigger timing failures during concurrent builds. The native launch suite passed with a stripped test helper after the debug helper exceeded the size limit and the responsiveness check missed its deadline.

After the update to `165b5c12`, a regression test reproduced a lost section selection during a directory read. It now checks that a user can switch sections during the read, see an error after a failed read and retry in the selected section. The test and all 686 web and law tests passed. The CLI trial saved all four roles on one Individual without adding a membership.

Use the round-trip law and server tests for role changes. They exercise the serialized data, group lookup and stale edits that an interface declaration alone cannot check.

Local browser checks use a debug CLI. The Linux job `test-browser` must verify the updated bundle with WebKit and the release CLI. The job `smoke-tests-linux` covers release launch checks. Full workspace builds and tests remain with `build`, `build-portable`, `test` and `test-portable`. The other default jobs cover scripts, Rego, the site and validation.

## Workflow follow-up

- Follow AGENTS.md for review and archive.
