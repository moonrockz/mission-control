# tooling/ui-design-agent Specification

## Purpose

Give coding agents consistent, progressive-disclosure guidance for designing and implementing Mission Control's Rabbita web UI across every supported agent tool, without duplicating rules across tool-specific wrappers.

## Requirements

### Requirement: Canonical progressive-disclosure UI design skill
The repository SHALL provide one canonical UI design skill that routes agents on demand to general frontend design guidance, web UI package rules, and dedicated Rabbita and rui reference guides.

#### Scenario: Agent loads visual direction and Rabbita guidance on demand
- **WHEN** an agent starts a web UI design or component task using the canonical UI design skill
- **THEN** the skill points the agent to `.agents/skills/frontend-design/SKILL.md` for visual craft, `apps/web/AGENTS.md` for package boundaries, and focused reference files for Rabbita/`rui` TEA patterns, focus/accessibility, and SVG/CSS conventions

#### Scenario: Vendored frontend design skill remains unchanged
- **WHEN** the repository updates Rabbita or Mission Control UI design rules
- **THEN** the updates land in the canonical UI design skill and its references while `.agents/skills/frontend-design/SKILL.md` stays untouched

### Requirement: Cross-tool UI design agent registration
The repository SHALL register the UI design agent and skill wrappers for every supported agent tool as thin pointers to the canonical UI design skill and web UI guide, without duplicating design or framework rules in tool-specific wrappers.

#### Scenario: Every supported agent tool discovers the UI design agent
- **WHEN** a contributor checks the agent registration table in root `AGENTS.md` and the per-tool agent and skill directories
- **THEN** Claude Code, Codex, Cursor, GitHub Copilot, Antigravity, Gemini CLI, Grok Build, OpenCode, and Muse each resolve to the canonical UI design skill via thin wrappers that hold no duplicated rules

#### Scenario: Single source of truth for UI rules
- **WHEN** a maintainer changes a Rabbita or `rui` pitfall note
- **THEN** editing the canonical UI design skill or its reference files updates the guidance for every supported agent tool

### Requirement: Local web UI agent guide
The web UI package SHALL provide a local `AGENTS.md` guide that documents its sub-package map, purity boundaries, reusable SVG asset conventions, verification commands, and on-demand links to the UI design skill and coding standards.

#### Scenario: Contributor locates the right sub-package and checks
- **WHEN** a contributor or agent opens `apps/web/AGENTS.md` before changing the web UI
- **THEN** the guide identifies the responsible sub-package, states where JavaScript FFI and network I/O are permitted, specifies how to add reusable SVG icons, and lists the test and bundle commands
