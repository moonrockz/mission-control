# Tasks

Start after pull request #315 is on `main` and after the adversarial review of this change.

## 1. A maintainer sees each decision and its reason in one plan

- [ ] 1.1 Save the refusals and selected jobs of the current script for each input combination of PLAN-5 as a fixture. Test that the fixture has each refusal type at least one time.
- [ ] 1.2 Add `ReleaseRequest`, `ReleasePlan`, `ReleaseChecks` and `authorize` beside the current code. Test the table of PLAN-1 and each scenario of "One decision for each release check".
- [ ] 1.3 Compare `authorize` with the fixture. List each expected difference with its reason in the test.

## 2. The workflow and the gate share one format

- [ ] 2.1 Write and read the plan document and the job table. Test the round trip, an unknown format, an unknown field and a missing field.
- [ ] 2.2 Get the expected result of each job from the plan. Test the laws of PLAN-5, a changed decision and an unknown job.
- [ ] 2.3 Write the audit record from the plan. Test each decision, a dry run and a second administrator.

## 3. The Release workflow follows the plan

- [ ] 3.1 Change the outputs and the job conditions of `release.yml`, and connect `run_plan` and `run_gate` to the new code in the same commit.
- [ ] 3.2 Add the rule about the entry of the own job to `release-dependency-guards`, with a valid fixture and a defect fixture. Compare the keys of the table with the jobs of `release.yml`.
- [ ] 3.3 Remove `ReleaseOverrides`, the old plan types, the old outputs and the code that only the parity test uses. Keep the fixture.
- [ ] 3.4 Update `docs/guides/release-process.md`.

## 4. The change is safe to release with

- [ ] 4.1 Run three dry runs on the branch: all checks, `reuse_run_id`, and `channel=preview`. Record for each run which jobs ran and the audit record.
- [ ] 4.2 Complete a code review and an adversarial review of the waiver path and the gate. Fix the findings before the merge.
