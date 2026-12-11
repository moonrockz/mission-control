# Spec Delta

## MODIFIED Requirements

### Requirement: Skill in the factory bundle
The factory bundle of `mission-control-tools` SHALL contain the six skills `mission-control`, `test-director`, `code-review`, `adversarial-review`, `delivery-manager`, and `domain-language`, with their canonical files under `.agents/skills/<skill>/` and a wrapper for each agent tool that has a wrapper path.

#### Scenario: Install with all agent tools
- **WHEN** a user runs `mission-control-tools factory install --agents all --profile scala3-sbt-kyo` in a new Git repository
- **THEN** `.agents/skills/<skill>/SKILL.md` and the six per-agent wrappers exist for each of the six skills, `.agents/factory/profile.md` and `.agents/factory/SOFTWARE_FACTORY.template.md` exist, and the command exits with 0

#### Scenario: Install in a Scala repository with no MoonBit
- **WHEN** a user runs `mission-control-tools factory install --agents claude,codex --profile scala3-sbt-kyo` and then `mission-control-tools factory check --bundle` on a machine with no `moon` command
- **THEN** both commands exit with 0

### Requirement: Topics of the skill
The `mission-control` skill SHALL list consumer commands (`mission-control-tools` with `--profile`, `mission-control dictionary`), managed factory paths (six skills, `.agents/factory/profile.md`, `SOFTWARE_FACTORY.template.md`), optional `.agents/factory/local.md`, factory ledger, and OpenSpec setup, and SHALL point to `SOFTWARE_FACTORY.md` for stages, checkpoints, and delivery flows without copying their rules.

#### Scenario: Agent asks how to check the OpenSpec schema
- **WHEN** an agent in a consumer repository reads the skill to check its OpenSpec files
- **THEN** the skill names `mission-control-tools openspec check --bundle` and says that `openspec install` updates the files after a version bump

#### Scenario: Agent looks for the rules of the flow
- **WHEN** an agent reads the skill to find the rules of the delivery flow
- **THEN** the skill tells it to read the consumer's `AGENTS.md` first and links to the headings of `SOFTWARE_FACTORY.md` that have the rules of the flow and of the delivery checkpoints

#### Scenario: No copy of the checkpoint rules
- **WHEN** a maintainer reads the factory flow section of the skill
- **THEN** it has links to the headings `Stages of a change` and `Delivery flows` of `SOFTWARE_FACTORY.md` and no list of the delivery checkpoints or of the rules of a flow

### Requirement: Line endings in a consumer
The `mission-control` skill SHALL give the `.gitattributes` lines that keep the managed files of the factory bundle (skills, wrappers, and `.agents/factory/`) and of the OpenSpec schema with LF line endings.

#### Scenario: Consumer on Windows
- **WHEN** an agent on Windows reads the skill before the first commit of the managed files
- **THEN** the skill gives `text eol=lf` lines for `.agents/skills/**`, `.agents/factory/**`, and each wrapper folder of the selected agent tools
