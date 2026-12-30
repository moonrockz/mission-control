# Design

## Context

This text describes the code after the pull requests #315 and #317. `scripts/release.mbtx` parses the dispatch inputs into `ReleaseOverrides`, a record with five Boolean skips, an optional reason and an optional run ID. Then the types stop:

| Step | What happens to the reason of a skip |
| --- | --- |
| `run_plan`, waiver | The authority is a separate value (`SkipAuthority`) for the audit text. It is not in the overrides. Only `attestation-actor` has the name of a signer, and no job reads it |
| `run_plan`, `preview` channel | The overrides get `skip_macos: true`, equal to a waiver |
| `run_plan`, promotion | The overrides get all five skips, with no waiver |
| `GITHUB_OUTPUT` | 22 text outputs |
| `release.yml` | Each job combines the outputs again |
| `run_gate` | Parses the outputs and the inputs, and calculates the authority again |

The function `expected_gate_outcome` and the conditions in `release.yml` give the same rule two times. Nothing compares them. `scripts/features/ci_scope.feature` compares some conditions with a fixed text. That test expected the conditions that skipped the verification of reused files, so it protected the fault.

The gate does not verify a signed waiver in `run_gate`. A different step of `release-ok` does that, and only for a `Production` release. For a run with nothing to release, the gate stops with success and does not look at the jobs.

## Goals / Non-Goals

**Goals**

- A reader sees in one value what a run does, and why each check does not run.
- The job conditions, the expected results and the audit record come from this value.
- The gate stays an independent control. It is not weaker for any input.

**Non-Goals**

- No change to the waiver rules, the dispatch inputs or the release files.
- No shared code with `release-tools.mbtx`. Its workflow has only two skips, so it keeps `SmokeOverride`. The two scripts keep the same copy of the administrator check only, and a test compares the copies.

## Decisions

### PLAN-1. One value for the run

```moonbit
enum ReleasePlan {
  NoRelease(String)
  Promotion(ReleasePromotion)
  Candidate(Candidate)
}

struct Candidate {
  purpose : Purpose            // Publish or DryRun
  version : Version
  commit : CommitSha
  channel : ReleaseChannel
  source : ArtifactSource
  checks : ReleaseChecks
  attestation : AttestationId? // The ID of the request, also when no check uses it
  validated_by : CiRunId?
  unused_waivers : Array[(Check, Waiver)]
}

enum ArtifactSource {
  Build
  Reuse(ReuseRunId)
}

struct ReleaseChecks {
  validate : CheckDecision
  browser : CheckDecision
  linux : CheckDecision
  macos : CheckDecision
  windows : CheckDecision
}

enum CheckDecision {
  Run
  CoveredByCi(CiRunId)
  Waived(Waiver)
  Deferred
}

enum Waiver {
  Admin(actor~ : String, reason~ : AttestationReason)
  Signed(attestation~ : AttestationId, signer~ : String, reason~ : AttestationReason?)
}
```

`ReleasePlan` replaces `Plan`, `PromotionRequest` after its verification, and `ReleaseOverrides` after its authorization. A promotion has no checks, so it needs no false skips.

Not every decision is possible for every check. The constructor of `ReleaseChecks` refuses the others with a typed error:

| Check | Run | CoveredByCi | Admin | Signed | Deferred |
| --- | --- | --- | --- | --- | --- |
| `validate` | yes | no | yes | no | no |
| `browser` | yes | yes | yes | no | no |
| `linux` | yes | no | yes | no | no |
| `macos`, `windows` | yes | no | yes | yes | yes |

A CI pass does not skip `validate`. It makes the job shorter, so it is a field of the plan (`validated_by : CiRunId?`) and not a decision.

Two reasons can apply to one check. `authorize` always verifies the waiver first, so a request without permission fails in each case. Then a fact wins over a waiver that is not necessary:

| Facts | Decision | Audit record |
| --- | --- | --- |
| `skip_macos_smoke` on `preview` | `Deferred` | The deferral, and the waiver as "requested, not necessary" |
| `skip_browser`, and CI passed the browsers | `CoveredByCi` | The CI run, and the waiver as "requested, not necessary" |

The plan keeps these waivers in `unused_waivers`. The jobs that run are the same as today.

An attestation ID in the request has three cases:

| Request | Authority |
| --- | --- |
| The ID, and only smoke flags for macOS or Windows | `Signed` for these checks |
| The ID, smoke flags for macOS or Windows, and a different flag | `Signed` for macOS and Windows, and `Admin` for the other checks. The script verifies both |
| The ID, and no smoke flag for macOS or Windows | No check uses the ID. The plan keeps it in `attestation`, so the output `attestation-id` is the same as today |

In the second case `plan` today verifies only the administrator, and the step in `release-ok` refuses a bad attestation after the build. The new `plan` refuses it before the build.

*Alternative:* one enum for each check makes a wrong pair impossible to write. It needs four enums with the same cases and a conversion for each table. One constructor with a table test is easier to read.

### PLAN-2. A request becomes a plan only through authorization

The dispatch inputs become a `ReleaseRequest`. The function `authorize` takes the request and the lookups of the facts (permission of the actor, attestation result, reuse run, CI pass, release state) and gives a `ReleasePlan` or a typed error. It gets the lookups and not the facts, because a refusal must stop the run before the next lookup, as today. The shell supplies the lookups, so a test can supply them too. The skip flags do not leave `ReleaseRequest`.

A signed attestation does not need `attestation_reason`. When the request has one, `Signed` keeps it for the audit record. `AttestationId` refuses control characters, because today an ID that no check uses can write a line to `GITHUB_OUTPUT`. `CommitSha` refuses text that is not a full commit ID.

This is the only step with a typestate idea. More states do not help, because `plan` and the gate are two processes that exchange text.

**Limit:** a script is one file, a script cannot import a package of this repository (`CODING_STANDARDS.md`, cross-platform rules), and MoonBit hides constructors only between packages. So the types show the correct path, but they do not close the other paths. The security control is the gate, which verifies again (PLAN-4), and not the type.

### PLAN-3. Two documents and ten values for the workflow

`plan` writes the document `plan`, which is the plan as compact JSON with the format name `mc-release-plan/1`. A union has the name of its constructor as its one key, as `CODING_STANDARDS.md` says. Only the gate reads it. It also writes the document `run`, a JSON object with the text `run` or `skip` for each job of the workflow. The key is the job ID. These outputs replace or keep the old ones:

| Old output | Consumers | New source |
| --- | --- | --- |
| `version`, `tag`, `commit-sha`, `site-asset`, `channel` | Steps and a job name | Stays |
| `channel-grade` | `release` (`--prerelease`), `record-release` | Stays |
| `publish-mooncakes` | `record-release` step; conditions of `publish` and `release` | Stays for the step. The conditions read `run` |
| `reuse-run-id` | 16 step expressions of `build`; four conditions | Stays for the steps. The conditions read `run` |
| `attestation-id` | `verify-promotion`, `promote`, `release-ok` | Stays. It comes from `attestation` of the candidate, or from the promotion |
| `ci-ok-run-id` | `validate` steps | Stays. It is empty without a CI pass |
| `ci-ok-passed` | `validate` steps | `ci-ok-run-id != ''` |
| `release`, `dry_run`, `promote` | Conditions, gate | `run`, `plan` |
| `skip-validate`, `skip-browser`, `skip-linux-smoke`, `skip-macos-smoke`, `skip-windows-smoke` | Conditions, two `build` steps, gate | `run`, `plan`. The `build` steps for the extension project read the entries of the jobs that use it |
| `ci-browser-passed`, `ci-browser-run-id` | `test-browser`, gate | `run`, `plan` |
| `attestation-actor` | None | Goes away |

The step in `release-ok` that verifies the signed waiver moves into the gate script (PLAN-4). Each document repeats the reason of a waiver, and Linux limits one environment variable to 128 KiB. So `attestation_reason` has a maximum of 1000 characters.

In the conditions below, `RUN` is short for `fromJSON(needs.plan.outputs.run)`, and each job condition after `plan` starts with `!cancelled()` when it needs more than `plan`:

| Job | Condition |
| --- | --- |
| `validate`, `test-browser`, `binaries`, `build-desktop`, `site`, `verify-promotion` | `RUN.<job> == 'run'` |
| `build` | `!cancelled() && needs.plan.result == 'success' && RUN.build == 'run'`, and for each builder: result `success`, or result `skipped` and `RUN.<builder> == 'skip'` |
| The seven smoke and verify jobs | `!cancelled() && needs.build.result == 'success' && RUN.<job> == 'run'` |
| `release-ok` | `always()` and the test for the first push, as today. It reads no entry |
| `publish` | `!cancelled() && needs.release-ok.result == 'success' && RUN.publish == 'run'`, and `verify-promotion`: result `success`, or result `skipped` and `RUN.verify-promotion == 'skip'` |
| `release` | `!cancelled() && needs.build.result == 'success' && needs.release-ok.result == 'success' && RUN.release == 'run'`, and `publish`: result `success`, or result `skipped` and `RUN.publish == 'skip'` |
| `record-release` | `!cancelled() && needs.release.result == 'success' && RUN.record-release == 'run'` |
| `promote` | `!cancelled() && needs.publish.result == 'success' && RUN.promote == 'run'` |

- **Text and not Booleans.** GitHub compares values loosely: a missing key and `false` are both 0, so `RUN.publish == false` accepts a missing key. A missing key is not equal to `'run'` or `'skip'`. So a missing entry never starts a job and never excuses a skipped one.
- **The entry of another job** has two uses: a job condition accepts that a job in `needs` was skipped by the plan, and two `build` steps make the extension project only for a job that uses it.
- `needs.<job>.result` or the implicit `success()` comes before `fromJSON`. After a failed `plan` the output is empty, and GitHub stops at the first false part.
- GitHub removes an output that contains the text of a secret. Without `run` no job starts. Without `plan` the builds start, and then the gate fails and nothing is published.

`release-dependency-guards` compares these forms with `release.yml`. It also fails for an output that a job reads and `plan` does not declare.

*Alternative:* keep the 22 outputs and calculate them from the plan. The conditions stay different for each job, and the check can compare only a part of them.

### PLAN-4. The gate verifies again, for each kind of plan

The gate does these steps:

1. Read the `plan` document strictly. An unknown format, an unknown field or a missing field is an error.
2. Parse the dispatch inputs into a `ReleaseRequest`, and verify each authority again: the permission of the actor, the signed waivers and the reuse run. The gate verifies each `Signed` waiver of the plan, also in `unused_waivers`, on each channel. Today the step in `release-ok` does this only for `Production`.
3. Compare the source, the channel, the promotion request, the attestation ID, each decision and each waiver in `unused_waivers` with the plan. For a candidate, also compare the purpose with the input `dry_run`, the commit with `GITHUB_SHA`, and the version with `moon.mod`. A difference is an error.
4. Calculate `run` and the ten text outputs from the plan, and compare each one with the value that the jobs got. A difference, a missing entry of `run` or an unknown entry is an error. GitHub does not keep an empty output, so an absent text output is equal to empty text. So a wrong `channel-grade` or a wrong entry for `publish`, `record-release` or `promote` stops the run before the publication.
5. Compare the result of each job with the expected result of the plan. A job that the plan does not know is an error. Today it must only be `success`.

`release-ok` also needs `binaries`, `build-desktop` and `verify-promotion`, so step 5 covers each job before the publication. The gate also fails when a job before it is in `run` and is not in `needs`, because the failure of such a job is not visible to it. For a promotion, `verify-promotion` must be `success`. That job verifies the promotion attestation in the protected environment, and the gate does not repeat it.

`publish` needs the gate in each mode, and `release` and `promote` need `publish` or the gate. So nothing is published after a failed gate.

When there is nothing to release, the gate does not verify the waivers of the request again, because no check is left out and no job runs. The gate step itself must always run: `release-dependency-guards` refuses a condition or `continue-on-error` on it.

Two values can be different from the plan:

- **The admin actor.** "Re-run failed jobs" does not run `plan` again, and a different administrator can start it. The gate verifies the permission of the person who started this attempt, as it does today. The audit record names both persons.
- **The CI pass and the release state.** The gate takes the CI pass and the decision that there is nothing to release from the plan, as it does today. These facts can change between the two jobs, so a second calculation can give a false difference.

### PLAN-5. Prove that the behavior is the same

Today the decisions are in `run_plan` and `run_gate`, between the calls of `git` and `gh`, and no test runs these two functions. So the proof has two levels.

**The commands.** Before any change, a test runs `plan` and `gate` as processes, with a `gh` and a `git` that give prepared answers. It records the exit code, the outputs, the audit record and each call with its arguments. The cases are one for each kind of plan and each lookup: the administrator permission, each waiver platform, the reuse run, the CI pass, the release state and the promotion. This test must pass without a change after the decisions move into functions. After the workflow changes, only the listed differences are permitted. It finds a lookup that is missing, or that asks for the wrong actor, platform or commit.

**The decisions.** The next step moves the decisions into functions that get each fact through a parameter, with no other change, in its own commit. So a test can give the facts. The parity test then calls the old and the new functions in one process. The old gate in this test is the step that verifies the signed waiver **and** `run_gate`, because `run_gate` alone accepts each signed waiver.

The old functions give outputs and not jobs. `expected_gate_outcome` is not a source for the jobs, because it gives `success` for each job that it does not name. So the test gives the old outputs to the model of PLAN-6 with the conditions of `release.yml` from before this change, and the new outputs to the model with the new conditions. It compares the jobs that run.

The test has each combination of these values:

- the five skips; reuse: none, accepted, refused; the channel; the event; a dry run; major version 0 and 1
- the reason: none, valid; the permission: `admin`, other; a signed waiver: none, accepted, refused
- a CI pass: none, without browsers, with browsers

These values change one at a time from a run that passes, because the script refuses them before it looks at the others:

- an invalid flag, reason, run ID or channel; an empty actor; a permission lookup that fails
- a tag that is not the version, a missing changelog section, a commit that is not on `main`
- a release that is missing, incomplete or complete; a promotion that is accepted or refused

Many combinations give the same outputs. The test runs the model one time for each different set of outputs. If it takes more than one minute, make the values of the first list pairwise, and record this limit in the test.

The two functions must give the same refusal, or the same decision to run for each job. For the gate, the test also changes one plan value at a time, and the new gate must refuse each case that the old gate refuses.

The expected differences are a list in the test: the audit text, the comparison for `NoRelease`, the signed waiver on a channel that is not `Production`, the earlier refusal of a bad attestation with a different flag, the refusal of an attestation ID with control characters, the empty text outputs of a run that releases nothing, the skip flags that `plan` reads before the commit, the comparison of the purpose, the commit and the version, and an unknown job. The old functions and the comparison go away after the review. These tests stay in their place:

- a table with one case for each refusal and each kind of plan. It has the answer and the questions to `git`, `gh` and the attestation record as text. Before the removal, the old functions gave the same table, with the listed differences only
- a test of each combination of the five skips with the event, the channel, the attestation, the reason, the permission, the CI pass, a dry run, the reuse run and the major version. It has the rules a second time, for each check on its own. The gate must permit each accepted request, and refuse it when its authority goes away

These laws stay too:

- For each plan and each job before the gate, `run` has the expected result `success`, and `skip` has `skipped`.
- `release` and `record-release` have `run` only for a publication, `verify-promotion` and `promote` only for a promotion, and `publish` for a promotion and for a publication on `stable`.
- Reading a written plan gives the same plan.
- A change of one decision, one entry of `run`, one text output or one member of `needs` fails the gate.
- The gate refuses a signed waiver that is revoked, expired, for a different commit, for a different check, with a bad signature, or by a person without the permission `admin`.

### PLAN-6. Test the conditions as GitHub evaluates them

The dry runs do not start `publish`, `release`, `record-release`, `promote` or `verify-promotion`. A fixed text of a condition does not show what the condition does. So a test reads the real conditions of `release.yml`, evaluates them with a small model of the GitHub scheduler, and gives the jobs that run.

The model has `&&`, `||`, `!`, `==`, `!=`, text, `needs.*.result`, `needs.*.outputs.*`, the `github` values that the workflow uses, `fromJSON` with one property, `cancelled()`, `always()` and the implicit `success()` for the whole chain. Another function, or a value that the test does not give, is an error in the test and not an empty text.

- **Evidence for the model:** it must give the recorded results of real runs with the conditions of their commit: [reuse before #315](https://github.com/moonrockz/mission-control/actions/runs/52362337995), [a cancelled builder](https://github.com/moonrockz/mission-control/actions/runs/52363103104/attempts/1), [the publication of v0.20.0](https://github.com/moonrockz/mission-control/actions/runs/52363103104/attempts/3) and the dry runs of #315.
- **Cases:** a release, a release with a waiver, a release with browsers covered by CI, a dry run, reuse, `preview`, a promotion and nothing to release. For each one: all jobs pass, and each single job fails, is cancelled, or has no entry in `run`.
- **Rule:** after a failed gate, or a failed job before the gate, no publication job runs. A production release without `publish` creates no GitHub release.

The model replaces the fixed texts for `release.yml` in `ci_scope.feature`. It is evidence for the wiring, but it is not GitHub. The dry runs stay necessary.

A `preview` release starts only `release` and `record-release`. The first real run of `publish`, `verify-promotion` or `promote` publishes a permanent version. So a **stub run** tests their conditions on GitHub before the merge. A workflow on a temporary branch has the same jobs, `needs` and conditions as `release.yml`, but each job only prints its name. It has no secret, no environment and no permission. A script makes it from `release.yml`, so the conditions are not a copy by hand. The runs cover a `stable` release, a promotion, a failed gate for each of the two, and a `preview` release. Compare the jobs that ran with the model, and then remove the branch. `tasks.md` has the runs.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| The new gate accepts what the old gate refused | PLAN-5 with the test of the commands, and an adversarial review before the first task and before the merge |
| A publication job has a wrong condition, and no dry run starts it | PLAN-6 with the stub run. A `preview` release as the first real release covers `release` and `record-release` |
| A condition with `fromJSON` has a different result on GitHub | A full dry run, a dry run with reuse, and a `preview` dry run before the merge |
| `plan` from one attempt meets a gate of a different script version | Both jobs check out the same commit, and the format name refuses other formats |
| The change is large in a script with 9,500 lines | Tasks 1 to 3 add code beside the old code. Task 4 is the only change of the workflow |

## Migration Plan

Land #315 and #317 first. Then add the test of the commands, the plan, the parity test and the model, change the workflow and the gate in one pull request, and remove the old code before the last dry runs, so the dry runs use the script that merges. A revert of that pull request restores the old outputs, because no record or file on disk uses the plan document.
