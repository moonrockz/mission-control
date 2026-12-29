# Design

## Context

This text describes the code after pull request #315. `scripts/release.mbtx` parses the dispatch inputs into `ReleaseOverrides`, a record with five Boolean skips, an optional reason and an optional run ID. Then the types stop:

| Step | What happens to the reason of a skip |
| --- | --- |
| `run_plan`, waiver | The authority is a separate value (`SkipAuthority`) for the audit text. It is not in the overrides or the outputs |
| `run_plan`, `preview` channel | The overrides get `skip_macos: true`, equal to a waiver |
| `run_plan`, promotion | The overrides get all five skips, with no waiver |
| `GITHUB_OUTPUT` | 22 text outputs |
| `release.yml` | Each job combines the outputs again |
| `run_gate` | Parses the outputs and the inputs, and calculates the authority again |

The function `expected_gate_outcome` and the conditions in `release.yml` give the same rule two times. Nothing compares them. `scripts/features/ci_scope.feature` compares some conditions with a fixed text. That test expected the conditions that skipped the verification of reused files, so it protected the fault.

The gate also does not control a promotion: `publish` runs when `promote` is `true` and `verify-promotion` passed, whatever the result of `release-ok` is.

## Goals / Non-Goals

**Goals**

- A reader sees in one value what a run does, and why each check does not run.
- The job conditions, the expected results and the audit record come from this value.
- The gate stays an independent control. It is not weaker for any input.

**Non-Goals**

- No change to the waiver rules, the dispatch inputs or the release files.
- No shared code with `release-tools.mbtx`. It has its own copy of `SmokeOverride`, and its workflow has only two skips.

## Decisions

### PLAN-1. One value for the run

```moonbit
enum ReleasePlan {
  NoRelease(String)
  Promote(Promotion)
  Candidate(Candidate)
}

struct Candidate {
  purpose : Purpose            // Publish or DryRun
  version : Version
  commit : CommitSha
  channel : ReleaseChannel
  source : ArtifactSource
  checks : ReleaseChecks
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
  Signed(attestation~ : AttestationId, signer~ : String)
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

*Alternative:* one enum for each check makes a wrong pair impossible to write. It needs four enums with the same cases and a conversion for each table. One constructor with a table test is easier to read.

### PLAN-2. A request becomes a plan only through authorization

The dispatch inputs become a `ReleaseRequest`. The pure function `authorize` takes the request and the facts (event, permission of the actor, attestation result, reuse run, CI pass, release state) and gives a `ReleasePlan` or a typed error. The shell reads the facts. The skip flags do not leave `ReleaseRequest`.

This is the only step with a typestate idea. More states do not help, because `plan` and the gate are two processes that exchange text.

**Limit:** a script is one file, a script cannot import a package of this repository (`CODING_STANDARDS.md`, cross-platform rules), and MoonBit hides constructors only between packages. So the types show the correct path, but they do not close the other paths. The security control is the gate, which verifies again (PLAN-4), and not the type.

### PLAN-3. Two documents and ten values for the workflow

`plan` writes the document `plan`, which is the plan as compact JSON with the format name `mc-release-plan/1`. Only the gate reads it. It also writes the document `run`, a JSON object with the text `run` or `skip` for each job of the workflow. The key is the job ID. These outputs replace or keep the old ones:

| Old output | Consumers | New source |
| --- | --- | --- |
| `version`, `tag`, `commit-sha`, `site-asset`, `channel` | Steps and a job name | Stays |
| `channel-grade` | `release` (`--prerelease`), `record-release` | Stays |
| `publish-mooncakes` | `record-release` step; conditions of `publish` and `release` | Stays for the step. The conditions read `run` |
| `reuse-run-id` | 16 step expressions of `build`; four conditions | Stays for the steps. The conditions read `run` |
| `attestation-id` | `verify-promotion`, `promote`, `release-ok` | Stays |
| `ci-ok-run-id` | `validate` steps | Stays. It is empty without a CI pass |
| `ci-ok-passed` | `validate` steps | `ci-ok-run-id != ''` |
| `release`, `dry_run`, `promote` | Conditions, gate | `run`, `plan` |
| `skip-validate`, `skip-browser`, `skip-linux-smoke`, `skip-macos-smoke`, `skip-windows-smoke` | Conditions, two `build` steps, gate | `run`, `plan`. The `build` steps for the extension project read the entries of the jobs that use it |
| `ci-browser-passed`, `ci-browser-run-id` | `test-browser`, gate | `run`, `plan` |
| `attestation-actor` | None | Goes away |

The step in `release-ok` that verifies the signed waiver moves into the gate script (PLAN-4).

In the conditions below, `RUN` is short for `fromJSON(needs.plan.outputs.run)`, and each job condition after `plan` starts with `!cancelled()` when it needs more than `plan`:

| Job | Condition |
| --- | --- |
| `validate`, `test-browser`, `binaries`, `build-desktop`, `site`, `verify-promotion` | `RUN.<job> == 'run'` |
| `build` | `!cancelled() && needs.plan.result == 'success' && RUN.build == 'run'`, and for each builder: result `success`, or result `skipped` and `RUN.<builder> == 'skip'` |
| The seven smoke and verify jobs | `!cancelled() && needs.build.result == 'success' && RUN.<job> == 'run'` |
| `release-ok` | `always()` and the test for the first push, as today. It reads no entry |
| `publish` | `!cancelled() && needs.release-ok.result == 'success' && RUN.publish == 'run'` |
| `release` | `!cancelled() && needs.build.result == 'success' && needs.release-ok.result == 'success' && RUN.release == 'run'`, and `publish`: result `success`, or result `skipped` and `RUN.publish == 'skip'` |
| `record-release` | `!cancelled() && needs.release.result == 'success' && RUN.record-release == 'run'` |
| `promote` | `!cancelled() && needs.publish.result == 'success' && RUN.promote == 'run'` |

- **Text and not Booleans.** GitHub compares values loosely: a missing key and `false` are both 0, so `RUN.publish == false` accepts a missing key. A missing key is not equal to `'run'` or `'skip'`. So a missing entry never starts a job and never excuses a skipped one.
- **The entry of another job** has one use: to accept that a job in `needs` was skipped by the plan.
- `needs.<job>.result` or the implicit `success()` comes before `fromJSON`. After a failed `plan` the output is empty, and GitHub stops at the first false part.
- GitHub removes an output that contains the text of a secret. Without `run` no job starts. Without `plan` the builds start, and then the gate fails and nothing is published.

`release-dependency-guards` compares these forms with `release.yml`. It also fails for an output that a job reads and `plan` does not declare.

*Alternative:* keep the 22 outputs and calculate them from the plan. The conditions stay different for each job, and the check can compare only a part of them.

### PLAN-4. The gate verifies again, for each kind of plan

The gate does these steps:

1. Read the `plan` document strictly. An unknown format, an unknown field or a missing field is an error.
2. Parse the dispatch inputs into a `ReleaseRequest`, and verify each authority again: the permission of the actor, the signed waiver and the reuse run. The gate verifies a signed waiver on each channel. Today it does this only for `Production`.
3. Compare the source, the channel, the promotion request and each decision with the plan. A difference is an error.
4. Compare the result of each job with the expected result of the plan. A job that the plan does not know is an error. Today it must only be `success`.

`release-ok` also needs `binaries`, `build-desktop` and `verify-promotion`, so step 4 covers each job before the publication. For a promotion, `verify-promotion` must be `success`. That job verifies the promotion attestation in the protected environment, and the gate does not repeat it. For `NoRelease` and `Promote` the gate today stops with success before the comparison.

`publish` needs the gate in each mode, and `release` and `promote` need `publish` or the gate. So nothing is published after a failed gate.

Two values can be different from the plan:

- **The admin actor.** "Re-run failed jobs" does not run `plan` again, and a different administrator can start it. The gate verifies the permission of the person who started this attempt, as it does today. The audit record names both persons.
- **The CI pass and the purpose.** The gate takes them from the plan, as it does today. A release state can change between the two jobs, so a second calculation can give a false difference.

The gate cannot find a wrong entry for a job after it. The laws of PLAN-5 and the model of PLAN-6 test these entries.

### PLAN-5. Prove that the behavior is the same

Today the decisions are in `run_plan` and `run_gate`, between the calls of `git` and `gh`. So the first step moves them into pure functions, with no other change, in its own commit. The parity test then calls the old and the new functions in one process, for each combination of these values:

- the five skips; reuse: none, accepted, refused; the channel; the event; a dry run; major version 0 and 1
- the reason: none, invalid, valid; the permission: `admin`, other, lookup failure; a signed waiver: none, accepted, refused
- a CI pass: none, without browsers, with browsers
- the release state: missing, incomplete, complete, not on `main`; a promotion: none, accepted, refused

The two functions must give the same refusal, or the same decision to run for each job. For the gate, the test also changes one plan value at a time, and the new gate must refuse each case that the old gate refuses.

The expected differences are a list in the test: the audit text, the comparison for `NoRelease` and `Promote`, the signed waiver on a channel that is not `Production`, and an unknown job. The old functions and the comparison go away after the review. A small fixture with one case for each refusal and each kind of plan stays.

These laws stay too:

- For each plan and each job before the gate, `run` has the expected result `success`, and `skip` has `skipped`.
- `publish`, `release` and `record-release` have `run` only for a publication, and `promote` only for a promotion.
- Reading a written plan gives the same plan.
- A plan that is different in one decision fails the gate.

### PLAN-6. Test the conditions as GitHub evaluates them

The dry runs do not start `publish`, `release`, `record-release`, `promote` or `verify-promotion`. A fixed text of a condition does not show what the condition does. So a test reads the real conditions of `release.yml`, evaluates them with a small model of the GitHub scheduler, and gives the jobs that run.

The model has `&&`, `||`, `!`, `==`, `!=`, text, `needs.*.result`, `fromJSON` with one property, `cancelled()`, `always()` and the implicit `success()` for the whole chain. A condition with another function is an error in the test.

- **Evidence for the model:** it must give the recorded results of real runs with the conditions of their commit: [reuse before #315](https://github.com/moonrockz/mission-control/actions/runs/52362337995), [a cancelled builder](https://github.com/moonrockz/mission-control/actions/runs/52363103104/attempts/1) and the dry runs of #315.
- **Cases:** a release, a dry run, reuse, `preview`, a promotion and nothing to release. For each one: all jobs pass, and each single job fails, is cancelled, or has no entry in `run`.
- **Rule:** after a failed gate no publication job runs, and a production release without `publish` creates no GitHub release.

The model replaces the fixed texts for `release.yml` in `ci_scope.feature`. It is evidence for the wiring, but it is not GitHub. The dry runs stay necessary.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| The new gate accepts what the old gate refused | PLAN-5, and an adversarial review before the first task and before the merge |
| A publication job has a wrong condition, and no dry run starts it | PLAN-6, and a `preview` release as the first real release |
| A condition with `fromJSON` has a different result on GitHub | A full dry run, a dry run with reuse, and a `preview` dry run before the merge |
| `plan` from one attempt meets a gate of a different script version | Both jobs check out the same commit, and the format name refuses other formats |
| The change is large in a script with 9,500 lines | Tasks 1 to 3 add code beside the old code. Task 4 is the only change of the workflow |

## Migration Plan

Land #315 first. Then add the plan, the parity test and the model, change the workflow and the gate in one pull request, and remove the old code. A revert of that pull request restores the old outputs, because no record or file on disk uses the plan document.
