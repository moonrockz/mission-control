## MODIFIED Requirements

### Requirement: Skill in the factory bundle
The factory bundle of `mission-control-tools` SHALL contain the thirteen skills `mission-control`, `test-director`, `code-review`, `adversarial-review`, `delivery-manager`, `domain-language`, `performance-auditor`, `performance-reviewer`, `ui-ux-auditor`, `ui-ux-reviewer`, `product-auditor`, `product-reviewer`, and `continuous-improvement`, with their canonical files under `.agents/skills/<skill>/` and a wrapper for each agent tool that has a wrapper path.

#### Scenario: Install with all agent tools
- **WHEN** a user runs `mission-control-tools factory install --agents all --profile scala3-sbt-kyo` in a new Git repository
- **THEN** `.agents/skills/<skill>/SKILL.md` and the six per-agent wrappers exist for each of the thirteen skills, `.agents/factory/profile.md` and `.agents/factory/SOFTWARE_FACTORY.template.md` exist, and the command exits with 0

#### Scenario: Install in a Scala repository with no MoonBit
- **WHEN** a user runs `mission-control-tools factory install --agents claude,codex --profile scala3-sbt-kyo` and then `mission-control-tools factory check --bundle` on a machine with no `moon` command
- **THEN** both commands exit with 0

### Requirement: Topics of the skill
The `mission-control` skill SHALL list consumer commands (`mission-control-tools` including `--profile` and `port status`/`port check`, and `mission-control dictionary`), managed factory paths (thirteen skills, `.agents/factory/profile.md`, `SOFTWARE_FACTORY.template.md`), optional `.agents/factory/local.md`, factory ledger, and OpenSpec setup, and SHALL point to `SOFTWARE_FACTORY.md` for stages, checkpoints, and delivery flows without copying their rules.

#### Scenario: Agent asks how to check the OpenSpec schema
- **WHEN** an agent in a consumer repository reads the skill to check its OpenSpec files
- **THEN** the skill names `mission-control-tools openspec check --bundle` and says that `openspec install` updates the files after a version bump

#### Scenario: Agent looks for the rules of the flow
- **WHEN** an agent reads the skill to find the rules of the delivery flow
- **THEN** the skill tells it to read the consumer's `AGENTS.md` first and links to the headings of `SOFTWARE_FACTORY.md` that have the rules of the flow and of the delivery checkpoints

#### Scenario: No copy of the checkpoint rules
- **WHEN** a maintainer reads the factory flow section of the skill
- **THEN** it has links to the headings `Stages of a change` and `Delivery flows` of `SOFTWARE_FACTORY.md` and no list of the delivery checkpoints or of the rules of a flow

#### Scenario: Agent asks how to check port parity
- **WHEN** an agent in a port repository reads the skill to verify `openspec/port.yaml`
- **THEN** the skill names `mission-control-tools port status` and `mission-control-tools port check --source <path>`
