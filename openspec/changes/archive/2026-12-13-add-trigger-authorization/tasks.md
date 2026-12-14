# Tasks

## 1. Verify the upstream dependency

- [x] 1.1 Record the merged Moon-Lander revision, consumable package version and JOB-1 coverage on #118. Resolve the real package and compile a consumer on each supported target before enabling production effects.
- [x] 1.2 Bind trusted actors, grantors and resources. Verify a missing provider refuses work and that a profile selection cannot confer authority. Document the host configuration.

## 2. Evaluate current rights

- [x] 2.1 Implement scoped grants, pre-authorization and the four execution policies. Exercise owner-only issuance, in-scope grants, refusal beyond the owner's rights or validity, operation independence, inheritance, prohibitions, tenant and project isolation and separate disclosure in tests/triggers-laws.
- [x] 2.2 Connect observation and dispatch checks. In tests/triggers-acceptance grant, queue, revoke, restart and dispatch on a pinned run. Verify zero effects for denial and unavailable authority. Document the default policy table.

## 3. Decide and audit once

- [x] 3.1 Bind one-use approvals to the exact action, actor, inputs and revisions. Test expiry, simultaneous decisions, replacement and revocation. Verify the definition of Pre-authorization in the dictionary.
- [x] 3.2 Persist ordered evidence outside Git. Test missing storage, unsupported versions, redaction and restricted history. Verify the documented audit example never includes provider data.

## Workflow follow-up

- Record the review and wave gate on [#118](https://github.com/moonrockz/mission-control/issues/118). Tick tasks after the integration branch passes Strict and archive in the campaign archive wave.
