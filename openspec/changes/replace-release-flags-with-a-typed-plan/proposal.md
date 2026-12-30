# Proposal

## Why

The Release workflow keeps its decisions in 22 text outputs of the `plan` job. One output can have more than one meaning: `skip-macos-smoke=true` is an admin waiver, a signed waiver, a check that the channel defers, or a promotion. A maintainer cannot read from the outputs why a job did not run, and the gate cannot either. Before #315 the gate wrote an admin override by an empty actor for a `preview` release that nobody waived.

## What Changes

- The release script makes one typed release plan. The plan has one decision for each check, and each decision has its reason: run, covered by CI, waived (with the authority) or deferred by the channel.
- The `plan` job gives the workflow two documents: the plan, and a table that says for each job if it runs. The job conditions read the table. Twelve of the 22 outputs go away.
- The gate reads the plan, makes its own plan from the dispatch inputs, verifies each authority again, and compares the two. It gets the expected result of each job from the plan.
- The gate verifies each signed waiver itself. Today a different step of the job does this, and only for a `Production` release.
- The audit record comes from the plan.
- A test evaluates the conditions of `release.yml` for each kind of plan and for failed jobs.
- The check `release-dependency-guards` also makes sure that each job reads its own entry of the table.

The inputs of `workflow_dispatch` do not change.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `tooling/release`: one decision for each release check, job conditions from the plan, a gate for each kind of plan, and an audit record that names the authority.

## Impact

- Code: `scripts/release.mbtx`, `.github/workflows/release.yml`, `checks/baseline/release-dependency-guards/` and `docs/guides/release-process.md`.
- Depends on the pull requests #315, which adds that check and the first conditions, and #317, which makes a promotion need the gate.
- No published module changes.
- No new domain concept. The dictionary terms Release, Channel, Channel grade, Release promotion and Attestation keep their meaning. The plan and its decisions are types of one script. A workspace does not extend them.

Out of scope:

- Rules about who can waive a check, for which version, or with which evidence.
- The dispatch inputs, and the workflows `release-tools.yml` and `fast-track.yml`.
- The files of a release, and the steps that publish, record and promote it. Only the conditions of these jobs change.
