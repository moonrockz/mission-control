# Design

## Context

The pre-push hook already runs lint and validation. The local Strict gate separately requires a full check before opening a PR and before subsequent pushes. The CI scope script hashes every tracked entry outside the requirements set. Editing a guide can invalidate a previously green Linux run. A change to the version also affects real runtime output.

The trigger campaign's local check at `d0f503c6` spent 2,625 seconds on workspace tests, 1,173 on launch tests and 1,426 on kits, tutorials, build and Rego. These are observations from one Windows run. They do not predict a saving for every change.

## Goals / Non-Goals

**Goals**

- Make a merge-ready change the ordinary delivery outcome. Record the checks required for that outcome and defer unrelated release work.
- Give a reviewer the evidence for a skipped suite and the reason to repeat a failed one.
- Keep the branch current at the point of pushing for merge without merging every unrelated update during development.

**Non-Goals**

- No new release authorization, CI bypass, platform exemption, automatic merge or unattended release.
- No dependency on unreleased triggers, new workflow syntax or a new persistent store. Keep tools-family publication outside the initial version optimization.

## Decisions

### FLOW-1. Use the actual change as the first delivery run

The first intent is `scope-verification-by-delivery-intent` on `feat/intent-aware-verification`. The existing standard pack already declares the proposal, review, verification, check result and pull request artifacts. Use those artifacts and a short evidence table in the change or PR record. Name the run, branch, change, pinned workflow digest, intended outcome, candidate and target commits. For each check give its inputs, disposition (run, reuse, defer or retry), reason, result and evidence location. Use a pending state until the corresponding evidence exists.

A trial on the original worktree resolved the project to the primary checkout. Workflow validation saw five packs but run start could not find the workflow there. The isolated local project at the same base revision accepted `lr-factory-verification` with the actual branch and change. This trial exercises the current pack. Only a change to executable workflow structure, such as adding steps, changes the pinned digest. The pack records the evidence review and the comparison with the fetched target as steps. Artifact presence alone cannot establish that a check passed. The required CI result remains authoritative. Repeat from a new run after editing the pack and verify the earlier run keeps its pinned definition. Do not claim a changed workflow was used retrospectively.

| Outcome | Local work | Success condition |
| --- | --- | --- |
| Development | Compile and test affected packages with the existing test discipline | Evidence for the next review |
| PR landing | Review, current base, required hooks, affected tests and coverage gaps | Required CI passes for the merge candidate and required reviews pass |
| Release preparation | Check the version transformation, notes and affected artifacts | Preparation PR lands through the normal merge gate |
| Publication | Existing release workflow for the exact candidate | All applicable release and platform gates pass |

Keep Strict as a decision that the required evidence exists for the selected outcome. The pre-push hook supplies lint and validation for that push. Do not manually run them again as a prelude. Before a PR, review coverage of the whole candidate, including integrations across waves. Run affected local tests for behavior, generated artifacts and platform risks. CI owns shared integration coverage. Run missing coverage locally before merge. Keep explicit full local verification and fall back to it if scope is unknown. No change to the rules for review, archive, task ticks or conditional platform coverage beyond their use of this revised gate.

### FLOW-2. Synchronize when the author intends to land

A draft may collect feedback early. Before a merge-ready push or marking a draft ready, fetch the actual target, check ancestry against the fetched tip and fail closed on a failed fetch, missing history or a behind branch. Integrate outstanding changes once, regenerate and review conflicts, reassess changed inputs and repeat the fetch immediately before pushing. Use a merge for a shared campaign branch. Never force push it. A local check cannot make the remote target immutable. After the push rely on the merge result and branch protection. Update early only for a conflict, a relevant dependency or an explicit rule.

For draft readiness compare the actual remote PR head and target, even when the local branch already contains the target. Withhold readiness if the PR head differs from the reviewed candidate, its branch moved, the target is missing or ancestry fails. In particular, check the release refresh path in `scripts/release.mbtx` before the command that marks a draft ready. A body refresh can leave it in draft. A universal pre-push hook cannot infer intent from a Git ref. Make the comparison an explicit check in the delivery procedure and its verification command. Keep draft, backup and working-branch pushes possible.

### CI-1. Separate check selection from proof of a pass

Continue comparing the actual merge tree against its first parent for PRs and the before commit for pushes. Preserve full selected coverage for unknown scope, forks with code, merge groups and manual runs. Preserve explicit labels, linux-only defaults, and the existing requirements path rules. Keep normal Linux smoke coverage for code PRs. Reserve release qualification for publication.

Update the purpose of `tooling/ci` during synchronization to distinguish proven guide and preparation changes from ordinary code. Classify first, then look for evidence only for selected jobs. No earlier pass is needed to select a proven lightweight change. Add a positive allowlist of guide prose whose consumers are known. Start narrowly. Exclude embedded help, tutorials, executable examples, fixtures, assets, unusual file modes, additions, removals and renames. Check site, links and applicable prose rules whenever eligible content changes. Track site results independently of code. The site key includes actual guide blobs. Reverting a correction can keep the program key while invalidating the site result. A fresh docs-only PR can select just these checks and the always-on validators. A PR with code and a later guide correction may reuse a complete program slice on the same PR only when every program input matches. If proof is missing run the slice. Mixed edits outside these cases take the normal code path.

Version the cache keys when changing their meaning. Include the check definition, toolchain, options, target and relevant tree entries with modes. Keep the ordinary version literals in code keys. If a previously excluded guide becomes an input, the changed consumer invalidates the key and requires updating the allowlist. Local evidence never writes CI cache records. Only `ci-ok` saves complete successful slices. Keep site and preparation work in required checks with explicit expected outcomes and include any new jobs in `ci-ok`. Never write a complete slice marker from a lightweight pass.

### REL-1. Recognize a transformation rather than a filename

The release at `a1054c7b` changed manifests, sibling imports, contract and test literals, desktop metadata, tutorial tags, the changelog and generated extension guests. A rule allowing any change in those paths would miss behavior changes.

For application release preparation, derive one supported successor version from the root manifest. Read the immutable comparison blobs from Git and apply the existing version writer to them in memory. This avoids a second working copy and ensures the author and checker use the same transformation. Require an exact match for every changed field and all files the writer should update. Permit a validated new changelog section while preserving previous sections. Run the required bundle and guest regeneration checks before selecting scope, using the pinned tools. Bind validation to the checked-out SHA. Exact comparison of all other changed blobs proves the generator inputs match the base plus the proposed version. A failed validator blocks the gate before scope selection. Do not trust generated paths by name. Check the affected version-reporting tests, sibling consistency, tutorial references and packaging metadata. Use the same inputs for local and CI classification.

If comparison cannot be proven, select normal checks. If an expected output is inconsistent, fail validation. A changed writer, foreign dependency, file mode, unrelated edit, tools release or changed CI configuration cannot claim this shortcut. The release workflow still verifies the actual candidate, including the existing release gates on merge to main. Preparation alone never publishes.

### EVID-1. Retry only the work invalidated

Compare successful evidence against the current input set for each check. Retain its original revision and record why it applies. Include transitive dependencies, generated sources and fixtures. Missing or ambiguous provenance means rerun. On a timeout record the initial failure, retry the affected test with unchanged limits where possible, and retain both results. Rerun the complete failed job if CI requires it. An isolated retry cannot manufacture a green job. Preserve unrelated passing jobs and avoid a new push solely to rerun a failed job.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Stale branch after comparison | Compare again before the push and respect server-side protection afterwards. |
| Excluded document affects a binary | Limit eligibility to audited prose inputs and test real downstream consumers. |
| Different generated bytes across systems | Require reproducibility or fall back to ordinary coverage. |
| Local runs omit a check that CI also skips | List the owner of every required check and block unexplained gaps. |
| Test record confuses planning and delivery | Keep proposal review, implementation evidence and actual CI status distinct. |

## Migration Plan

Implement classifier tests and the evidence table first. Trial the decisions against a prior release, a mixed change and this branch. Change the guide, skills, workflow packs and CI together. Verify the existing release workflow and required check contract are intact. For rollback select normal coverage, restore the prior local gate and invalidate keys with changed meanings.
