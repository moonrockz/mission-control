# Tasks

Start after the pull requests #315 and #317 are on `main` and after the adversarial review of this change.

## 1. Tests hold the current behavior of the commands

- [x] 1.1 Add the test of the commands of PLAN-5. It runs `plan` and `gate` as processes with a prepared `gh` and `git`, and records the exit code, the outputs, the audit record and each call. Show that it fails when one lookup is removed.
- [x] 1.2 Move the decisions of `run_plan` and `run_gate` into functions that get each fact through a parameter, with no other change. The test of 1.1 passes without a change. Remove the step in `ci-scope.mbtx` that looks for names in the text of the gate. Test that each refusal type of the script occurs at least one time.
- [x] 1.3 Add the model of PLAN-6 as a test. Show that it gives the recorded results of the reuse run, the cancelled builder and the publication of v0.20.0, and that it finds the faults that #315 and #317 corrected.

## 2. A maintainer sees each decision and its reason in one plan

- [x] 2.1 Add `ReleaseRequest`, `ReleasePlan`, `ReleaseChecks` and `authorize` beside the current code. Test the tables of PLAN-1 and each scenario of "One decision for each release check".
- [x] 2.2 Add the parity test of PLAN-5 for the plan. List each expected difference with its reason in the test.

## 3. The workflow and the gate share one format

- [ ] 3.1 Write and read the plan document and the `run` table. Test the round trip, an unknown format, an unknown field and a missing field.
- [ ] 3.2 Get the expected result of each job from the plan. Test the laws of PLAN-5, a changed decision, a promotion, nothing to release and an unknown job.
- [ ] 3.3 Verify each signed waiver in the gate. Test the six refusals of PLAN-5, a waiver in `unused_waivers`, and an attestation ID that no check uses.
- [ ] 3.4 Extend the parity test to the gate. The old gate is the waiver step and `run_gate`. Change one decision, `run` entry, text output or member of `needs` at a time, and also the purpose, the commit and the version. Test a `needs` object without its empty outputs.
- [ ] 3.5 Write the audit record from the plan. Test each decision, a waiver that is not necessary, a dry run and a second administrator.

## 4. The Release workflow follows the plan

- [ ] 4.1 Change the outputs and conditions of `release.yml` to the tables of PLAN-3, add `binaries`, `build-desktop` and `verify-promotion` to `needs` of `release-ok`, and connect `run_plan` and `run_gate` to the new code in the same commit. Run each case of PLAN-6 with the new conditions. The test of 1.1 has only the listed differences.
- [ ] 4.2 Add the condition forms and the declared outputs to `release-dependency-guards`, with a valid fixture and a defect fixture for each rule. Replace the fixed texts for `release.yml` in `ci_scope.feature`.
- [ ] 4.3 Update `docs/guides/release-process.md`.

## 5. The change is safe to release with

- [ ] 5.1 Complete a code review and an adversarial review of the waiver path, the promotion path and the gate, with the parity test in the diff. Fix the findings.
- [ ] 5.2 Remove `ReleaseOverrides`, the old plan types, the old outputs and the parity comparison. Keep the test of the commands, the small fixture, the laws and the model. Review this removal.
- [ ] 5.3 Do the stub run of PLAN-6 on a temporary branch. Record the jobs that ran, and remove the branch.
- [ ] 5.4 Run four dry runs of the final script on the branch: all checks, `reuse_run_id`, `channel=preview`, and the skip flags with an `attestation_reason`. Compare the jobs that ran with the model, and record each audit record.
