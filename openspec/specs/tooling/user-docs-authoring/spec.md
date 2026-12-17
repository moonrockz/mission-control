# tooling/user-docs-authoring Specification

## Purpose

Help authors write, check and maintain user documentation across the supported tools and keep examples and screenshots current.

## Requirements

### Requirement: Canonical progressive-disclosure user documentation skill
The repository SHALL provide one canonical user documentation skill at `.agents/skills/user-docs/SKILL.md` that serves projects, products, and product suites, and routes agents on demand to focused reference files for document types, readability and anti-wall-of-text structure, the scoring rubric and benchmarks, and Mission Control integration.

#### Scenario: Agent loads focused guidance on demand
- **WHEN** an agent opens `.agents/skills/user-docs/SKILL.md` before writing or reviewing user documentation
- **THEN** the skill provides a progressive-disclosure routing map pointing to `references/document-types.md`, `references/readability-and-structure.md`, `references/rubric-and-benchmarks.md`, and `references/mission-control-integration.md`

#### Scenario: Coverage of user documentation genres
- **WHEN** an agent opens `references/document-types.md`
- **THEN** the reference gives page blueprints for tutorials, walkthroughs, how-to guides, recipes, hints, troubleshooting guides, reference manuals, FAQs, conceptual explanations, and multi-product suite indexes

#### Scenario: Anti-wall-of-text structure guidance
- **WHEN** an agent opens `references/readability-and-structure.md`
- **THEN** the reference defines paragraph, prose-run, section, and page budgets, lists visual breakers (images, diagrams, tables, callouts, quotes, lists, and labeled code examples), and states that ASD-STE100 acts as an anti-slop guardrail that writers relax whenever strict STE would sound robotic or restrict great user documentation

### Requirement: Cross-tool docs-writer agent registration
The repository SHALL register the `docs-writer` agent and `user-docs` skill wrappers for every supported agent tool as thin pointers to `.agents/skills/user-docs/SKILL.md`, with a three-column routing table in `AGENTS.md` and entries in `SOFTWARE_FACTORY.md` and `docs/WRITING_FOR_THE_SITE.md`.

#### Scenario: Every supported agent tool routes to the canonical skill
- **WHEN** `mise run checks` runs the baseline `agent-routing` check
- **THEN** Claude Code, Codex, Cursor, GitHub Copilot, Antigravity, Gemini CLI, Grok Build, OpenCode, and Muse all resolve to `.agents/skills/user-docs/SKILL.md` with zero routing failures

#### Scenario: Entry guidance and factory map point to the skill
- **WHEN** an agent reads `AGENTS.md` (`Read on demand`), `SOFTWARE_FACTORY.md` (`Parts` and `Stages of a change`), or `docs/WRITING_FOR_THE_SITE.md`
- **THEN** each document points to `.agents/skills/user-docs/SKILL.md` without duplicating rubric rules

### Requirement: User documentation quality rubric and benchmarks
The skill reference `references/rubric-and-benchmarks.md` SHALL define a 100-point user documentation quality rubric anchored in documented practices of well-received documentation projects, using Mission Control's exact grade bands (`A` from 90, `B` from 80, `C` from 70, `D` from 60, `F` below 60) and naming each automated rule and its default weight.

#### Scenario: Rubric matches automated rule names and weights
- **WHEN** a contributor compares the rule table in `references/rubric-and-benchmarks.md` against `rules/user-docs.yaml` and `checks/drafts/user-docs-quality/check.mbtx`
- **THEN** every core automated rule has the same kebab-case rule name, severity, threshold, and default weight in all three places

### Requirement: Reusable OKF user documentation rule pack
The repository SHALL provide a reusable OKF YAML rule pack at `rules/user-docs.yaml` with self-test fixtures under `rules/fixtures/user-docs/` that defines weighted scoring rules for orientation (`title` plus `summary` or `description`), heading hierarchy, sectioning, paragraph length, unbroken prose runs, visual variety, labeled code fences, image alt text, section length, page length, UI orientation screenshots, and optional `doc_type` checks.

#### Scenario: Rule pack parses and passes its self-tests
- **WHEN** a contributor runs `mission-control kb rules check rules/user-docs.yaml` and `mission-control kb rules test rules/user-docs.yaml`
- **THEN** both commands exit with status 0 and every fixture expectation matches

#### Scenario: Rule pack scores documents with Mission Control's rubric engine
- **WHEN** a policy root loads `rules/user-docs.yaml` and validates an OKF bundle with a clean user guide (`title` plus `description` or `summary`), a wall-of-text draft, and a 500+ line user guide
- **THEN** the clean guide scores 90 or higher (grade `A`) with zero `frontmatter-unknown-key` findings, the wall-of-text draft reports findings for `user-docs-long-paragraph`, `user-docs-unbroken-prose-run`, `user-docs-missing-sections`, and `user-docs-low-visual-variety`, and the 500+ line guide completes with zero Rego evaluation or step-budget errors

#### Scenario: Optional doc_type vocabulary checks
- **WHEN** a document in an OKF bundle sets `doc_type: tutorial` without numbered steps or sets an unknown `doc_type` value
- **THEN** the rule pack reports the matching `doc_type` finding while documents without `doc_type` receive no `doc_type` finding

### Requirement: Draft executable factory check for non-OKF documentation directories
The repository SHALL provide a draft factory check at `checks/drafts/user-docs-quality/` (`check.mbtx`, `README.md`, and `fixtures/user_docs.feature`) that evaluates Markdown files in a directory (defaulting to `docs/`, excluding `docs/assets/`) with the same core rules, thresholds, weights, and grade bands as `rules/user-docs.yaml`.

#### Scenario: Draft check validates fixtures and scores the repository docs
- **WHEN** a contributor runs `mise run checks -- draft user-docs-quality`
- **THEN** the check passes formatting and wasm fixture tests (including nested 4-backtick fences, empty directory failure, symlink rejection, and rule parity with `rules/user-docs.yaml`), reports per-file scores, findings, and the overall mean score and grade for `docs/`, and exits with status 0 when there are no error findings and the mean score meets the floor

#### Scenario: Draft check flags defects and invalid arguments
- **WHEN** a caller runs `checks/drafts/user-docs-quality/check.mbtx` with `--path` pointing to an empty directory, a symlink, or a directory whose mean score is below `--min-score` or that has an image without alt text
- **THEN** the check prints the findings or error and exits with status 1, and IF the caller passes an unknown flag or out-of-range score floor, THEN the check prints usage on standard error and exits with status 2

### Requirement: Doc review mode and UI-change documentation triggers
The factory guidance SHALL define a read-only doc review mode in `.agents/skills/user-docs/SKILL.md` (with report format in `references/rubric-and-benchmarks.md`) and route UI and code-review entrypoints (`apps/web/AGENTS.md`, `.agents/skills/ui-design/SKILL.md`, `.agents/skills/code-review/SKILL.md`, `AGENTS.md`, and `SOFTWARE_FACTORY.md`) to require paired user-doc updates and refreshed orientation screenshots when visible UI or CLI surfaces change.

#### Scenario: Visible UI change triggers paired doc and screenshot guidance
- **WHEN** an agent reads `apps/web/AGENTS.md` or `.agents/skills/ui-design/SKILL.md` before changing visible screens, navigation, controls, dialogs, drawers, or shortcuts
- **THEN** the guidance instructs the agent to update matching user guides, refresh affected screenshots in `site/assets/screenshots/`, and run a `user-docs` doc review or record why no visible surface changed

#### Scenario: Code review checks UI-to-docs and screenshot parity
- **WHEN** a reviewer follows `.agents/skills/code-review/SKILL.md` on a diff that changes visible UI (`apps/web/`, `apps/desktop*`) or CLI commands (`apps/cli/`)
- **THEN** the checklist checks for paired documentation and screenshot updates and flags when a read-only `user-docs` doc review is needed
