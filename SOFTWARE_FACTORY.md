# Software factory

The software factory is the guidance, the skills, the agents and the automation that people and AI agents use to change Mission Control. Each part has its own file, and that file is the source of truth for its rules.

This file is the map of the parts. It is the source of truth for one subject, the delivery flows.

## Parts

| Part | What it does | Where |
| --- | --- | --- |
| Entry guidance | Tells an agent which file to read for a task | [AGENTS.md](AGENTS.md). `CLAUDE.md` imports it |
| Coding standards | The rules for architecture, domain types, tests, task scripts and platforms | [CODING_STANDARDS.md](CODING_STANDARDS.md) |
| Domain language | The terms of the product, of the delivery model and of the software factory | The project data dictionary in [.mission-control/dictionary/](.mission-control/dictionary/). `mission-control dictionary show` lists the terms |
| Skills | The method for one kind of work (language-neutral core for shared factory skills) | `.agents/skills/<name>/SKILL.md`. Each tool has a wrapper that points to it |
| Language profile and local rules | Maps command roles, targets, suites, and language review rules (`moonbit`), plus Mission Control's workspace test catalog and multi-suite gates | [.agents/factory/profile.md](.agents/factory/profile.md) and [.agents/factory/local.md](.agents/factory/local.md) |
| Agents | A skill that runs with its own context: `code-reviewer`, `adversarial-reviewer`, `performance-auditor`, `performance-reviewer`, `ui-ux-auditor`, `ui-ux-reviewer`, `product-auditor`, `product-reviewer`, `ui-designer`, `test-director`, `delivery-manager`, `delivery-auditor`, `docs-writer` | The agent tables in [AGENTS.md](AGENTS.md) |
| Experience and product stewardship | Audit current behavior and independently review changes according to impact | [ui-ux-auditor](.agents/skills/ui-ux-auditor/SKILL.md), [ui-ux-reviewer](.agents/skills/ui-ux-reviewer/SKILL.md), [product-auditor](.agents/skills/product-auditor/SKILL.md), [product-reviewer](.agents/skills/product-reviewer/SKILL.md) |
| Continuous improvement | Connect evidence and human decisions to individual return checks | [continuous-improvement](.agents/skills/continuous-improvement/SKILL.md) |
| Performance engineering | Progressive-disclosure performance auditing/tuning (`performance-auditor`) and independent read-only performance-vs-design review (`performance-reviewer`), sharing a five-dimension `0–100` (`A`–`F`) graded rubric | [.agents/skills/performance-auditor/SKILL.md](.agents/skills/performance-auditor/SKILL.md) and [.agents/skills/performance-reviewer/SKILL.md](.agents/skills/performance-reviewer/SKILL.md) |
| User documentation | Progressive-disclosure authoring blueprints, read-only doc review mode, UI-change documentation and screenshot parity triggers, anti-wall-of-text rubric, reusable OKF rule pack, and draft docs quality check | [.agents/skills/user-docs/SKILL.md](.agents/skills/user-docs/SKILL.md), `rules/user-docs.yaml`, and `checks/drafts/user-docs-quality/` |
| Delivery manager | Compares the work with the approved plan at each delivery checkpoint, from the facts of `mission-control-tools factory converge`, and gives one verdict. The draft check `delivery-convergence` is the trial of the check | [.agents/skills/delivery-manager/SKILL.md](.agents/skills/delivery-manager/SKILL.md), `apps/tools/converge/` and `checks/drafts/delivery-convergence/` |
| Delivery auditor | Audits, grades (`0–100`, `A–F`), and remediates release MTTR, CI queue/runner starvation, recurring flake signatures (`mise run factory:metrics`), pipeline redundancy, and timing-gate hygiene (`checks/drafts/no-timing-gates/`) | [.agents/skills/delivery-auditor/SKILL.md](.agents/skills/delivery-auditor/SKILL.md) and `checks/drafts/no-timing-gates/` |
| Requirements and designs | The requirements that the team keeps, and the changes to them | `openspec/` and the OpenSpec skills |
| Working documents | Specs, plans and scratch output that nobody commits | `.dev/` |
| Work tracking | The issues of the work in progress, with their dependencies | `.beads/` and the `bd` command |
| Tasks | Each check and each build as one command, the same on your machine and in CI | `.config/mise/config.toml` and `scripts/*.mbtx` |
| Executable factory checks | Draft candidates and the accepted baseline, with fixtures | [checks/README.md](checks/README.md); lifecycle below |
| Situation and verification ledger | Event-sourced record of reviews, findings, evidence, and non-converging loops (supports legacy `--storage branch` on `factory-ledger`, consolidated `--storage journal` quarterly `factory/<YYYY>-q<1..4>` streams on `__mission-control__`, and verified idempotent `factory migrate`) | `pkgs/factory`, `apps/tools` (`mission-control-tools factory`), [apps/tools/README.md](apps/tools/README.md), and [docs/guides/state-store.md](docs/guides/state-store.md) |
| Git hooks | Run the checks before a commit and before a push | `lefthook.yml` |
| CI | Runs the checks for a pull request and for `main`. `ci-ok` is the gate for a merge | [GitHub Actions](#github-actions) and [CI checks](AGENTS.md#ci-checks) |
| Tutorials | Take a user or an integrator from an empty folder to a working result. The suite runs each tutorial with the real command | `docs/tutorials/`, `tests/tutorials-acceptance` and `mise run test:tutorials` |
| Releases | The version, the changelog and the publication | [docs/guides/release-process.md](docs/guides/release-process.md) |

## GitHub Actions

Follow the [workflow and script boundary](CODING_STANDARDS.md#github-actions)
for workflows and composite actions.

- **Authors** keep orchestration in YAML and put automation logic in a
  checked-in script that runs locally and in CI. Include the local command
  and evidence for both success and failure in the pull request.
- **`code-reviewer`** flags new or modified inline programs and checks that
  tests exercise the script directly. Review workflow wiring separately.
- **`delivery-auditor`** looks across workflows and composite actions for
  embedded or duplicated logic and identifies which task should own it.

## Stages of a change

A change goes through these stages. Each skill states its own gate, so this table does not repeat it.

| Stage | Skill, agent or task |
| --- | --- |
| Explore the problem | `openspec-explore` |
| Write the proposal, the design, the requirements and the tasks | `openspec-propose` |
| Try to prove the proposal wrong | `adversarial-review` |
| Audit a task or a journey when its risks change | `ui-ux-auditor` for interaction and accessibility, `product-auditor` for discovery and outcomes |
| Independently check a changed experience | Fresh read-only `ui-ux-reviewer` for visible interaction changes and `product-reviewer` for changed journeys or outcomes |
| Collect feedback and return to the delivered task | `continuous-improvement` before, during or after delivery |
| Build, tune, and test | `openspec-apply-change`, `test-director`, `performance-auditor`, `ui-design`, `user-docs` |
| Compare the diff with the standards (and review performance tradeoffs, user docs, and UI screenshot parity where applicable) | `code-review`, `performance-reviewer`, `user-docs` (doc review mode) |
| Land the code on `main` | A pull request and `ci-ok` |
| Move the requirements into the main specs | `openspec-archive-change` |
| Publish | The release process |
| Keep the work converging on delivery, at each delivery checkpoint | `delivery-manager` |
| Audit and harden delivery pipeline MTTR, starvation, flakes, and timing gates | `delivery-auditor` |

A delivery checkpoint is a fixed point at which the agent that does the work runs the `delivery-manager` agent with a new context and follows its verdict before its next step:

- after the agent writes the proposal, specs, design and tasks of a change;
- after the agent corrects a change for a review;
- before the agent opens a pull request;
- before an agent that works without a user ends its turn.

An agent that is off track does not know it. So the checkpoint is fixed, and the facts come from a script, not from the judgment of that agent. The skill gives the method and the form of the verdict.

## Plan milestones around user journeys

Start with the person, what they want to do and how they will know it worked.
For an independent fix, the issue or change can be enough. For example, correct
a stale help link and check that it opens the intended page.

When the outcome needs a milestone, use the [planning guide](docs/guides/planning.md).
The same approach works for one change or a campaign.

1. Give the milestone a permanent ID and an owner. Link the user journey from
   the knowledge bundle. Name the starting point, steps and observable result.
   Write a condition for each step that matters to the outcome.
2. Link contributing work in the ledger. Across repositories, use one suite
   milestone and link each repository's work to it. Say which condition each
   change helps meet. Keep the target in the bundle and results in the ledger.
3. For each condition, record what was checked, the revision or artifact digest,
   the result and a link to the evidence. Identify any platform or audience
   limits. Recheck affected steps when their inputs or conditions change.
4. Keep the milestone open while evidence is missing, stale or failing. The
   owner checks the conditions and records **Achieved** with the reasons.
   Share the selected records when others need to see the decision.

For example, a Linux user follows the download link, verifies the checksum
and starts the CLI. The binary builds and both the site and CLI changes merge,
but the link returns 404. Record the failed step. After correcting the link,
retry from the published page and link the new result to the failure. Keep
the build evidence for the same digest. A pending macOS check matters only
if the milestone includes macOS.

Use the [suite artifact catalog](https://github.com/moonrockz/mission-control-suite#artifact-catalog)
when a decision, requirement or test plan will help someone check a condition.
No particular document set or specification framework is required by this guidance.

## Delivery flows

A delivery flow is the path of a piece of work from a branch to its result: code on `main`, or for a spike a written finding.

CI runs for a pull request to `main`, for `main` and for the merge queue. It does not run for a branch that has no pull request. So the number of pull requests sets the load on CI and on the reviewers.

There are four delivery flows:

| Flow | Use it for |
| --- | --- |
| [Standard flow](#standard-flow) | A single change, a fix, and work that is not a part of a campaign. This is the default |
| [CI-optimized campaign flow](#ci-optimized-campaign-flow) | A campaign. This is the default campaign flow |
| [Campaign flow with landing waves](#campaign-flow-with-landing-waves) | A campaign that needs a change on `main` early, or whose diff is too large for one review |
| [Spike flow](#spike-flow) | A time-limited investigation that answers concrete architectural or performance questions with measured evidence before a change is designed |

The workflow packs `.mission-control/workflows/standard-flow.yaml`, `.mission-control/workflows/ci-optimized-campaign-flow.yaml`, `.mission-control/workflows/campaign-flow-with-landing-waves.yaml`, `.mission-control/workflows/spike-flow.yaml`, and `.mission-control/workflows/product-lifecycle.yaml` give the stages of the delivery flows and the overarching product lifecycle to Mission Control, and when a pack and this guide disagree, this guide wins.

### Work during a wait

This rule applies to each delivery flow.

- While a step waits for CI, for a review or for a merge, start the next task that does not need that step. For example, in the standard flow, start the next task of the change while CI runs for its pull request. In the campaign flow with landing waves, while CI runs for the requirements pull request, make the integration branch of the first wave from the requirements branch and the working branch of a change from it, and rebase the integration branch on `main` after the merge. In the CI-optimized campaign flow, while a worker corrects a change, integrate a different change that is complete and reviewed.
- An agent that works without a user ends its turn only when no task can start. It then names the step that blocks each remaining task, for example a merge that waits for the owner.
- Before an agent without a user ends its turn, it runs the `delivery-manager` agent. See [Stages of a change](#stages-of-a-change).

### Verification for the intended outcome

Start a run with the change and its branch. Record the outcome, run ID, pinned workflow digest, candidate and target commits in the change or PR. An existing run keeps its original workflow. For each check record its command or job, inputs, target, environment, result, source revision, evidence location and reason to run, reuse, defer or retry. Mark pending work and name the next decision.

| Outcome | Evidence to collect |
| --- | --- |
| Development | Exercise the affected behavior and its boundaries. Follow the selected testing mode. |
| PR landing | Apply the Strict landing gate below to the whole candidate, including interactions between waves. Require the current PR, reviews and successful `ci-ok` before merging. |
| Release preparation | Check the version writer, release notes, generated outputs and packaging metadata. Land through the PR gate. |
| Publication | Qualify the exact candidate in the Release workflow, including required platform jobs. A preparation result cannot authorize publication. |

**Strict landing gate.** Review the whole diff, regenerate changed outputs and test affected behavior locally. Include relevant host-specific and conditional checks. Keep the commit and push hooks. Use the push hook for lint and validation once per push. Assign remaining shared coverage to named, selected CI jobs and wait for them before merging. Run uncovered checks locally before the merge-ready push. Use `mise run check` once with applicable conditional checks for an explicit full local request or uncertain scope. The broader `mise run ci:local -- --level full` is available on request.

Reuse a pass only for the same check definition, target, environment, toolchain, options, transitive inputs, fixtures and generated bytes. Record why an earlier pass still applies. For example, an independent prose correction keeps native evidence. A library change invalidates all dependent suites. Repeat checks with missing or uncertain evidence. Keep the original failure when retrying a timeout under unchanged limits. A passing isolated retry leaves a failed job unresolved. Rerun that job, preserving unrelated passes. Avoid a new push solely to retry CI.

**Before committing**, the hook checks the staged versions of `.mbt`, `.mbtx` and `.mbt.md` files with `mise run format:staged`. It leaves the index and working files alone. Other changes skip formatting. The pre-push hook and CI run workspace formatting and type checks through `mise run lint`.

**Before pushing for merge**, run `mise run verify:landing` on the clean reviewed candidate immediately before the push. For another target use `mise run verify:landing -- <target>`. A draft, backup or working push makes no readiness claim. Before marking a draft ready run `mise run verify:ready -- <PR>` to compare the pushed head with HEAD and fetch the actual target. Stop on a failed fetch, incomplete history, a changed head or missing ancestry. Integrate outstanding commits together, regenerate outputs, review conflicts, repeat affected checks and fetch again. Merge the target into shared integration branches to preserve both histories. Never rebase or force push them.

During development update early for a conflict, relevant dependency or required branch rule. After pushing, rely on the merge result and branch protection until one of those conditions or another merge-ready push requires a fresh comparison. A local fetch cannot freeze the remote target.

**CI scope.** Lint and validation always run. On a same-repository PR or push to main, independent prose in the product layout and release process guides and regular static image assets under `site/assets/screenshots/` and `site/assets/front-page/` require the site checks. A verified application preparation also requires version reports. Both paths keep requested platform coverage. A mixed PR needs normal program coverage unless a complete slice already passed for the same program inputs on that PR. Site work remains required for changed prose or site assets. A lightweight result never creates a complete Linux pass. Forks with code, missing comparisons, manual runs and merge groups run the usual selected jobs. Linux smoke tests remain part of the ordinary program slice.

For Markdown changes under `kb/` or an unavailable comparison, the lint job runs `mise run validate:kb`. A warning or error fails `ci-ok`. On a verified same-repository PR or push to main, changes limited to regular `100644` knowledge documents and optional OpenSpec requirements skip the ordinary Linux jobs. Requested platforms still run. Changes to code, `kb/generated/`, other file types or unsafe file modes retain ordinary coverage. The full local CI proxy always runs the knowledge check.

**Split jobs.** Two long Linux jobs run in parts at the same time: `test` has the parts `suites` and `modules`, and `test-browser` has one part for each browser. A part has the name `<job> / <part>`, such as `Test (native) / suites`, and a failed part does not stop the others. A complete Linux pass, a release plan and a fast-track build need each part. To change the parts, change `scripts/test.mbtx` or `scripts/browser.mbtx`, the matrix in `ci.yml`, the table in `scripts/ci-local.mbtx` and the split jobs in `scripts/ci-scope.mbtx`, `scripts/release.mbtx` and `scripts/fast-track.mbtx` together. The script tests fail when one of them is different.

#### Browser checks

At **Verify**, run `mise run verify:browser` against the intended base (default `origin/main`, or `-- <target-ref>`). Review the whole change, including work from other agents. Pass the result, host constraints and remaining job to the next agent. Recheck after integrating changes or changing the target.

- **Independent change.** Skip the product browser suites when every changed path is known to be independent. Examples include a guide edit, a standalone tools command or a factory law. Keep lint, validation, applicable unit tests and site checks.
- **Browser input or uncertain scope.** Run affected checks locally. Include transitive inputs such as contracts, the server and CLI used by the harness, OKF storage, Rego, generated assets, tool pins and fixtures. Unknown paths require coverage. If the code establishes a dependency that the selector misses, run the checks and correct the selector.
- **Incompatible local WebKit.** On Arch the pinned browser can require Ubuntu libraries. For ordinary development with `test-browser` selected, prefer `mise run test:browser -- --defer-webkit` on the host. It runs Chromium and Firefox with the debug CLI. Report WebKit and the release CLI as pending until that job passes on the candidate. A failing browser assertion needs investigation. Deferral applies to an unavailable runtime.
- **Full local coverage.** Use `mise run test:browser` on a compatible host or the [optional Ubuntu image](tests/README.md#webkit-cannot-load-a-shared-library-on-linux) for WebKit-specific work, an explicit full run, or when no selected CI job will supply the missing evidence. The container rebuilds in temporary storage and can take tens of minutes.

CI runs each browser on its own machine with `mise run test:browser -- --install --engine <engine>`. To repeat the checks of one failed part, run the command with that engine.

CI decides independently from the validated merge diff or push to main. Only an explicit independent result can omit `test-browser` from an ordinary Linux run. `ci:full` keeps it selected for ordinary code. A skipped browser job earns no complete Linux cache record. Forks with code, missing comparisons, manual runs and merge groups retain full selected coverage. Before publishing the application, Release and release dry runs require all three engines on the exact candidate, unless `ci.yml` already passed full Linux CI including all three browser engines on the exact commit (`push`/`merge_group`/`workflow_dispatch`/`schedule`), there is a [proven pull request pass](#pull-request-pass-on-main) in the mode `reuse`, or a repository administrator explicitly attested `skip_browser=true` pre-1.0 with an `attestation_reason`.

### Standard flow

One change has one branch and one pull request. This is the default. Use it for a single change, for a fix, and for work that is not a part of a campaign.

### Campaign flows

A campaign is a group of related changes that one or more agents make in the same period and deliver together.

When many agents each open a pull request, the pull requests wait for CI and for each other. Then the queue sets the delivery time, and the work does not. A campaign flow keeps the work on branches, where no CI run is necessary, and delivers it in a small number of pull requests.

There are two campaign flows:

- The **CI-optimized campaign flow** integrates the changes on one integration branch in squash waves, without pull requests, and delivers them in one final pull request. See [CI-optimized campaign flow](#ci-optimized-campaign-flow).
- The **campaign flow with landing waves** delivers the changes in one integration pull request for each landing wave. See [Campaign flow with landing waves](#campaign-flow-with-landing-waves).

#### Names

- A rule that names "the campaign flow", "a landing wave" or "a wave" without the word "squash" applies only to the campaign flow with landing waves.
- A rule of the CI-optimized campaign flow says "squash wave". That flow has its own rules for checks, ticks and reviews. A rule of the other flow does not apply to it.
- A rule that names "a campaign flow" or "each campaign flow" applies to both flows.

#### Selection of a campaign flow

- When a user selects a campaign flow and does not name it, use the CI-optimized campaign flow.
- Use the campaign flow with landing waves when one of these is true:
  - Other changes need a change of the campaign on the target branch early, so that they can build on it.
  - The diff of the campaign is too large for one review.

### Campaign flow with landing waves

The campaign flow with landing waves delivers the work in a small number of pull requests. The work sets that number, through the landing waves.

A landing wave is a group of changes of the campaign that land together in one integration pull request. Each change in a wave needs only `main` or a different change of the same wave.

```mermaid
flowchart LR
  R["Pull request: requirements"] --> M1["main"]
  M1 --> IA["Integration branch of wave A"]
  IA --> PA["Pull request: wave A"]
  PA --> M2["main"]
  M2 --> IB["Integration branch of wave B"]
  IB --> PB["Pull request: wave B"]
  PB --> M3["main"]
  M3 --> P3["Pull request: release"]
```

| Pull request | Contents | Cost in CI |
| --- | --- | --- |
| Requirements, one | The OpenSpec changes of the first wave: proposals, designs, delta specs and tasks. A change of a later wave has only a scope note in the issue of the campaign | A light run of lint and validate for each push, when the pull request changes only `openspec/changes/`, `openspec/specs/` or `openspec/ears.yaml`. When it also changes a different file, the same runs as an integration pull request |
| Integration, one for each wave | The code of the changes of the wave, from the integration branch of the wave. Each complete change is archived. For a later wave, also the OpenSpec changes of the wave | A Linux-only CI run (`0` macOS, `0` Windows) for the first push when no `ci:*` label is set. Optional non-Linux slices (`ci:windows`, `ci:macos`, `ci:binaries`, `ci:full`) are selected additively by pull request labels; toggling a label and selecting **Re-run all jobs** reads the live labels and reuses per-slice cache records (`ci-linux`, `ci-windows`, `ci-macos`, `ci-binaries`) so passed slices do not run again. A later push gets a light run when the pull request comes from a branch of this repository and the same code already passed for every selected slice. Other code merged into `main` changes the merge commit and triggers a fresh run, while a change of only requirement files on `main` keeps the same code. A pull request from a fork with code always runs its selected slices in full; a pull request from a fork that changes only requirement files gets a light run for each push |
| Release, one | The release pull request, with the document updates and the archive of each change that no wave archived | Exact application version preparation uses [the preparation checks](#verification-for-the-intended-outcome). An archive or other edits alongside it use the ordinary program path. |

CI keeps a separate cache record for the site and each slice (`ci-linux`, `ci-windows`, `ci-macos`, `ci-binaries`), saved by `ci-ok` when that slice runs and passes. Adding `ci:macos` after the Linux slice passed and clicking **Re-run all jobs** reuses matching Linux and site passes and selects `smoke-tests-macos`. The site key includes the actual guide text so a reverted edit needs a matching site pass too.

Each merge also starts one Linux-only run for the push to `main` (or the applicable [lighter checks](#verification-for-the-intended-outcome) for eligible changes), so `ci.yml` never competes with `release.yml` for macOS or Windows runners on release commits. CI keeps slice cache records only for a pull request, so the run for `main` does not read them.

#### Compiler store

MoonBit writes the release `mission-control` command as one C file of about 600 MB, and `clang` needs 10 to 18 minutes for it on a GitHub machine. The Linux jobs `build`, `test-browser` and `smoke-tests-linux` keep the results of the C compiler in a store (`ccache`), in the cache of GitHub. Each job still makes the C from the sources, links its own program and runs all its tests.

- **Inputs of a result.** The C source, the content of each included header, the options and the text of `clang --version`. A job compiles the file again when one of them is different. The C has the line numbers of the sources, so an edit that moves the lines of a program file also compiles again. An edit of only a test file does not.
- **One writer.** Only `build` saves the store, and only with a new result. A store has about 30 MB. A pull request reads its own stores and the stores of `main`. A run on `main` reads only the stores of `main`.
- **Maximum age.** Each calendar week (UTC) starts with an empty store.
- **Problems.** When the setup of the store fails, the job writes a warning and compiles without it.
- **Release files.** The workflows that build or verify release files never use the store. `scripts/compiler-store.mbtx` tests this, also for the actions that they call.

The run summary shows for each of the three jobs if it compiled the release command. In the mode `reuse` of the [pull request pass](#pull-request-pass-on-main), most runs on `main` skip `build`, so mostly the nightly run saves the store of `main`. Until then, each pull request can compile the command one time after a merge that changed it.

#### Pull request pass on main

The run for a push to `main` looks for a proven pull request pass: a run of the merged pull request that passed every Linux job, the browser job, the site and `ci-ok`, on a tree that is equal to the tree of the merge. When other code merged first, the trees are different and there is no proof. The run writes the result and the source run to its log and its summary. A lookup error or a missing fact gives no proof, and then CI runs every selected job.

One constant, `reuse_mode` in `scripts/ci-scope.mbtx`, sets what CI does with a proof:

| Mode | Effect of a proven pull request pass |
| --- | --- |
| `report` (now) | The run for `main` only reports the proof, and runs each selected job |
| `reuse` | The run for `main` runs only the lint job. The release plan and the fast-track workflow count the pull request run as the CI result of the commit |

In the mode `reuse`, an up-to-date pull request with one push thus has one Linux code run, and its merge has a run of only the lint job. To change the mode, or to go back, change the constant in a pull request of its own. The owner decides after at least 10 merges with the mode `report`. For each proof, the log of the lint job in the two runs must name the same tree.

`ci.yml` also runs each night at 05:00 UTC on the head of `main`. It runs every Linux job, unless a direct run (`push`, `merge_group`, `workflow_dispatch` or `schedule`) of the same commit already passed all of them. It finds unstable tests that a short run on `main` cannot find. A failed job in an attempt of a direct run removes the proof of that commit, also when a later attempt passed.

A campaign with one wave has three pull requests. Each more wave adds one pull request, and thus a minimum of two Linux-only CI runs: one for the pull request and one for the push to `main` (in the mode `reuse`, [only the lint job](#pull-request-pass-on-main) after a proven pass). A fix that is not related to the campaign uses the standard flow.

A file of the factory is code for CI. A requirements pull request that also changes `SOFTWARE_FACTORY.md`, `AGENTS.md`, a skill, or another program input gets a full run, and its merge gets a full run for `main`. Estimate the cost of a campaign from the files that its pull requests change.

#### Wave plan

- At the start of the campaign, the agent proposes the waves, from the dependencies between the changes and the size of each change. The owner approves the plan, and the issue of the campaign records it.
- Use one wave, unless one of these is true:
  - Other changes need a change on `main` early, so that they can build on it.
  - The diff of one wave is too large for one review.
- A change of a later wave can change the requirements of a change of an earlier wave with a normal `MODIFIED` block, because the earlier wave archived it on `main`.
- When the plan changes during the campaign, the agent asks the owner again and updates the record.

#### Requirements of a later wave

- The requirements pull request has the OpenSpec changes of the first wave only. For each change of a later wave, the issue of the campaign has a scope note: its purpose, its scope and the changes of the earlier waves that it needs. A scope note is not an OpenSpec change folder, because `openspec validate` rejects a change with no delta spec.
- Write the OpenSpec changes of a later wave on the integration branch of that wave, after the wave before it merges. They then use the facts of the code of the earlier waves. Run the adversarial review of each of them before its first task. They land in the integration pull request of the wave, with their code.
- The reason: one review finding can change the model of several changes. When only the first wave has requirements, the finding changes only the changes of that wave.
- When the design of a change of an earlier wave depends on a change of a later wave, the later change belongs in the earlier wave, and the wave plan says so. A later change can still modify an earlier requirement with a `MODIFIED` block, as the wave plan above says.

#### Branches

- Make the integration branch of the first wave from `main` after the requirements pull request merges. Make the integration branch of each later wave from `main` after the pull request of the wave before it merges. If work starts before that merge, rebase it on `main` after the merge.
- Make one working branch for each change, from the integration branch of its wave. When a change needs a different change of the same wave, start its branch from the branch of that change.
- Merge a working branch into the integration branch when its change is complete and reviewed. Merge often, because a conflict between two changes is smaller when you find it early.
- Do not merge a generated file by hand. After a merge into the integration branch, run the task that makes the file, for example `mise run web:bundle`, and commit the result.


#### Checks

- A yes to the question at the start of a campaign is the explicit signal that [test-director](.agents/skills/test-director/SKILL.md) needs. After a yes, a working branch can use `Focused` mode for the capabilities of its change, or `Rapid Prototyping` mode. Report the mode and each check that you defer, as that skill tells you.
- A merge of a working branch into the integration branch of its wave is not the merge that needs `Strict`. The testing skill has this exception for the campaign flow with landing waves, in section 6 of its [invariants](.agents/skills/test-director/references/non-negotiables.md). Each other invariant of that file applies to a working branch.
- A push of a working branch to a remote still runs the pre-push hook of `lefthook.yml`: lint and validate. The campaign flow with landing waves does not change the hook. No CI run starts for that push, because the branch has no pull request to `main`.
- The landing is strict. The integration branch of a wave graduates to `Strict` mode before its pull request opens. It passes the [pre-push and pre-PR gate](.agents/skills/test-director/references/strict-mode.md), using the [verification record](#verification-for-the-intended-outcome). The same rule applies to each later push.
- Tick a task in `tasks.md` after its code passes `Strict`. Put the ticks into the first push of the integration pull request of its wave, because a later push cancels a run that is in progress.
- A task must not need text in the description of a pull request, because the description does not exist before the first push. Record a measurement or other evidence of a task in the issue of the campaign, and verify it there. The description of the pull request then copies it.
- Apply the minimal matching `ci:*` label (`ci:windows`, `ci:macos`, `ci:binaries`, or `ci:full`) on an integration pull request when the wave touches OS-specific behavior (processes, paths/links, C files, `apps/desktop-host/`, `kits/`, `scripts/dist.mbtx`, or `.github/workflows/`). `ci-ok` gates on every selected slice; if a labeled macOS runner is starved during an outage, removing `ci:macos` and selecting **Re-run all jobs** unblocks `ci-ok`. Normal releases run fast built-artifact macOS and Windows verification before publication (with admin-audited `workflow_dispatch` overrides requiring `attestation_reason` and resumable `reuse_run_id` artifact reuse available during runner outages).

#### Reviews

- The adversarial review of a change comes before its first task. For a change of the first wave, do it before the requirements pull request opens when you can. A finding then changes the requirements before they merge. For a change of a later wave, do it on the integration branch of its wave. Run one review of each change, not more rounds: the section "Number of reviews" of `.agents/skills/adversarial-review/SKILL.md` gives the rule.
- The code review of a change comes before its working branch merges into the integration branch. The reviewer then reads the diff of one change, not the diff of the wave.
- Requirements can change after the requirements pull request merges. Put the update into the integration pull request of the wave of the change, with the code that caused it.

#### Releases

- The release pull request is the pull request that `mise run release:prepare` opens. Add the document updates and the archives as commits on its branch. Push them, then run `mise run release:refresh`.
- The document updates of the release pull request are the documents of the campaign as a whole, such as the highlights. For the user documentation of a change, see the user-documentation item of section 7 of the [code-review checklist](.agents/skills/code-review/SKILL.md).
- The release pull request has the title `chore(release): vX.Y.Z`, so its contents get no line of their own in the changelog. Code that needs a line goes into an integration pull request.
- Merge an integration pull request with a squash merge. It gives one line in the changelog for its wave. Write its title for the changelog, and name each change in the highlights of the release.

### CI-optimized campaign flow

The CI-optimized campaign flow integrates the changes of a campaign on one integration branch, in squash waves, without pull requests. It delivers them in one final pull request to the target branch, usually `main`. A squash wave is one squash commit on the integration branch.

A push of a branch other than `main` starts no CI run (see [Branches](#branches-1) for one exception), and a squash wave opens no pull request. So the campaign gets one full CI run, for the final pull request, on the complete result, and one run for the merge.

A campaign with four changes has these squash waves, in this order:

1. The requirements wave: the OpenSpec changes of the four changes.
2. One squash wave for each change, in the order of their dependencies.
3. The archive wave: the ticks and the archive of each complete change.

Then one final pull request goes from the integration branch to the target branch.

```mermaid
flowchart LR
  T["main"] --> I["campaign/name/integration"]
  I --> A["campaign/name/change-a"]
  I --> B["campaign/name/change-b"]
  A --> C["campaign/name/change-c"]
  A -- "squash wave" --> I
  B -- "squash wave" --> I
  C -- "rebase --onto, then squash wave" --> I
  T -- "merge of main" --> I
  I -- "final pull request, merge commit" --> T
```

The requirements wave and the archive wave are not in the diagram. `change-c` needs `change-a`, so its branch starts from the branch of `change-a`.

#### Roles

- One orchestrator owns the integration branch. It makes the branches, starts the workers, integrates the squash waves in the order of their dependencies, merges the target branch, and opens the final pull request.
- A worker owns one change, in its own worktree and on its own working branch. A worker does not push to the integration branch.
- An orchestrated environment can run each worker, for example a T3 Code thread or an Orca workspace. The rules of the flow are the same in each environment.
- When one agent does each change in sequence, it has the role of the orchestrator and of each worker. The rules of the flow do not change.

#### Branches

- Make the integration branch `campaign/<name>/integration` from the target branch. For the campaign `extensions`, it is `campaign/extensions/integration`. Do not name it `campaign/<name>`: Git cannot keep a branch `campaign/<name>` and a branch `campaign/<name>/<change>` together.
- Make one working branch `campaign/<name>/<change>` for each change, in its own worktree, from the integration branch. For the change `add-kits`, it is `campaign/extensions/add-kits`.
- A worker pushes its working branch to a remote only to share it with a worker on a different machine. The push runs the pre-push hook of `lefthook.yml`. It starts no CI run, unless it changes the file of a workflow that has a path trigger, for example `.github/workflows/copilot-setup-steps.yml`.
- Push to the integration branch only squash waves and merges from the target branch. Do not rebase or force push the integration branch, because each working branch starts from it.
- Merge outstanding target commits into the integration branch before pushing for merge, or earlier for a dependency, conflict or branch rule. Run the tasks that make generated files, for example `mise run web:bundle`, and add their result to the same merge commit.
- When a worker starts a working branch from the working branch of a different change, it records the fork commit F in the issue of the campaign. After the squash wave of that change, the worker runs `git rebase --onto campaign/<name>/integration F`. Then no commit of the other change is in the branch a second time. A `git merge-base` at the time of the rebase does not give F when the other change was amended.

#### Squash waves

- Integrate a change when it is complete and reviewed. Run `git merge --squash` of its working branch into the local integration branch. Do not open a pull request.
- Run the tasks that make generated files, for example `mise run web:bundle`, and put each generated file that the wave changes into the squash commit. Do not merge a generated file by hand.
- Give the squash commit a Conventional Commits title, for example `feat(extensions): add guest kits`. The title is the changelog line of the wave.

#### Gate of a squash wave

- Before you push a squash wave, the integration branch with the wave passes lint, validation and the applicable checks for affected behavior on the platform that runs the work. See [Local CI proxy](#local-ci-proxy).
- A run on a different platform is optional, unless the user asks for strict checks on each system. Then each squash wave also passes on each system that the user names, before you push it. `mise run ci:local -- --linux` is optional. See [Execution environments](#execution-environments).
- Record each revision, platform, architecture, scope, results, reused evidence and deferred jobs. Put this report in the body of the squash commit and in the comment on the issue of the campaign.

#### Recovery of a squash wave

- When a squash wave fails its gate, or its squash merge has a conflict, do not push it. Reset the local integration branch to its last pushed commit, for example `git reset --hard origin/campaign/<name>/integration`, and give the change back to its worker.
- The worker merges the integration branch into its working branch, corrects the change or resolves the conflict there, and reports the change again. The orchestrator then tries the squash merge again.

#### Checks and ticks

- A yes to the question at the start of a campaign is the explicit signal that [test-director](.agents/skills/test-director/SKILL.md) needs. A working branch can use `Focused` mode for the capabilities of its change. Report the mode and each check that you defer, as that skill tells you.
- A squash wave does not need the `Strict` gate. Its gate is the gate of a squash wave above.
- The integration branch passes the `Strict` gate before the final pull request opens, and again before each later push to that pull request. The testing skill has the same exception, in section 6 of its [invariants](.agents/skills/test-director/references/non-negotiables.md).
- Record the platform and the commit of each `Strict` run in the issue of the campaign.
- Tick the tasks after the integration branch passes the `Strict` gate. The ticks go into the archive wave, in the first push of the final pull request. No squash wave before it has a tick.
- Record a measurement or other evidence of a task in the issue of the campaign, not only in the description of the pull request.

#### Reviews and records

- Each squash wave gets the code review of its diff before its squash merge. The reviewer reads the diff of one change. When the review gives a blocking finding, do not integrate the wave until the worker closes the finding.
- Record the change, the review verdict, and the platforms and commit of the gate in the body of the squash commit and in a comment on the issue of the campaign.

#### Delivery checks

- Run the `delivery-manager` agent at the checkpoints of [Stages of a change](#stages-of-a-change). The [delivery manager skill](.agents/skills/delivery-manager/SKILL.md) gives the method.
- For a working branch, the base is the integration branch, so the check reads only that change. For the integration branch, the base is the target branch.
- For the requirements wave, the line budget is 2,000 lines for each change of the wave. For example, a requirements wave of five changes has a budget of 10,000 lines. Without it, the check asks to cut a campaign only because it has more than one change.
- Run it on the integration branch before the final pull request opens.

#### Requirements wave

- The first squash wave has the OpenSpec changes of the campaign: proposals, designs, delta specs and tasks. Its gate is the gate of a squash wave.
- Run the adversarial review of each change before its first code task, and thus before a squash wave with its code. Run one review of each change: the section "Number of reviews" of `.agents/skills/adversarial-review/SKILL.md` gives the rule.

#### Order before the final pull request

1. The squash wave of each change.
2. The `Strict` gate on the integration branch, with its record in the issue of the campaign.
3. The archive wave.
4. The ticks, in the archive wave.
5. The `delivery-manager` agent on the integration branch.
6. The final pull request. Its first push has the archive wave with the ticks.

#### Archive wave

- The archive wave is the one squash wave after the `Strict` gate. Tick each complete task, and archive each complete OpenSpec change of the campaign, in one squash wave.
- The archive wave changes only `openspec/`. It needs no second `Strict` run, but it passes `mise run validate:openspec` before the push.
- Keep each change that is not complete in `openspec/changes/`. Name it and its open tasks in the description of the final pull request.

#### Final pull request

- When the steps of [Order before the final pull request](#order-before-the-final-pull-request) are done, open one pull request from the integration branch to the target branch.
- Its description lists each squash wave with its change, its review verdict and the platforms of its gate, from the comments on the issue of the campaign.
- The reviewer checks the integration of the squash waves. Each squash wave already had its code review, so do not review each wave again.
- When a CI job fails, add a squash wave with the correction to the integration branch. The integration branch passes the `Strict` gate again before you push it, as before each later push to the final pull request. The pull request then runs CI again.
- Merge it with a merge commit after `ci-ok` passes. The target branch then has each wave commit, and the changelog has one line for each squash wave and none for a merge commit. A squash merge gives one line for the whole campaign.
- Apply the minimal matching `ci:*` label (`ci:windows`, `ci:macos`, `ci:binaries`, or `ci:full`) on the final pull request when the campaign touches OS-specific behavior. `ci-ok` gates on every selected slice.

#### Release

- When the owner wants a release, cut it after the merge with the [release process](docs/guides/release-process.md), from the target branch, in its own release pull request. For `main`, run `mise run release:prepare`.
- The release pull request is the second and last pull request of the campaign.

#### Cleanup

Stale worktrees and branches hide the state of a campaign and fill the disk of each machine.

- When you push a squash wave, or a change of the campaign stops, remove the worktree of the change. Delete its working branch on each machine and on each remote. Do this after each dependent working branch has its fork commit recorded.
- When the final pull request merges, or the campaign stops, delete the integration branch and each remaining working branch of the campaign, on each machine and on each remote. Remove each remaining worktree. Then run `git worktree prune` and `git fetch --prune`.
- For a campaign that stops, record the last commit of the integration branch in the issue of the campaign first.
- When an orchestrated environment, for example a T3 Code thread or an Orca workspace, made a worktree, remove it with the tool of that environment. `git worktree remove` alone can leave a stale record there.
- To check, run these three commands. They show no worktree and no branch of the campaign:

  ```shell
  git worktree list
  git branch --list "campaign/<name>/*"
  git ls-remote --heads origin "campaign/<name>/*"
  ```

### Start of a campaign

When the work has more than one change, ask the user before the first task:

> Does this campaign use a campaign flow, and which one? The CI-optimized campaign flow is the default: one integration branch with a squash wave for each change, no pull request for a wave, a gate on the platform that runs the work, `Strict` checks before one final pull request, and one release pull request. The campaign flow with landing waves has one requirements pull request for the first wave, one integration pull request for each landing wave, one release pull request, narrowed checks on the working branches, and `Strict` checks at the landing.

Record the answer and the name of the flow in the issue that tracks the campaign. For the campaign flow with landing waves, also propose the wave plan, ask the owner to approve it, and record the plan in the issue.

Do not select a campaign flow before the user answers. An agent that works without a user decides with the metrics below.

### Spike flow

A spike is a time-limited investigation that answers concrete architectural, design or performance questions with real code and measured evidence before a change or campaign is designed. Its result is a written finding, not merged code.

#### Before a spike starts

- Open a tracking issue for the spike that states the concrete questions it must answer, what it will build to answer them, and the wall-clock time limit.
- Get the owner's approval for the plan and the time limit before starting work, and record the approval in the tracking issue.

#### Time limit

- Every spike has an explicit wall-clock time limit (for example, 2 hours).
- When the time limit ends, stop work at once and write the findings, finished or not. Do not extend the spike quietly or polish unfinished spike code.
- Record the actual wall time used alongside the time limit in the findings.

#### Branches and cleanup

- Make the branch `spike/<name>` from `main` (for example, `spike/shell-home`).
- A spike branch is never merged into `main` or any integration branch, and opens no pull request.
- Pushing a spike branch to a remote is optional (for example, to inspect or run it on another machine). Because it has no pull request, pushing it starts no CI run unless it changes a workflow file with a path trigger.
- After the findings are recorded and any resulting decisions are settled, delete `spike/<name>` locally and on each remote, remove any worktree created for the spike (using the tool of an orchestrated environment when one created it), and stop and clear any temporary test instance.
- If screenshots or other visual evidence were pushed to a separate `evidence/<name>` branch (for example, `evidence/spike-shell-home`), keep that evidence branch when links in issues or documents point to it.

#### What a spike skips and what still applies

- A spike skips unit, law and acceptance tests, code review, adversarial review, OpenSpec changes (`openspec/`), delivery checkpoints, pull requests, release files and the `Strict` gate. The testing skill states the same exception for a spike branch that is never merged in section 6 of its [invariants](.agents/skills/test-director/references/non-negotiables.md).
- Build only the generated or bundled artifacts needed to run the spike and answer its questions. For example, a web UI spike can skip release artifacts while still building `pkgs/server/ui/bundle.mbt` so the server can serve the running prototype.
- The staged formatting hook in `lefthook.yml` still applies. Check that the spike compiles cleanly with `moon check --deny-warn` separately. Never use `--no-verify`.
- Security and secret-handling rules still apply: never commit tokens, secrets, cookies or view keys, and never include them in screenshots, logs or findings.

#### Written findings

A spike is not complete until its findings are written, even when the time limit ends before every planned piece is built.

- Record the findings in the tracking issue of the spike. Record the decisions settled from the spike in the product knowledge bundle (when the work belongs to a product with one) or in the tracking issue, so they feed directly into the proposal and design of the next change.
- Include each of these in the written finding:
  - **Branch, commit and wall time:** the spike branch name, head commit SHA (and evidence branch, if any), and actual wall time used against the time limit.
  - **Answers and measurements:** a direct answer to each question of the spike, backed by measured numbers, the commands run and concrete code references (`path:line`).
  - **What was built and what is hard-coded:** what actually ran versus what was stubbed or hard-coded, so nobody mistakes spike output for live behavior.
  - **Design inputs and open decisions:** concrete facts, rough scope and the open decisions that the proposal and design of the next change must settle.
  - **Rules followed:** confirmation that the spike followed the rules above (no merge, no pull request, pre-commit hook passed without `--no-verify`).

## Factory check lifecycle

The check's directory is its stage. Keep candidates in `checks/drafts/<id>/`
and checks selected by validation in `checks/baseline/<id>/`. Each check owns
`check.mbtx`, a `README.md` with its purpose and limits, and `fixtures/` with
valid and defective inputs. `scripts/checks.mbtx` is the mise entrypoint.
See [checks/README.md](checks/README.md) for commands and execution order.

- **Draft:** Run it explicitly with `mise run checks -- draft <id>`. Default
  validation does not load drafts. To revise an accepted check, copy it to a
  draft with the same ID; the baseline version continues to run.
- **Promotion:** Record evidence that the candidate accepts valid fixtures,
  rejects defect fixtures, and passes a trial against the repository. Complete
  the applicable design and code reviews under the shared review skills. Then
  propose its move into `baseline/` in the normal Git change. A replacement
  retains the same ID and is reviewed against the previous baseline version.
- **Acceptance:** The baseline change becomes accepted when it lands on `main`
  through the normal Strict and `ci-ok` gates. A proposed move on a branch does
  not waive a known blocker. Record the reviewed scope and relevant checked
  inputs; changed source, dependencies, configuration, toolchain or targets
  invalidate the affected evidence.
- **Removal or rollback:** Use a reviewed Git change and record why the check
  is removed or restored. Keep one version of each ID in the baseline.

Keep tracked `.gitkeep` files in both stage directories. Discovery ignores only
that marker. A missing stage fails; an existing empty baseline reports zero
checks. Do not infer promotion from a draft passing once, a review budget, or
a status field. There is no separate promotion service or evidence cache.

## Execution environments

GitHub is not the only place that can run a check. Each check is a mise task or a plain command, so a user can run it on a machine without GitHub.

Some users have a shared environment for agents, such as Rex, Orca, T3 Code or Herdr, with machines of more than one system. An agent in such an environment can run a scenario on a machine of the system that the scenario needs. This helps most for macOS, because GitHub often has no free macOS machine and cancels a job that waits for 15 minutes.

- `.github/actions/smoke-tests/action.yml` lists the tests that are different on each system. Each `run` step there is a command that you can run on a machine of that system.
- In each campaign flow, a run on a different system is an option and not a gate. Use it when a change touches code that is different on each system, or when the queue for a macOS machine is long. See the [cross-platform rules](CODING_STANDARDS.md#6-cross-platform-rules).
- The run becomes a gate when the user asks for strict checks on each system.
- In the CI-optimized campaign flow, the gate of a squash wave runs on the platform that runs the work. See [Gate of a squash wave](#gate-of-a-squash-wave).
- Say in the pull request which systems you used, and for which commit.
- Such a run is evidence for the pull request. It does not replace a CI job. `ci-ok` stays the gate for a merge, and the consolidated macOS and Windows verification of the Release workflow stays the gate for publication unless an administrator explicitly invokes `skip_macos_smoke` or `skip_windows_smoke` via `workflow_dispatch`.
- The machines of one user are not a resource of the project. Ask the user which systems are available. Do not write the name of a machine into this file, a requirement or a script.

### Local CI proxy

`mise run ci:local` runs the CI checks on a local machine, as a proxy for GitHub CI. It runs mise tasks, one after the other, and gives a report with the platform and the result of each step.

| Level | Command | Steps |
| --- | --- | --- |
| `wave` (default) | `mise run ci:local -- --level wave` | `lint`, `validate`, `test`. Gate of a squash wave. |
| `check` | `mise run ci:local -- --level check` | The steps of `wave`, then `test:launch`, `test:rego-wasm`, `test:extension-kits`, `build`. `mise run check` runs this level. |
| `full` | `mise run ci:local -- --level full` | One step for each check of the jobs of `ci-ok` and of the smoke tests. The report names the steps that it does not run, with the reason. |

- `--fail-fast` stops after the first failed step. Without it, the proxy runs each step and reports each result.
- `--report <file>` writes the report as JSON. The text report goes to the standard output.
- `--linux` also runs the level in a Linux container of Docker Compose (`.config/ci-local/`), from a new clone of the commit of `HEAD`. `--linux-platform linux/amd64` or `linux/arm64` selects the platform of the container. When no container runtime answers in 60 seconds, the report shows the Linux run as unavailable with the reason, and the native run alone gives the exit code.
- The container is as a GitHub Linux runner: the user `runner`, an init process, and 4 processors. The container runtime needs at least 4 processors; with fewer, the report shows the Linux run as unavailable with the reason `TooFewProcessors`. On a Linux host, `.git` must be readable by UID 1001 (`runner`), so repositories created under `umask 0077` need `chmod a+rX` on `.git`. The container run passed with Docker Desktop on a Windows arm64 machine, on the default platform. A run with `--linux-platform linux/amd64` and a run on a Linux or macOS host are not yet verified.
- A run of the proxy is evidence. It does not replace a CI job, and `ci-ok` stays the gate for a merge.
- CI and every local level use the normal native test run. To investigate a compiler difference, run `mise run test:native-zig` manually. It repeats the native tests with Zig as the C compiler. Release cross-builds use Zig independently.
- Follow the [Strict landing gate](#verification-for-the-intended-outcome). The proxy can supply evidence for it.
- When the orchestrator of a CI-optimized campaign gates a squash wave, it can use the proxy or targeted checks on the integration branch, on the platform that runs the work. `--linux` is optional. The orchestrator puts the text report in the body of the squash commit and in the comment on the issue of the campaign.

## Metrics

An agent that works without a user needs facts to select a flow. The facts come from one script that the team maintains. An estimate is not sufficient.

- Run `mise run factory:metrics` (`scripts/factory-metrics.mbtx`) to measure the CI load of this repository from GitHub. It accepts two optional arguments after `--`: `--days <1..90>` (default `14`) and `--json` (one JSON document on standard output). It changes nothing in the repository and sends only read requests to GitHub.
- The script reports these measurements:

| Measurement | Meaning |
| --- | --- |
| `runs` | Counts of workflow runs in the window: `total`, `cancelled`, `active` (queued or in progress), `rerun` (more than one attempt), and `scope_unknown` |
| `run_wait` | Seconds from when GitHub queued a single-attempt run to when its first job started (`count`, `median`, `p90`, `max`) |
| `run_time` | Seconds from queue to end for completed single-attempt non-cancelled runs in three groups: `full`, `light`, and `light_with_macos` |
| `job_wait` | Seconds from when a job was ready to when a runner started it, for `all` and for each runner system (`linux`, `windows`, `macos`, `other`) |
| `jobs_without_machine` | Lower-bound wait in seconds for cancelled jobs that waited with runner number 0 and no steps, for each runner system |
| `jobs` | Counts of latest-attempt read jobs: `total`, `skipped`, `carried_over` (result of an earlier attempt), `waiting`, and `not_measured` |
| `runs_per_pull_request` | Number of `pull_request` runs for each pull request that had at least one run in the window (`count`, `median`, `p90`, `max`) |
| `runs_without_pull_request` | Number of `pull_request` runs that could not be matched to a single pull request |
| `open_pull_requests` | Open pull requests at the time of the read: `total` and `draft` |
| `run_failures` | Failure and recovery counts across runs in the window: `passed_first_attempt`, `retry_recovered` (multi-attempt runs with a prior failure or starvation that later passed), `rerun_without_failure` (multi-attempt passes with no prior failure, such as coverage expansion), `failed_terminal`, and `runner_starved_runs` (independent overlapping count including cancelled runs) |
| `retry_cost` | Elapsed seconds from initial run creation (`created_at`) to latest attempt start (`run_started_at`) for multi-attempt runs that had a prior failure or runner starvation (`count`, `median`, `p90`, `max`; `count=0` when empty) |
| `failed_jobs` | Per-job failure and starvation breakdown mapped to canonical privacy-safe CI job labels (`other` for unknown names), ordered by `total_failures` descending then job name ascending (`retry_recovered`, `terminal_failures`, `unresolved_failures`, `runner_starved`), excluding aggregate `ci-ok` when a concrete job failed in the same attempt |

- For light runs that passed, `run_time.light_with_macos` holds the runs in which at least one job started on a macOS runner, and `run_time.light` holds the other light runs. A skipped macOS job does not move a run into `light_with_macos`: for example, run `47599030270` passed in 56 seconds with a skipped macOS job, so it is in `run_time.light`.
- A pull request without a run in the window is not in `runs_per_pull_request` and does not add a 0 value.
- Review `run_failures`, `retry_cost`, and `failed_jobs` at campaign start and retrospectives: `delivery-manager` uses rising `retry_recovered`, `retry_cost`, or `runner_starved_runs` to surface systemic CI drag during convergence checks, and `test-director` uses recurring `failed_jobs` entries to schedule root-cause stabilization rather than blind retries.
- This file has no thresholds at this time. The first results of the script give the baseline, and the thresholds come after that.
- While this file has no thresholds, an agent without a user uses the standard flow. The exception is a campaign for which the owner already selected a campaign flow. Then the agent uses that flow. The agent runs `mise run factory:metrics` and records the report in the issue of the campaign.
- When a campaign shows that a rule in this file is incorrect or missing, change the rule in the release pull request or the final pull request of that campaign. When a new measurement is necessary, add it to the script.

## Changes to the factory

- Change a rule only in its source of truth. This file points to the rule and does not copy it.
- Some rules of the delivery flows are also in a requirement or a scenario of `tooling/software-factory` in `openspec/specs/`. When you change such a rule, change the requirement in the same pull request.
- When you add a part, such as a skill, an agent, a group of tasks or a workflow, add it to the table of parts.
- A new skill or agent also needs a wrapper for each tool. The agent tables in [AGENTS.md](AGENTS.md) list the wrappers.
