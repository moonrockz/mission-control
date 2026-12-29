# Design

## Context

`scripts/release.mbtx` parses the dispatch inputs into `ReleaseOverrides`, a record with five Boolean skips, an optional reason and an optional run ID. Then the types stop:

| Step | What happens to the reason of a skip |
| --- | --- |
| `run_plan`, waiver | The authority is in local variables (`override_actor`, `attestation_actor`) and is not in the overrides |
| `run_plan`, `preview` channel | The overrides get `skip_macos: true`, equal to a waiver |
| `run_plan`, promotion | The overrides get all five skips, with no waiver |
| `GITHUB_OUTPUT` | 22 text outputs |
| `release.yml` | Each job combines the outputs again |
| `run_gate` | Parses the outputs and the inputs, and calculates the authority again |

The function `expected_gate_outcome` and the conditions in `release.yml` give the same rule two times. Nothing compares them.

Pull request #315 adds the conditions that GitHub needs (`!cancelled()` and the result of `build`) and corrects the audit text. This change removes the cause of the wrong text.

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

*Alternative:* one enum for each check makes a wrong pair impossible to write. It needs four enums with the same cases and a conversion for each table. One constructor with a table test is easier to read.

### PLAN-2. A request becomes a plan only through authorization

The dispatch inputs become a `ReleaseRequest`. The pure function `authorize` takes the request and the facts (event, permission of the actor, attestation result, reuse run, CI pass, release state) and gives a `ReleasePlan` or a typed error. The shell reads the facts. The skip flags do not leave `ReleaseRequest`.

This is the only step with a typestate idea. More states do not help, because `plan` and the gate are two processes that exchange text.

**Limit:** a script is one file, a script cannot import a package of this repository (`CODING_STANDARDS.md`, cross-platform rules), and MoonBit hides constructors only between packages. So the types show the correct path, but they do not close the other paths. The security control is the gate, which verifies again (PLAN-4), and not the type.

### PLAN-3. Two documents for the workflow

`plan` writes these outputs:

- `plan`: the plan as compact JSON with the format name `mc-release-plan/1`. Only the gate reads it.
- `run`: a JSON object with one Boolean for each job of the workflow after `plan`. The key is the job ID.
- The text outputs that a step or a job name uses: `version`, `tag`, `channel`, `commit-sha`, `site-asset`, `reuse-run-id`, `attestation-id` and `attestation-actor`.

A job condition has a fixed form:

```yaml
# A job that needs only plan
if: fromJSON(needs.plan.outputs.run).validate

# A job that needs the release files
if: >-
  !cancelled()
  && needs.build.result == 'success'
  && fromJSON(needs.plan.outputs.run).verify-macos
```

- The values are JSON Booleans, because the text `'false'` is true in a GitHub condition.
- A missing key is empty, so the job does not run. The gate expects `success` for that job and fails.
- `needs.build.result` comes before `fromJSON`, because `plan` has no output after a failure, and GitHub stops at the first false part.
- `build` keeps its condition on the results of the builders, and reads its entry of the table.
- GitHub removes an output that contains the text of a secret. Then the documents are empty, and the run stops without a release.

`release-dependency-guards` gets one more rule: a job after `plan` reads the entry with its own ID, and the script test compares the keys of the table with the jobs of `release.yml`.

*Alternative:* keep the 22 outputs and calculate them from the plan. The conditions stay different for each job, and the check can compare only a part of them.

### PLAN-4. The gate verifies again

The gate does these steps:

1. Read the `plan` document strictly. An unknown format, an unknown field or a missing field is an error.
2. Parse the dispatch inputs into a `ReleaseRequest`, and verify each authority again: the permission of the actor, the signed attestation and the reuse run.
3. Compare the source, the channel and each decision with the plan. A difference is an error.
4. Compare the result of each job with the expected result of the plan. A job that the plan does not know is an error. Today it must only be `success`.

Two values are different by design:

- **The admin actor.** "Re-run failed jobs" does not run `plan` again, and a different administrator can start it. The gate verifies the permission of the person who started this attempt, as it does today. The audit record names both persons.
- **The CI pass and the purpose.** The gate takes them from the plan, as it does today. A release state can change between the two jobs, so a second calculation can give a false difference.

The gate now also compares the results for `NoRelease` and `Promote`. Today it stops with success before that comparison.

### PLAN-5. Prove that the behavior is the same

The change is a refactoring of a security boundary, so the old and the new code run side by side first. A table test makes each combination of the five skips, reuse, channel, trigger, major version 0 and 1, signed attestation and permission. For each one the old and the new code must give the same refusal or the same set of jobs. The expected differences are a list in the test: the audit text, and the comparison for `NoRelease` and `Promote`. The test keeps the results of the old code as a fixture, and then the old code goes away.

These laws stay after that:

- For each plan, a job with `true` in the table has the expected result `success`, and a job with `false` has `skipped`.
- Reading a written plan gives the same plan.
- A plan that is different in one decision fails the gate.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| The new gate accepts what the old gate refused | PLAN-5, and an adversarial review before the first task and before the merge |
| A condition with `fromJSON` has a different result on GitHub | A full dry run, a dry run with reuse, and a `preview` dry run before the merge |
| `plan` from one attempt meets a gate from another script version | Both jobs check out the same commit, and the format name refuses other formats |
| The change is large in a script with 9,500 lines | Tasks 1 and 2 add code beside the old code. Task 3 is the only change of the workflow |

## Migration Plan

Land #315 first. Then add the plan and the parity test, change the workflow and the gate in one pull request, and remove the old code. A revert of that pull request restores the old outputs, because no record or file on disk uses the plan document.
