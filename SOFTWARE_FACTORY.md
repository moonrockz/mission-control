# Software factory

The software factory is the guidance, the skills, the agents and the automation that people and AI agents use to change Mission Control. Each part has its own file, and that file is the source of truth for its rules.

This file is the map of the parts. It is the source of truth for one subject, the delivery flows.

## Parts

| Part | What it does | Where |
| --- | --- | --- |
| Entry guidance | Tells an agent which file to read for a task | [AGENTS.md](AGENTS.md). `CLAUDE.md` imports it |
| Coding standards | The rules for architecture, domain types, tests, task scripts and platforms | [CODING_STANDARDS.md](CODING_STANDARDS.md) |
| Domain language | The terms of the product | [CONTEXT.md](CONTEXT.md) |
| Skills | The method for one kind of work | `.agents/skills/<name>/SKILL.md`. Each tool has a wrapper that points to it |
| Agents | A skill that runs with its own context: `code-reviewer`, `adversarial-reviewer`, `ui-designer`, `test-director`, `delivery-manager`, `docs-writer` | The agent tables in [AGENTS.md](AGENTS.md) |
| User documentation | Progressive-disclosure authoring blueprints, read-only doc review mode, UI-change documentation and screenshot parity triggers, anti-wall-of-text rubric, reusable OKF rule pack, and draft docs quality check | [.agents/skills/user-docs/SKILL.md](.agents/skills/user-docs/SKILL.md), `rules/user-docs.yaml`, and `checks/drafts/user-docs-quality/` |
| Delivery manager | Compares the work with the approved plan at each delivery checkpoint, from the facts of the draft check `delivery-convergence`, and gives one verdict | [.agents/skills/delivery-manager/SKILL.md](.agents/skills/delivery-manager/SKILL.md) and `checks/drafts/delivery-convergence/` |
| Requirements and designs | The requirements that the team keeps, and the changes to them | `openspec/` and the OpenSpec skills |
| Working documents | Specs, plans and scratch output that nobody commits | `.dev/` |
| Work tracking | The issues of the work in progress, with their dependencies | `.beads/` and the `bd` command |
| Tasks | Each check and each build as one command, the same on your machine and in CI | `.config/mise/config.toml` and `scripts/*.mbtx` |
| Executable factory checks | Draft candidates and the accepted baseline, with fixtures | [checks/README.md](checks/README.md); lifecycle below |
| Situation and verification ledger | Event-sourced record of reviews, findings, evidence, and non-converging loops (opt-in trial) | `pkgs/factory`, `apps/tools` (`mission-control-tools factory`), and `openspec/changes/add-factory-situation-ledger/` |
| Git hooks | Run the checks before a commit and before a push | `lefthook.yml` |
| CI | Runs the checks for a pull request and for `main`. `ci-ok` is the gate for a merge | `.github/workflows/`, and "CI checks" in [AGENTS.md](AGENTS.md) |
| Tutorials | Take a user or an integrator from an empty folder to a working result. The suite runs each tutorial with the real command | `docs/tutorials/`, `tests/tutorials-acceptance` and `mise run test:tutorials` |
| Releases | The version, the changelog and the publication | [docs/guides/release-process.md](docs/guides/release-process.md) |

## Stages of a change

A change goes through these stages. Each skill states its own gate, so this table does not repeat it.

| Stage | Skill, agent or task |
| --- | --- |
| Explore the problem | `openspec-explore` |
| Write the proposal, the design, the requirements and the tasks | `openspec-propose` |
| Try to prove the proposal wrong | `adversarial-review` |
| Build and test | `openspec-apply-change`, `test-director`, `ui-design`, `user-docs` |
| Compare the diff with the standards (and review user docs / UI screenshot parity for user-facing changes) | `code-review`, `user-docs` (doc review mode) |
| Land the code on `main` | A pull request and `ci-ok` |
| Move the requirements into the main specs | `openspec-archive-change` |
| Publish | The release process |
| Keep the work converging on delivery, at each delivery checkpoint | `delivery-manager` |

A delivery checkpoint is a fixed point at which the agent that does the work runs the `delivery-manager` agent with a new context and follows its verdict before its next step:

- after the agent writes the proposal, specs, design and tasks of a change;
- after the agent corrects a change for a review;
- before the agent opens a pull request;
- before an agent that works without a user ends its turn.

An agent that is off track does not know it. So the checkpoint is fixed, and the facts come from a script, not from the judgment of that agent. The skill gives the method and the form of the verdict.

## Delivery flows

A delivery flow is the path of the work from a branch to `main`.

CI runs for a pull request to `main`, for `main` and for the merge queue. It does not run for a branch that has no pull request. So the number of pull requests sets the load on CI and on the reviewers.

### Work during a wait

This rule applies to each delivery flow.

- While a step waits for CI, for a review or for a merge, start the next task that does not need that step. For example, in the standard flow, start the next task of the change while CI runs for its pull request. In the campaign flow, while CI runs for the requirements pull request, make the integration branch of the first wave from the requirements branch and the working branch of a change from it, and rebase the integration branch on `main` after the merge.
- An agent that works without a user ends its turn only when no task can start. It then names the step that blocks each remaining task, for example a merge that waits for the owner.
- Before an agent without a user ends its turn, it runs the `delivery-manager` agent. See [Stages of a change](#stages-of-a-change).

### Guides and tutorials of a change

This rule applies to each delivery flow.

- A change that alters what a user or an integrator sees updates a guide (`docs/guides/`), a package guide (the README of a package in `packages` of `site/site.json`) or a tutorial (`docs/tutorials/`) in the same change.
- What a user or an integrator sees: a CLI command or its output, a configuration key, the web UI, the extension contract, and the public API of a published module. A change of only private code of a package, of a test or of a task script is not such a change.
- The page lands in the same pull request as the change: in the standard flow, the pull request of the change; in the campaign flow, the integration pull request of its wave. A reviewer of a working branch thus looks for the page in the diff of the change. The release pull request keeps the documents of the campaign as a whole, such as the highlights.
- When a page already describes the new behavior, for example after a fix that makes the command do what the guide says, no page changes. The author or the reviewer names that page and its section. A claim without a page and a section is a finding of the code review.
- `mise run test:tutorials` finds a tutorial that the change makes wrong. The code review finds a missing page. The section [Tutorials](docs/WRITING_FOR_THE_SITE.md#tutorials) of `docs/WRITING_FOR_THE_SITE.md` gives the rules of a tutorial.

### Standard flow

One change has one branch and one pull request. This is the default. Use it for a single change, for a fix, and for work that is not a part of a campaign.

### Campaign flow

A campaign is a group of related changes that one or more agents make in the same period and deliver together.

When many agents each open a pull request, the pull requests wait for CI and for each other. Then the queue sets the delivery time, and the work does not. The campaign flow keeps the work on branches, where no CI run is necessary, and delivers it in a small number of pull requests. The work sets that number, through the landing waves.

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
| Integration, one for each wave | The code of the changes of the wave, from the integration branch of the wave. Each complete change is archived. For a later wave, also the OpenSpec changes of the wave | A full run for the first push. A later push gets a light run only when the pull request comes from a branch of this repository and the same code already passed in this pull request (CI has a record of that passed code). The code of a run is the code files of the merge with `main`, so other code that merges into `main` gives a full run, while a change of only requirement files on `main` keeps the same code and can still get a light run. A pull request from a fork with code always gets a full run; a pull request from a fork that changes only requirement files gets a light run for each push |
| Release, one | The release pull request, with the document updates and the archive of each change that no wave archived | The same as an integration pull request |

CI keeps a separate record for the macOS smoke tests. A later push with code that passed can thus still run them, until they passed for that code. Such a run skips most jobs and still takes minutes.

Each merge also starts one run for the push to `main`. That run is a full run when the merge has code, and a light run when the merge has only requirement files. CI keeps the record of the code that passed only for a pull request, so the run for `main` does not use it.

A campaign with one wave has three pull requests. Each more wave adds one pull request, and thus a minimum of two full CI runs: one for the pull request and one for the push to `main`. A fix that is not related to the campaign uses the standard flow.

A file of the factory is code for CI. A requirements pull request that also changes `SOFTWARE_FACTORY.md`, `AGENTS.md`, a skill, or a different file outside `openspec/changes/`, `openspec/specs/` and `openspec/ears.yaml` gets a full run, and its merge gets a full run for `main`. Estimate the cost of a campaign from the files that its pull requests change.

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
- A merge of a working branch into the integration branch of its wave is not the merge that needs `Strict`. The testing skill has this exception for the campaign flow, in section 6 of its [invariants](.agents/skills/test-director/references/non-negotiables.md). Each other invariant of that file applies to a working branch.
- A push of a working branch to a remote still runs the pre-push hook of `lefthook.yml`: lint, validate and test. The campaign flow does not change the hook. No CI run starts for that push, because the branch has no pull request to `main`.
- The landing is strict. The integration branch of a wave graduates to `Strict` mode before its pull request opens. It passes the [pre-push and pre-PR gate](.agents/skills/test-director/references/strict-mode.md), which includes `mise run check`. The same rule applies to each later push.
- Tick a task in `tasks.md` after its code passes `Strict`. Put the ticks into the first push of the integration pull request of its wave, because a later push cancels a run that is in progress.
- A task must not need text in the description of a pull request, because the description does not exist before the first push. Record a measurement or other evidence of a task in the issue of the campaign, and verify it there. The description of the pull request then copies it.
- Look at `smoke-tests-macos` before you merge an integration pull request. Its failure does not stop the merge. The Release workflow runs the smoke tests for macOS and Windows again on the release commit, and the publication needs them to pass. A fault that the pull request showed thus stops the release until it is corrected.

#### Reviews

- The adversarial review of a change comes before its first task. For a change of the first wave, do it before the requirements pull request opens when you can. A finding then changes the requirements before they merge. For a change of a later wave, do it on the integration branch of its wave. Run one review of each change, not more rounds: the section "Number of reviews" of `.agents/skills/adversarial-review/SKILL.md` gives the rule.
- The code review of a change comes before its working branch merges into the integration branch. The reviewer then reads the diff of one change, not the diff of the wave.
- Requirements can change after the requirements pull request merges. Put the update into the integration pull request of the wave of the change, with the code that caused it.

#### Releases

- The release pull request is the pull request that `mise run release:prepare` opens. Add the document updates and the archives as commits on its branch. Push them, then run `mise run release:refresh`.
- The document updates of the release pull request are the documents of the campaign as a whole, such as the highlights. The guide or the tutorial of a change lands in the integration pull request of its wave, as [Guides and tutorials of a change](#guides-and-tutorials-of-a-change) states.
- The release pull request has the title `chore(release): vX.Y.Z`, so its contents get no line of their own in the changelog. Code that needs a line goes into an integration pull request.
- Merge an integration pull request with a squash merge. It gives one line in the changelog for its wave. Write its title for the changelog, and name each change in the highlights of the release.

### Start of a campaign

When the work has more than one change, ask the user before the first task:

> Does this campaign use the campaign flow? It has one requirements pull request for the first wave, one integration pull request for each landing wave, one release pull request, narrowed checks on the working branches, and `Strict` checks at the landing.

When the answer is yes, propose the wave plan and ask the owner to approve it. Record the answer and the plan in the issue that tracks the campaign.

Do not select the campaign flow without an answer. An agent that works without a user decides with the metrics below.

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

- `.github/workflows/smoke-tests.yml` lists the tests that are different on each system. Each `run` step there is a command that you can run on a machine of that system.
- In the campaign flow, a run on a different system is an option and not a gate. Use it when a change touches code that is different on each system, or when the queue for a macOS machine is long. See the [cross-platform rules](CODING_STANDARDS.md#6-cross-platform-rules).
- The run becomes a gate when the user asks for strict checks on each system.
- Say in the pull request which systems you used, and for which commit.
- Such a run is evidence for the pull request. It does not replace a CI job. `ci-ok` stays the gate for a merge, and the smoke tests of the Release workflow for macOS and Windows stay the gate for a publication.
- The machines of one user are not a resource of the project. Ask the user which systems are available. Do not write the name of a machine into this file, a requirement or a script.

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
| `jobs` | Counts of all read jobs: `total`, `skipped`, `carried_over` (result of an earlier attempt), `waiting`, and `not_measured` |
| `runs_per_pull_request` | Number of `pull_request` runs for each pull request that had at least one run in the window (`count`, `median`, `p90`, `max`) |
| `runs_without_pull_request` | Number of `pull_request` runs that could not be matched to a single pull request |
| `open_pull_requests` | Open pull requests at the time of the read: `total` and `draft` |

- For light runs that passed, `run_time.light_with_macos` holds the runs in which at least one job started on a macOS runner, and `run_time.light` holds the other light runs. A skipped macOS job does not move a run into `light_with_macos`: for example, run `47599030270` passed in 56 seconds with a skipped macOS job, so it is in `run_time.light`.
- A pull request without a run in the window is not in `runs_per_pull_request` and does not add a 0 value.
- This file has no thresholds at this time. The first results of the script give the baseline, and the thresholds come after that.
- While this file has no thresholds, an agent without a user uses the standard flow. The exception is a campaign for which the owner already selected the campaign flow. The agent runs `mise run factory:metrics` and records the report in the issue of the campaign.
- When a campaign shows that a rule in this file is incorrect or missing, change the rule in the release pull request of that campaign. When a new measurement is necessary, add it to the script.

## Changes to the factory

- Change a rule only in its source of truth. This file points to the rule and does not copy it.
- Some rules of the delivery flows are also in a requirement or a scenario of `tooling/software-factory` in `openspec/specs/`. When you change such a rule, change the requirement in the same pull request.
- When you add a part, such as a skill, an agent, a group of tasks or a workflow, add it to the table of parts.
- A new skill or agent also needs a wrapper for each tool. The agent tables in [AGENTS.md](AGENTS.md) list the wrappers.
