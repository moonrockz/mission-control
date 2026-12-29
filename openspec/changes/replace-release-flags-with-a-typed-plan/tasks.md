# Tasks

Start after pull request #315 is on `main` and after the adversarial review of this change.

## 1. The current rules are functions that a test can call

- [ ] 1.1 Move the decisions of `run_plan` and `run_gate` into pure functions with no other change. Test that each refusal type of the script occurs at least one time.
- [ ] 1.2 Add the model of PLAN-6 as a test. Show that it gives the recorded results of the reuse run, the cancelled builder and the publication of v0.20.0, and that it finds the fault that #315 corrected.

## 2. A maintainer sees each decision and its reason in one plan

- [ ] 2.1 Add `ReleaseRequest`, `ReleasePlan`, `ReleaseChecks` and `authorize` beside the current code. Test the tables of PLAN-1 and each scenario of "One decision for each release check".
- [ ] 2.2 Add the parity test of PLAN-5 for the plan. List each expected difference with its reason in the test.

## 3. The workflow and the gate share one format

- [ ] 3.1 Write and read the plan document and the `run` table. Test the round trip, an unknown format, an unknown field and a missing field.
- [ ] 3.2 Get the expected result of each job from the plan. Test the laws of PLAN-5, a changed decision, a promotion, nothing to release and an unknown job.
- [ ] 3.3 Extend the parity test to the gate, with one changed decision, `run` entry, text output or member of `needs` at a time.
- [ ] 3.4 Write the audit record from the plan. Test each decision, a waiver that is not necessary, a dry run and a second administrator.

## 4. The Release workflow follows the plan

- [ ] 4.1 Change the outputs and conditions of `release.yml` to the tables of PLAN-3, and connect `run_plan` and `run_gate` to the new code in the same commit. Run each case of PLAN-6 with the new conditions.
- [ ] 4.2 Add the condition forms and the declared outputs to `release-dependency-guards`, with a valid fixture and a defect fixture for each rule. Replace the fixed texts for `release.yml` in `ci_scope.feature`.
- [ ] 4.3 Update `docs/guides/release-process.md`.

## 5. The change is safe to release with

- [ ] 5.1 Run three dry runs on the branch: all checks, `reuse_run_id`, and `channel=preview`. Compare the jobs that ran with the model, and record each audit record.
- [ ] 5.2 Complete a code review and an adversarial review of the waiver path, the promotion path and the gate, with the parity test in the diff. Fix the findings.
- [ ] 5.3 Remove `ReleaseOverrides`, the old plan types, the old outputs and the parity comparison. Keep the small fixture, the laws and the model.
