# Agent Instructions

This is a [MoonBit](https://docs.moonbitlang.com) monorepo for Mission Control. Read [README.md](README.md) for the layout.

## Read on demand (progressive disclosure)

Keep context focused by reading these references when your task enters their area:

| When your task involves | Read |
| --- | --- |
| Writing, designing, or refactoring MoonBit code, tests, or `.mbtx` scripts | [CODING_STANDARDS.md](CODING_STANDARDS.md) |
| Writing or reviewing GitHub Actions workflows and composite actions | [GitHub Actions](CODING_STANDARDS.md#github-actions) and [factory guidance](SOFTWARE_FACTORY.md#github-actions) |
| MoonBit language syntax, `moon` / `moon ide` tooling, or `.mbt.md` / `.mbtx` conventions | [.agents/skills/moonbit-agent-guide/SKILL.md](.agents/skills/moonbit-agent-guide/SKILL.md) |
| Reviewing a diff, branch, or pull request | [.agents/skills/code-review/SKILL.md](.agents/skills/code-review/SKILL.md), [.agents/factory/profile.md](.agents/factory/profile.md), and [.agents/factory/local.md](.agents/factory/local.md) |
| Auditing, measuring, grading (`0–100`, `A–F`), or tuning performance bottlenecks, hot spots, algorithms, allocations, I/O, or bundle/runtime health | [.agents/skills/performance-auditor/SKILL.md](.agents/skills/performance-auditor/SKILL.md), [.agents/factory/profile.md](.agents/factory/profile.md), and [.agents/factory/local.md](.agents/factory/local.md) |
| Running an independent, read-only performance review that weighs performance needs against module/project design principles by degrees (`0–100`, `A–F`) | [.agents/skills/performance-reviewer/SKILL.md](.agents/skills/performance-reviewer/SKILL.md), [.agents/factory/profile.md](.agents/factory/profile.md), and [.agents/factory/local.md](.agents/factory/local.md) |
| Trying to prove a proposal, design, plan, format, security boundary or tool claim wrong | [.agents/skills/adversarial-review/SKILL.md](.agents/skills/adversarial-review/SKILL.md) |
| Defining, changing or using a domain term in a conversation, a proposal, a design, a guide or a diff | [.agents/skills/domain-language/SKILL.md](.agents/skills/domain-language/SKILL.md) |
| Planning or running tests, choosing verification modes (Strict, Focused, Rapid Prototyping), or locating test suites | [.agents/skills/test-director/SKILL.md](.agents/skills/test-director/SKILL.md), [.agents/factory/profile.md](.agents/factory/profile.md), and [.agents/factory/local.md](.agents/factory/local.md) |
| Working inside `apps/web/` (Rabbita UI sub-packages, purity, SVG assets, bundle) | [apps/web/AGENTS.md](apps/web/AGENTS.md) |
| Designing, implementing, or reviewing Mission Control web UI in Rabbita and `rui` | [.agents/skills/ui-design/SKILL.md](.agents/skills/ui-design/SKILL.md) |
| Auditing an interface or independently reviewing interaction, readability and accessibility | [ui-ux-auditor](.agents/skills/ui-ux-auditor/SKILL.md) or [ui-ux-reviewer](.agents/skills/ui-ux-reviewer/SKILL.md) |
| Stewarding a product journey or independently checking scope, continuity and outcomes | [product-auditor](.agents/skills/product-auditor/SKILL.md) or [product-reviewer](.agents/skills/product-reviewer/SKILL.md) |
| Collecting, refining, handing off or rechecking feedback | [continuous-improvement](.agents/skills/continuous-improvement/SKILL.md) |
| Visual direction, typography, and aesthetic craft for web UI | [.agents/skills/frontend-design/SKILL.md](.agents/skills/frontend-design/SKILL.md) |
| Writing, refactoring, reviewing, or scoring friendly user documentation, or pairing documentation and screenshot updates with visible UI or CLI changes | [.agents/skills/user-docs/SKILL.md](.agents/skills/user-docs/SKILL.md) and [docs/WRITING_FOR_THE_SITE.md](docs/WRITING_FOR_THE_SITE.md) |
| Planning a campaign of more than one change, selecting a delivery flow, or changing how the guidance, skills, agents and automation fit together | [SOFTWARE_FACTORY.md](SOFTWARE_FACTORY.md) |
| Working without a user, running a campaign, or reaching a delivery checkpoint: requirements written, review corrected, before a pull request, or before an unattended turn ends | [.agents/skills/delivery-manager/SKILL.md](.agents/skills/delivery-manager/SKILL.md) |
| Auditing GitHub Actions maintainability or measuring and fixing delivery pipeline health, including release MTTR, CI queue/runner starvation, recurring flake signatures (`mise run factory:metrics`), pipeline redundancy, and timing-gate hygiene | [.agents/skills/delivery-auditor/SKILL.md](.agents/skills/delivery-auditor/SKILL.md) |
| Adding, trialing, or promoting an executable factory check | [checks/README.md](checks/README.md) and the lifecycle in [SOFTWARE_FACTORY.md](SOFTWARE_FACTORY.md#factory-check-lifecycle) |
| Writing or changing a tutorial | [docs/WRITING_FOR_THE_SITE.md](docs/WRITING_FOR_THE_SITE.md#tutorials) |
| Repository layout and module overview | [README.md](README.md) |
| Module responsibilities, target rules, ports, and workspace boundaries | [docs/guides/product-layout.md](docs/guides/product-layout.md) |
| Releases, versioning, publish lists, and tools CLI releases | [docs/guides/release-process.md](docs/guides/release-process.md) |
| Server trial runs and web UI architecture | [docs/guides/web-ui.md](docs/guides/web-ui.md) |
| Extensions: declarations, the permit `extensions.project`, limits, the reasons of an unavailable extension, and the guest kits for TypeScript and Scala (`kits/`) | [docs/guides/extensions.md](docs/guides/extensions.md) |
| Workflow packs: the format, the layers and their permits, the section `workflow` of the configuration, and the packs of the delivery flows in `.mission-control/workflows/` | [docs/guides/workflow-packs.md](docs/guides/workflow-packs.md) |
| Intent synchronization: OpenSpec & Superpowers adapters, `mission-control intent` CLI commands, drift classification, and digest-bound reconcile | [docs/guides/intent-sync.md](docs/guides/intent-sync.md) |
| Project domain terms: `mission-control dictionary` CLI commands, JSONL schemas, and prose auditing | [docs/guides/domain-terms.md](docs/guides/domain-terms.md) |
| Desktop shell builds and trials | [apps/desktop-host/README.md](apps/desktop-host/README.md) |
| Tools CLI release and consumer migration | [apps/tools/README.md](apps/tools/README.md) |

## Product principle: the vocabulary is open

The RDF model, the data dictionary and the knowledge base are what make Mission Control different. Protect them in each change. The decision is in [kb/mission-control/decisions/0026](kb/mission-control/decisions/0026-the-vocabulary-is-open.md).

- Give a built-in concept strong types. Also let a team extend it in RDF, with no change to the code.
- A subclass must have the behavior of its built-in parent. A dictionary that only lists the subclass does not obey this rule.
- Before you add a concept, look for one that exists and name the relationship to it.

## Toolchain

- `mise` installs and pins every tool (`.config/mise/config.toml`). Run `mise trust` and then `mise install` once.
- The MoonBit version is pinned there. Change it in the version field and in each URL together.
- `moon.work` lists the workspace members. `moon build`, `moon test`, `moon check` and `moon fmt` at the root act on all of them.

## Coding standards and task scripts

All MoonBit architecture, domain modeling, error handling, testing, property-based law, and `.mbtx` script rules live in [CODING_STANDARDS.md](CODING_STANDARDS.md). Read it before designing or writing code.

- **Core principles (summary):** Functional core / imperative shell; Domain Modeling Made Functional (no primitive obsession; parse, do not validate; smart constructors; discriminated unions and typestate; keep serializable wire/persistence DTOs distinct from core business types; open-closed traits); MoonBit custom constructors (`fn Foo::Foo(...)`); immutable value graphs; property-based laws under `tests/<area>-laws/` and Gherkin acceptance tests under `tests/<area>-acceptance/`.
- **Task scripts:** Write task and automation scripts in MoonBit as standalone `.mbtx` files under `scripts/` (never bash or PowerShell), run via `moonx scripts/<name>.mbtx`, and declared in `.config/mise/config.toml`. Executable factory checks and their fixtures live under `checks/`, with `scripts/` keeping the mise entrypoints. Follow the `.mbtx` rules in [CODING_STANDARDS.md](CODING_STANDARDS.md#4-task-scripts).
- **Cross-platform rules:** The code runs on Linux, macOS and Windows, and most CI jobs run only on Linux. Follow the [cross-platform rules](CODING_STANDARDS.md#6-cross-platform-rules): a platform is a value, a path has a type, a generated file is the same on each system, a capability is verified, an external tool reads no settings of the machine, and `remove_tree` removes a folder tree that Git wrote.

## Pre-push checks

Follow [verification for the intended outcome](SOFTWARE_FACTORY.md#verification-for-the-intended-outcome). Review and test affected behavior, reuse proven passes and identify selected CI jobs for remaining coverage. Run `mise run check` for explicit full local verification or uncertain scope. Use the existing lint and validation hook once per push. Run `mise run verify:landing` immediately before pushing for merge and `mise run verify:ready -- <PR>` before marking a pushed draft ready.

For browser coverage, follow [Browser checks](SOFTWARE_FACTORY.md#browser-checks). Run `mise run verify:browser` on the combined change. Pass the scope, engines run and pending CI evidence to calling agents. On hosts missing WebKit libraries, prefer local Chromium and Firefox with `--defer-webkit` when `test-browser` will cover the candidate. Keep the full release gate.

`mise run lint` and `mise run validate` must pass before a push. `mise run test:browser` runs the OKF browser store checks, the checks of the web UI and the Rego policy modules in headless Chromium, WebKit and Firefox (`-- --install` installs the three browsers first). `mise run test:launch` runs the launch scenarios with the real `mission-control` command, native and wasm; `mise run test` does not run them. `mise run test:rego-wasm` runs Rego policy modules in the OPA SDKs for npm and Java and compares them with `opa build`; `mise run test` does not run it. `mise run test:extension-kits` tests the guest kits of the extension contract (`kits/typescript`, `kits/scala`), builds their example extension with the tools of each language and runs each module through the extension host; `mise run test` does not run it, and `mise run extension:kits` only builds the modules. `mise run test:tutorials` runs the tutorials of `docs/tutorials/` with the real `mission-control` command and the tools of the kit tutorials; `mise run test` does not run it. The git hooks are managed by [lefthook](https://lefthook.dev/) and defined in `lefthook.yml`. Install them once with `mise run hooks:install`. The pre-commit hook checks the staged contents of `.mbt`, `.mbtx` and `.mbt.md` files with `mise run format:staged`. Workspace formatting and type checks run in `mise run lint` before push and in CI. `mise run ci:local` runs the CI checks on the local machine at a level: `wave` (lint, validate and test), `check` and `full` (each check of the jobs of `ci-ok`); `--linux` also runs it in a Linux container. See "Local CI proxy" in [SOFTWARE_FACTORY.md](SOFTWARE_FACTORY.md#local-ci-proxy). The pre-push hook runs `mise run lint` and `mise run validate`. `mise run check` runs the `check` level: lint, validate, test, test:launch, test:rego-wasm, test:extension-kits, test:tutorials and build. It covers less than `ci-ok`.

For [local work with auto-mate](README.md#try-auto-mate-locally), use `auto-mate run verify` for local lint and validation together, `auto-mate run lint` for lint alone, or `auto-mate run web:bundle` for local bundle generation. Keep the push hook and CI commands unchanged.

`apps/web/assets/svg.generated.mbt` and `apps/web/theme/page_css.generated.mbt` embed the real `.svg` and `.css` source files (`apps/web/assets/svg/` and `apps/web/theme/styles/page.css`) via `moonbit-community/embed@0.1.7`. Run `mise run web:assets` after changing those source files (both bundle commands run it automatically, and `mise run validate` checks freshness via `mise run validate:web-assets`). Do not edit the `.generated.mbt` files by hand.

`pkgs/server/ui/bundle.mbt` is the minified script of `apps/web`. `mise run web:bundle` makes it. Run it after each change of `apps/web`, of a package that it uses, or of the MoonBit or Bun version, and commit the file with the change. `mise run validate` fails when the file is old. A comment can also change the script, because it has the line numbers of some calls. Do not edit the file, and do not merge it by hand: run the task again. The task also writes the page icon into `pkgs/server/ui/icon.mbt`, from `docs/assets/brand/icons/favicon-32.png`.

## CI checks

- Keep YAML for orchestration and direct commands. Put new or changed automation logic in [tested task scripts](CODING_STANDARDS.md#github-actions), including logic that would otherwise go in `actions/github-script`.
- `ci-ok` is the required merge gate for CI checks; it depends on every other job of `ci.yml` and requires `success` for every selected job. An independent browser skip leaves the rest of the Linux jobs selected and cannot earn a full Linux pass. Add each new job of `ci.yml` to `needs` of `ci-ok`. `scripts/ci-scope.mbtx` tests this list.
- `.github/workflows/ui-screenshots.yml` (`UI screenshots`) runs a read-only check on `pull_request` (including description edits and label changes) and `merge_group` using the shared Moonbase rule. PRs touching `apps/web/`, `apps/desktop-host/`, `apps/site/`, or `site/` (excluding tests, Markdown, `*/moon.mod`, `apps/desktop-host/proton.project.json`, and documentation-only `site/assets/screenshots/*`) or labeled `ui-change` must embed at least one HTTPS screenshot with descriptive alt text under `## Screenshots` (or `## Screens`) in the PR description. See `.agents/factory/local.md` for author and reviewer guidance.
- Default pull requests (without `ci:*` labels), pushes to `main`, and merge groups run **Linux-only** (`0` macOS, `0` Windows, no `binaries` / `cross-build`). Use additive pull request labels to opt into non-Linux slices: `ci:windows` (`smoke-tests-windows`), `ci:macos` (`smoke-tests-macos`), `ci:binaries` (`binaries` + `cross-build`), or `ci:full` (all three). To apply a label change without pushing a new commit, toggle the `ci:*` label and click **Re-run all jobs** (`scripts/ci-scope.mbtx` fetches live PR labels via the GitHub API and reuses cached slice passes).
- A run of `ci.yml` for a push to `main` looks for a [pull request pass](SOFTWARE_FACTORY.md#pull-request-pass-on-main) on the same files. The mode `report` of `scripts/ci-scope.mbtx` only reports it. The owner decides when the mode becomes `reuse`. A nightly `schedule` run of `ci.yml` tests the Linux jobs on the head of `main`.
- The Linux jobs that build the release command reuse the results of the C compiler from the [compiler store](SOFTWARE_FACTORY.md#compiler-store). Do not use the store in a workflow that builds or verifies release files.
- `.github/workflows/smoke-tests.yml` runs all platform checks (desktop syntax/types, extension guest kits, docs tutorials, launch scenarios, and platform tests) sequentially in **one job per OS** via `.github/actions/smoke-tests`, invoked on PR opt-in (`ci:macos`/`ci:windows`) and on a daily schedule via `.github/workflows/nightly-smoke.yml`. The Release workflow (`release.yml`) has no `pull_request` trigger; use `workflow_dispatch` with `dry_run: true` for branch dry runs. Wave 2 of `release.yml` (`verify-macos`, `smoke-darwin-x64`, `verify-windows`, `smoke-windows-arm64`) runs fast clean-runner built-artifact verification (~90s/OS, no source checkout/rebuild) through `release-ok`, and `validate` skips redundant serial `mise run check` when `ci-ok` already passed for the exact candidate tree. On `workflow_dispatch`, an administrator can supply granular skips (`skip_macos_smoke`, `skip_windows_smoke`, and pre-1.0 `skip_linux_smoke`/`skip_validate`/`skip_browser`) with a mandatory single-line `attestation_reason` (audited against `GITHUB_TRIGGERING_ACTOR`), or supply `reuse_run_id` to reuse verified `dist` and `site-asset` artifacts from an earlier `release.yml` run on the same commit.
- Eligible edits to independent guide prose, regular static image assets under `site/assets/screenshots/` or `site/assets/front-page/`, or exact application release preparation keep site and affected version checks. They cannot earn a full Linux pass. A requirements-only run runs lint and validate (`openspec/changes/`, `openspec/specs/`, `openspec/ears.yaml`). For same-repo pull requests with code, `.github/actions/scope` checks per-slice cache records (`ci-linux`, `ci-windows`, `ci-macos`, `ci-binaries`) saved by `ci-ok`, so toggling a `ci:*` label and clicking **Re-run all jobs** (or pushing a task tick) skips slices that already passed for that code. A pull request from a fork with code always runs its selected slices in full.
- Run `mise run validate:kb` for Markdown changes under `kb/`. On a verified same-repository PR or push to `main`, regular `100644` knowledge documents alone or alongside OpenSpec requirements need lint, validation, and any requested platforms. Changes under `kb/generated/` and mixed code changes keep ordinary coverage. A document-only pass cannot count as a full Linux pass.
- `checks/baseline/ci-runner-budget/` runs in `mise run validate` (`validate:factory`) and blocks release `pull_request` triggers, ungated scarce-runner jobs in `ci.yml`, multi-job `smoke-tests.yml`, and concurrent `macos-latest` jobs in any workflow DAG.
- After a revert on `main`, update each open branch that has the reverted commits before you merge it. Its old result can be from a light run.
- Push a tick in `tasks.md` after the checks of the code passed, not before. A new push cancels the older run, and code without a result runs again.
- A test that reads the real `openspec/` folder must be in `mise run validate:openspec`, because no other test runs for a change of only requirements.
- An administrator can merge a pull request without `ci-ok`, for example when GitHub has no Windows machine. Only the owner of the repository decides this. An agent must not do it without a request.

## Working rules

- Commits use Conventional Commits, in plain English, with no AI attribution and no `Co-Authored-By` lines.
- Run `mise run format` before you commit MoonBit code.
- Production modules go under `pkgs/` for libraries or `apps/` for executables. Acceptance and law suites go under `tests/`. Add every module to `moon.work` (see [docs/guides/product-layout.md](docs/guides/product-layout.md) for module rules and the `apps/desktop-host` exception).

## Software factory

The software factory is the guidance, the skills, the agents and the automation of this repository. [SOFTWARE_FACTORY.md](SOFTWARE_FACTORY.md) is its map, and it is the single source of truth for the delivery flows. Change the rules of a flow in that file. When a requirement or a scenario of `tooling/software-factory` in `openspec/specs/` also states the rule, change it in the same pull request.

- The standard flow is the default: one change, one branch, one pull request.
- A campaign is a group of related changes that you deliver together. At the start of a campaign, ask the user if it uses a campaign flow, and which one. The CI-optimized campaign flow is the default: squash waves on one integration branch without pull requests, and one final pull request. The campaign flow with landing waves has one integration pull request for each landing wave; for it, propose the wave plan for the owner to approve. Do not select a campaign flow without an answer.
- A spike is a time-limited investigation on a `spike/<name>` branch that is never merged and produces a written finding. Get the owner's approval for the questions, plan and time limit before starting. See [Spike flow](SOFTWARE_FACTORY.md#spike-flow).
- When no user is available, decide with the metrics rule in that file.

## Domain language

The project data dictionary is the RDF files under `.mission-control/dictionary/`. It is the single source of the domain terms: the delivery model, the artifact kinds, the terms of the software factory and the terms of the frameworks that Mission Control maps.

- This repository has no `CONTEXT.md`. Do not make one. A domain term goes to the project data dictionary.
- `moon run -q apps/cli -- dictionary show` lists the terms, and `moon run -q apps/cli -- dictionary show <term>` shows one term with its definition.
- Change the dictionary with `dictionary add`, `dictionary alias` and `dictionary deprecate`. After an edit by hand, run `dictionary format`, because a test compares each file with the canonical form.
- Record a decision about a term in the `design.md` of the OpenSpec change that does the work. Do not make an ADR file.

[.agents/skills/domain-language/SKILL.md](.agents/skills/domain-language/SKILL.md) is the single source of truth for the method: compare each domain term with the dictionary, name each conflict, make a vague word precise, and record a settled term at once. Every per-tool skill only points to it; change rules only in that file. The skill has no agent, because an agent uses it inside a conversation.

| Agent | Domain language | Domain language skill |
| --- | --- | --- |
| Claude Code | `domain-language` skill | `.claude/skills/domain-language/SKILL.md` |
| Codex | `domain-language` skill | `.agents/skills/domain-language/SKILL.md` |
| Cursor | `domain-language` skill | `.cursor/skills/domain-language/SKILL.md` |
| GitHub Copilot | `domain-language` skill | `.github/skills/domain-language/SKILL.md` |
| Antigravity | `domain-language` skill | `.agents/skills/domain-language/SKILL.md` |
| Gemini CLI | `domain-language` skill | `.gemini/skills/domain-language/SKILL.md` |
| Grok Build | `domain-language` skill | `.grok/skills/domain-language/SKILL.md` |
| OpenCode | `domain-language` skill | `.opencode/skills/domain-language/SKILL.md` |
| Muse | `domain-language` skill | `.agents/skills/domain-language/SKILL.md` |

## Design conversations

In an exploration, a proposal or a design conversation, work as an equal peer of the user. Do not only agree.

- Check a claim against the code or the tool before you build on it. This applies to the user's claims and to your own. Run the tool when you can; do not reason about what it probably does.
- Say when you disagree, and give the reason and the evidence. When new facts weaken your own earlier recommendation, change it and say that you changed it.
- Recommend one option and state its cost. Do not list options without a choice.
- Settle one decision at a time, in the order in which the decisions depend on each other. Keep a record of what is decided and what is open.
- Mark a guess as a guess.
- An existing pattern in the code shows what the code does. It is not a rule. When it conflicts with a preference that the user states, follow the preference and correct the guidance.

## Standards enforcement and code review

Review each change against [CODING_STANDARDS.md](CODING_STANDARDS.md), this file, [.agents/factory/profile.md](.agents/factory/profile.md), and [.agents/factory/local.md](.agents/factory/local.md) before opening a pull request. The single source of truth for the language-neutral review checklist is [.agents/skills/code-review/SKILL.md](.agents/skills/code-review/SKILL.md); MoonBit-specific review items live in [.agents/factory/profile.md](.agents/factory/profile.md) and Mission Control-specific items live in [.agents/factory/local.md](.agents/factory/local.md). Every agent wrapper and per-tool skill only points to it; change rules only in `CODING_STANDARDS.md`, `.agents/skills/code-review/SKILL.md`, `.agents/factory/profile.md`, and `.agents/factory/local.md`.

| Agent | Reviewer agent | Review skill |
| --- | --- | --- |
| Claude Code | `.claude/agents/code-reviewer.md` | `.claude/skills/code-review/SKILL.md` |
| Codex | `.codex/agents/code-reviewer.toml` | `.agents/skills/code-review/SKILL.md` |
| Cursor | `.cursor/agents/code-reviewer.md` | `.cursor/skills/code-review/SKILL.md` |
| GitHub Copilot | `.github/agents/code-reviewer.agent.md` | `.github/skills/code-review/SKILL.md` |
| Antigravity | `code-review` skill (read-only subagent) | `.agents/skills/code-review/SKILL.md` |
| Gemini CLI | `code-review` skill | `.gemini/skills/code-review/SKILL.md` |
| Grok Build | `code-review` skill | `.grok/skills/code-review/SKILL.md` |
| OpenCode | `.opencode/agents/code-reviewer.md` | `.opencode/skills/code-review/SKILL.md` |
| Muse | `code-review` skill | `.agents/skills/code-review/SKILL.md` |

## Adversarial review agent

An adversarial review tries to prove a piece of work wrong, with evidence. It is not the code review: the code review compares a diff with the standards. [.agents/skills/adversarial-review/SKILL.md](.agents/skills/adversarial-review/SKILL.md) is the single source of truth for the method, the report and the kinds of work that need it. Every agent wrapper and per-tool skill only points to it; change rules only in that file.

- An adversarial review is necessary before the first task of a proposal, design or plan starts (an OpenSpec change, a superpowers spec or plan, or a document of a different spec-driven method), and for a change to a format on disk or on the wire, a security boundary, a claim about an outside tool or format, or platform behavior that CI does not run. For other work it is optional.
- The reviewer is an agent with a new context that did not write the work. Give it the work, not the argument for the work. Use a different model from the model that wrote the work when one is available.
- A finding needs evidence: a command and its output, or `path:line`. "No findings" is a correct result.

| Agent | Adversarial reviewer agent | Adversarial review skill |
| --- | --- | --- |
| Claude Code | `.claude/agents/adversarial-reviewer.md` | `.claude/skills/adversarial-review/SKILL.md` |
| Codex | `.codex/agents/adversarial-reviewer.toml` | `.agents/skills/adversarial-review/SKILL.md` |
| Cursor | `.cursor/agents/adversarial-reviewer.md` | `.cursor/skills/adversarial-review/SKILL.md` |
| GitHub Copilot | `.github/agents/adversarial-reviewer.agent.md` | `.github/skills/adversarial-review/SKILL.md` |
| Antigravity | `adversarial-review` skill (separate subagent) | `.agents/skills/adversarial-review/SKILL.md` |
| Gemini CLI | `adversarial-review` skill | `.gemini/skills/adversarial-review/SKILL.md` |
| Grok Build | `adversarial-review` skill | `.grok/skills/adversarial-review/SKILL.md` |
| OpenCode | `.opencode/agents/adversarial-reviewer.md` | `.opencode/skills/adversarial-review/SKILL.md` |
| Muse | `adversarial-review` skill | `.agents/skills/adversarial-review/SKILL.md` |

## Delivery manager agent

The delivery manager keeps a change or a campaign converging on delivered files. At each delivery checkpoint, the agent that does the work runs it with a new context. It runs `mission-control-tools factory converge` (`mise run factory -- converge` in this repository; the draft check `checks/drafts/delivery-convergence/` is its trial), compares the facts with the approved plan, and gives one verdict: continue, cut the scope, or ask the owner one question. It changes no file. [.agents/skills/delivery-manager/SKILL.md](.agents/skills/delivery-manager/SKILL.md) is the single source of truth for the method. The checkpoints and the [wait rule](SOFTWARE_FACTORY.md#work-during-a-wait) are in `SOFTWARE_FACTORY.md`. Every agent wrapper and per-tool skill only points to the skill; change rules only in those files.

| Agent | Delivery manager agent | Delivery manager skill |
| --- | --- | --- |
| Claude Code | `.claude/agents/delivery-manager.md` | `.claude/skills/delivery-manager/SKILL.md` |
| Codex | `.codex/agents/delivery-manager.toml` | `.agents/skills/delivery-manager/SKILL.md` |
| Cursor | `.cursor/agents/delivery-manager.md` | `.cursor/skills/delivery-manager/SKILL.md` |
| GitHub Copilot | `.github/agents/delivery-manager.agent.md` | `.github/skills/delivery-manager/SKILL.md` |
| Antigravity | `delivery-manager` skill (separate subagent) | `.agents/skills/delivery-manager/SKILL.md` |
| Gemini CLI | `delivery-manager` skill | `.gemini/skills/delivery-manager/SKILL.md` |
| Grok Build | `delivery-manager` skill | `.grok/skills/delivery-manager/SKILL.md` |
| OpenCode | `.opencode/agents/delivery-manager.md` | `.opencode/skills/delivery-manager/SKILL.md` |
| Muse | `delivery-manager` skill | `.agents/skills/delivery-manager/SKILL.md` |

## Delivery auditor agent

For auditing, measuring, grading (`0–100`, `A–F`), and remediating delivery pipeline health—release MTTR, CI queue and scarce-runner starvation, recurring flake signatures via `mise run factory:metrics`, pipeline redundancy, and wall-clock timing-gate hygiene in tests—read [.agents/skills/delivery-auditor/SKILL.md](.agents/skills/delivery-auditor/SKILL.md). `.agents/skills/delivery-auditor/SKILL.md` is the single source of truth for both audit-only and audit-and-fix modes. Every agent wrapper and per-tool skill only points to it; change rules only under `.agents/skills/delivery-auditor/`.

| Agent | Delivery auditor agent | Delivery auditor skill |
| --- | --- | --- |
| Claude Code | `.claude/agents/delivery-auditor.md` | `.claude/skills/delivery-auditor/SKILL.md` |
| Codex | `.codex/agents/delivery-auditor.toml` | `.agents/skills/delivery-auditor/SKILL.md` |
| Cursor | `.cursor/agents/delivery-auditor.md` | `.cursor/skills/delivery-auditor/SKILL.md` |
| GitHub Copilot | `.github/agents/delivery-auditor.agent.md` | `.github/skills/delivery-auditor/SKILL.md` |
| Antigravity | `delivery-auditor` skill | `.agents/skills/delivery-auditor/SKILL.md` |
| Gemini CLI | `delivery-auditor` skill | `.gemini/skills/delivery-auditor/SKILL.md` |
| Grok Build | `delivery-auditor` skill | `.grok/skills/delivery-auditor/SKILL.md` |
| OpenCode | `.opencode/agents/delivery-auditor.md` | `.opencode/skills/delivery-auditor/SKILL.md` |
| Muse | `delivery-auditor` skill | `.agents/skills/delivery-auditor/SKILL.md` |

## UI design agent

For web UI work in `apps/web/`, read [apps/web/AGENTS.md](apps/web/AGENTS.md) and [.agents/skills/ui-design/SKILL.md](.agents/skills/ui-design/SKILL.md). `.agents/skills/ui-design/SKILL.md` is the single source of truth for Mission Control UI engineering (routing visual craft to `.agents/skills/frontend-design/SKILL.md` and deep Rabbita/`@rui`, accessibility, and SVG/styling guidance to `.agents/skills/ui-design/references/*`). Every agent wrapper and per-tool skill only points to those files; change rules only in `apps/web/AGENTS.md` and `.agents/skills/ui-design/`.

| Agent | UI designer agent | UI design skill |
| --- | --- | --- |
| Claude Code | `.claude/agents/ui-designer.md` | `.claude/skills/ui-design/SKILL.md` |
| Codex | `.codex/agents/ui-designer.toml` | `.agents/skills/ui-design/SKILL.md` |
| Cursor | `.cursor/agents/ui-designer.md` | `.cursor/skills/ui-design/SKILL.md` |
| GitHub Copilot | `.github/agents/ui-designer.agent.md` | `.github/skills/ui-design/SKILL.md` |
| Antigravity | `ui-design` skill | `.agents/skills/ui-design/SKILL.md` |
| Gemini CLI | `ui-design` skill | `.gemini/skills/ui-design/SKILL.md` |
| Grok Build | `ui-design` skill | `.grok/skills/ui-design/SKILL.md` |
| OpenCode | `.opencode/agents/ui-designer.md` | `.opencode/skills/ui-design/SKILL.md` |
| Muse | `ui-design` skill | `.agents/skills/ui-design/SKILL.md` |

## Test director agent

For testing strategy, mode selection, and verification commands, read [.agents/skills/test-director/SKILL.md](.agents/skills/test-director/SKILL.md), [.agents/factory/profile.md](.agents/factory/profile.md), and [.agents/factory/local.md](.agents/factory/local.md). `Strict` mode is always the default; opt-in `Focused` mode (selected capability set without full integration/E2E) and `Rapid Prototyping` mode (fast inner loop) require an explicit user signal and must graduate back to `Strict` mode before a pull request, merge, or ticked OpenSpec task. Each campaign flow has one exception (section 6 of `.agents/skills/test-director/references/non-negotiables.md`): in the campaign flow with landing waves, for a merge of a working branch into the integration branch of its landing wave; in the CI-optimized campaign flow, for a squash wave, because the integration branch passes `Strict` before the final pull request. The spike flow also has an exception in section 6 for an approved `spike/<name>` branch that is never merged, which skips tests and `Strict` while keeping formatting, clean compilation and secret-handling invariants. `.agents/skills/test-director/` is the single source of truth for language-neutral testing discipline (routing non-negotiable invariants, Strict mode gates, Focused capability rules, Rapid Prototyping inner-loop rules, and contract/proof discipline to `.agents/skills/test-director/references/*`), while `.agents/factory/profile.md` maps MoonBit command roles and `.agents/factory/local.md` holds Mission Control's workspace test catalog and multi-suite gates. Every agent wrapper and per-tool skill only points to those files; change rules only under `.agents/skills/test-director/`, `.agents/factory/profile.md`, and `.agents/factory/local.md`.

| Agent | Test director agent | Test director skill |
| --- | --- | --- |
| Claude Code | `.claude/agents/test-director.md` | `.claude/skills/test-director/SKILL.md` |
| Codex | `.codex/agents/test-director.toml` | `.agents/skills/test-director/SKILL.md` |
| Cursor | `.cursor/agents/test-director.md` | `.cursor/skills/test-director/SKILL.md` |
| GitHub Copilot | `.github/agents/test-director.agent.md` | `.github/skills/test-director/SKILL.md` |
| Antigravity | `test-director` skill | `.agents/skills/test-director/SKILL.md` |
| Gemini CLI | `test-director` skill | `.gemini/skills/test-director/SKILL.md` |
| Grok Build | `test-director` skill | `.grok/skills/test-director/SKILL.md` |
| OpenCode | `.opencode/agents/test-director.md` | `.opencode/skills/test-director/SKILL.md` |
| Muse | `test-director` skill | `.agents/skills/test-director/SKILL.md` |

## User documentation agent

For writing, refactoring, reviewing, or scoring approachable user documentation for a project, product, or suite of products — and for pairing documentation and screenshot upgrades with visible UI (`apps/web/`, `apps/desktop*`) or CLI (`apps/cli/`) changes — read [.agents/skills/user-docs/SKILL.md](.agents/skills/user-docs/SKILL.md) (and [docs/WRITING_FOR_THE_SITE.md](docs/WRITING_FOR_THE_SITE.md) when publishing to Mission Control's Telescope docs site). Use the same skill in read-only **doc review mode** to audit user docs and check UI-to-docs and screenshot parity before opening a pull request. `.agents/skills/user-docs/` is the single source of truth for user documentation blueprints, anti-wall-of-text readability rules, UI-change triggers, doc review reporting, the 100-point rubric, and Mission Control scoring integration (`rules/user-docs.yaml` and `checks/drafts/user-docs-quality/`). Every agent wrapper and per-tool skill only points to it; change rules only under `.agents/skills/user-docs/`.

| Agent | Docs writer agent | User docs skill |
| --- | --- | --- |
| Claude Code | `.claude/agents/docs-writer.md` | `.claude/skills/user-docs/SKILL.md` |
| Codex | `.codex/agents/docs-writer.toml` | `.agents/skills/user-docs/SKILL.md` |
| Cursor | `.cursor/agents/docs-writer.md` | `.cursor/skills/user-docs/SKILL.md` |
| GitHub Copilot | `.github/agents/docs-writer.agent.md` | `.github/skills/user-docs/SKILL.md` |
| Antigravity | `user-docs` skill | `.agents/skills/user-docs/SKILL.md` |
| Gemini CLI | `user-docs` skill | `.gemini/skills/user-docs/SKILL.md` |
| Grok Build | `user-docs` skill | `.grok/skills/user-docs/SKILL.md` |
| OpenCode | `.opencode/agents/docs-writer.md` | `.opencode/skills/user-docs/SKILL.md` |
| Muse | `user-docs` skill | `.agents/skills/user-docs/SKILL.md` |

## Performance auditor agent

For finding, measuring, grading (`0–100`, `A–F`), and eliminating performance bottlenecks, scaling traps, allocation churn, I/O amplification, UI/bundle bloat, and concurrency hot spots across products, services, components, libraries, and code, read [.agents/skills/performance-auditor/SKILL.md](.agents/skills/performance-auditor/SKILL.md), [.agents/factory/profile.md](.agents/factory/profile.md), and [.agents/factory/local.md](.agents/factory/local.md). `.agents/skills/performance-auditor/` is the single source of truth for language-neutral performance auditing, bottleneck taxonomy, measurement-first tuning, and the shared five-dimension `0–100` (`A`–`F`) rubric (`.agents/skills/performance-auditor/references/*`), while `.agents/factory/local.md` holds Mission Control's local benchmark harness (`mise run bench:server`) and hot paths. Every agent wrapper and per-tool skill only points to it; change rules only under `.agents/skills/performance-auditor/`, `.agents/factory/profile.md`, and `.agents/factory/local.md`.

| Agent | Performance auditor agent | Performance auditor skill |
| --- | --- | --- |
| Claude Code | `.claude/agents/performance-auditor.md` | `.claude/skills/performance-auditor/SKILL.md` |
| Codex | `.codex/agents/performance-auditor.toml` | `.agents/skills/performance-auditor/SKILL.md` |
| Cursor | `.cursor/agents/performance-auditor.md` | `.cursor/skills/performance-auditor/SKILL.md` |
| GitHub Copilot | `.github/agents/performance-auditor.agent.md` | `.github/skills/performance-auditor/SKILL.md` |
| Antigravity | `performance-auditor` skill | `.agents/skills/performance-auditor/SKILL.md` |
| Gemini CLI | `performance-auditor` skill | `.gemini/skills/performance-auditor/SKILL.md` |
| Grok Build | `performance-auditor` skill | `.grok/skills/performance-auditor/SKILL.md` |
| OpenCode | `.opencode/agents/performance-auditor.md` | `.opencode/skills/performance-auditor/SKILL.md` |
| Muse | `performance-auditor` skill | `.agents/skills/performance-auditor/SKILL.md` |

## Performance reviewer agent

For independent, read-only performance reviews of diffs, branches, pull requests, and optimization proposals—weighing real performance needs and measured evidence against module, component, and project design principles by degrees (`0–100`, `A–F`) rather than binary pass/fail verdicts—read [.agents/skills/performance-reviewer/SKILL.md](.agents/skills/performance-reviewer/SKILL.md), [.agents/factory/profile.md](.agents/factory/profile.md), and [.agents/factory/local.md](.agents/factory/local.md). `.agents/skills/performance-reviewer/` is the single source of truth for performance-vs-design tradeoff evaluation (`.agents/skills/performance-reviewer/references/tradeoff-evaluation.md`) and shares the `0–100` rubric and bottleneck taxonomy with `.agents/skills/performance-auditor/`. Every agent wrapper and per-tool skill only points to it; change rules only under `.agents/skills/performance-reviewer/` and `.agents/skills/performance-auditor/references/`.

| Agent | Performance reviewer agent | Performance reviewer skill |
| --- | --- | --- |
| Claude Code | `.claude/agents/performance-reviewer.md` | `.claude/skills/performance-reviewer/SKILL.md` |
| Codex | `.codex/agents/performance-reviewer.toml` | `.agents/skills/performance-reviewer/SKILL.md` |
| Cursor | `.cursor/agents/performance-reviewer.md` | `.cursor/skills/performance-reviewer/SKILL.md` |
| GitHub Copilot | `.github/agents/performance-reviewer.agent.md` | `.github/skills/performance-reviewer/SKILL.md` |
| Antigravity | `performance-reviewer` skill (read-only subagent) | `.agents/skills/performance-reviewer/SKILL.md` |
| Gemini CLI | `performance-reviewer` skill | `.gemini/skills/performance-reviewer/SKILL.md` |
| Grok Build | `performance-reviewer` skill | `.grok/skills/performance-reviewer/SKILL.md` |
| OpenCode | `.opencode/agents/performance-reviewer.md` | `.opencode/skills/performance-reviewer/SKILL.md` |
| Muse | `performance-reviewer` skill | `.agents/skills/performance-reviewer/SKILL.md` |

## Experience and product stewardship

Select by risk. Use the UI and UX pair for interaction changes and the product pair for changes to discovery, ownership or the return journey. Auditors start read-only and may improve within explicit scope. Reviewers use a fresh, independent, read-only context. The owner decides priorities. Use continuous improvement to connect findings to delivered checks.

The table uses each skill name in place of `<role>`. The four agent roles are `ui-ux-auditor`, `ui-ux-reviewer`, `product-auditor`, `product-reviewer`. Use `continuous-improvement` as a skill only.

| Agent | Auditor and reviewer | Skill path |
| --- | --- | --- |
| Claude Code | `.claude/agents/<role>.md` | `.claude/skills/<role>/SKILL.md` |
| Codex | `.codex/agents/<role>.toml` | `.agents/skills/<role>/SKILL.md` |
| Cursor | `.cursor/agents/<role>.md` | `.cursor/skills/<role>/SKILL.md` |
| GitHub Copilot | `.github/agents/<role>.agent.md` | `.github/skills/<role>/SKILL.md` |
| Gemini CLI | Fresh subagent with skill | `.gemini/skills/<role>/SKILL.md` |
| Grok Build | Fresh subagent with skill | `.grok/skills/<role>/SKILL.md` |
| OpenCode | `.opencode/agents/<role>.md` | `.opencode/skills/<role>/SKILL.md` |
| Antigravity | Fresh subagent with skill | `.agents/skills/<role>/SKILL.md` |
| Muse | Fresh subagent with skill | `.agents/skills/<role>/SKILL.md` |

## Working documents

`.dev/` is a gitignored area for AI-assisted work: specs, plans, brainstorming notes, scratch scripts and their output. Nothing in it is committed.

- Specs: `.dev/docs/superpowers/specs/YYYY-MM-DD-<topic>-design.md`.
- Plans: `.dev/docs/superpowers/plans/YYYY-MM-DD-<topic>-plan.md`.
- Scratch scripts and output: `.dev/scripts/`, `.dev/out/`.
- Write these documents in Markdown, not HTML. Use Mermaid or text diagrams.
- A plan for an OpenSpec change is scratch work that argues from that change. The requirements and `tasks.md` of the change win when they and the plan disagree, and `tasks.md` is the record of progress. Name the OpenSpec task in each task of the plan, and tick it in `tasks.md` when its work is complete and reviewed.
- Never put a spec or plan under `docs/`, and never `git add` anything under `.dev/`.

## Requirements and design (OpenSpec)

`openspec/` holds the committed requirements (`openspec/specs/`) and change proposals (`openspec/changes/`). mise pins the OpenSpec CLI. `openspec/config.yaml` gives the project context and the rules for each artifact. Use OpenSpec for requirements and design that the team keeps. Use `.dev/` only for scratch work.

- Start a change with the `openspec-propose` skill, then use `openspec-apply-change` and `openspec-archive-change`. The other skills are `openspec-explore`, `openspec-update-change` and `openspec-sync-specs`.
- Each agent reads skills from its own folder:

  | Agent | Skills | Start a change |
  | --- | --- | --- |
  | Antigravity | `.agents/skills/` | the `openspec-propose` skill |
  | Claude Code | `.claude/skills/` | `/openspec-propose` |
  | Codex | `.agents/skills/` | `$openspec-propose` |
  | Cursor | `.agents/skills/` | `/openspec-propose` |
  | Gemini CLI | `.agents/skills/` | the `openspec-propose` skill |
  | GitHub Copilot | `.agents/skills/`, `.github/agents/openspec.agent.md` | `/openspec-propose` |
  | Grok Build | `.grok/skills/` | `/openspec-propose` |
  | Muse | `.agents/skills/` | the `openspec-propose` skill |
  | OpenCode | `.opencode/skills/` | the `openspec-propose` skill |

- The Copilot coding agent runs `.github/workflows/copilot-setup-steps.yml`, which installs the pinned toolchain with the shared setup action.
- `mise run openspec:setup` checks the schema and regenerates the core agent skills with isolated global preferences.
- Do not edit the generated skill files. To upgrade OpenSpec, change its version in `.config/mise/config.toml` and run `mise install`. Then run `openspec update`, which regenerates the files for every agent.
- Run `mise run validate:openspec` before you push a change to `openspec/`. `mise run validate` includes it.
- Write each requirement sentence in EARS form, such as `WHEN <trigger>, the <system> SHALL <response>`. The OKF OpenSpec profile checks this (`openspec-requirement-not-ears`) in `tests/okf-openspec-acceptance`. When a requirement names its subject without a determiner, such as `Text comparison SHALL ...`, add the system noun to `openspec/ears.yaml`.
- Write designs in Markdown, as `design.md`. The schema is `moonrockz-design`, in `openspec/schemas/moonrockz-design/`. The tools release packages this directory for other projects. When you change guidance that fits both this schema and `html-design`, change both. Some archived changes have a `design.html` from the earlier `html-design` schema. Keep those files as they are.

## Shared OpenSpec extension

Other repositories use this extension. Mission Control does not use it for its own changes.

- `apps/openspec-ext` owns the portable html-design schema and templates. Edit `bundle.mbt`, then run `mise run openspec:install`, which updates the installed copy in `tests/openspec-ext-fixtures/`. Do not edit the managed files there.
- `mise run openspec:check` verifies the lock and the files of that copy. Both tasks run `apps/tools` from source. See `apps/openspec-ext/README.md`.
- `apps/tools` (`moonrockz/mission-control-tools`) is the `mission-control-tools` command that consumers pin with mise. Its migration guide for consumers is `apps/tools/README.md`.
- Repository tracking policy belongs in this file and project config, not the shared bundle.
