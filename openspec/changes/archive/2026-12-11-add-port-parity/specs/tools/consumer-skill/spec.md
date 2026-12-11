# tools/consumer-skill Delta Specification

## MODIFIED Requirements

### Requirement: Topics of the skill
The `mission-control` skill SHALL list consumer commands (`mission-control-tools` including `--profile` and `port status`/`port check`, and `mission-control dictionary`), managed factory paths (six skills, `.agents/factory/profile.md`, `SOFTWARE_FACTORY.template.md`), optional `.agents/factory/local.md`, factory ledger, and OpenSpec setup, and SHALL point to `SOFTWARE_FACTORY.md` for stages, checkpoints, and delivery flows without copying their rules.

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
