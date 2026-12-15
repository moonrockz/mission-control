# tools/consumer-skill Specification

## Purpose

Give an agent in a consumer repository one released skill that says how to use Mission Control there: the commands, the factory flow, the factory ledger, the OpenSpec setup and the place of each rule. The skill points to commands and files and copies no rule that has a source of truth elsewhere.

The skill is the first content of the factory bundle. `mission-control-tools factory install` writes it, and `mission-control-tools factory check` finds drift. Example, in `moonrockz/eventing-scala`: `mission-control-tools factory install --agents claude,codex` writes `.agents/skills/mission-control/SKILL.md` and `.claude/skills/mission-control/SKILL.md`.

## Requirements

### Requirement: Skill in the factory bundle
The factory bundle of `mission-control-tools` SHALL contain the thirteen skills `mission-control`, `test-director`, `code-review`, `adversarial-review`, `delivery-manager`, `domain-language`, `performance-auditor`, `performance-reviewer`, `ui-ux-auditor`, `ui-ux-reviewer`, `product-auditor`, `product-reviewer`, and `continuous-improvement`, with their canonical files under `.agents/skills/<skill>/` and a wrapper for each agent tool that has a wrapper path.

#### Scenario: Install with all agent tools
- **WHEN** a user runs `mission-control-tools factory install --agents all --profile scala3-sbt-kyo` in a new Git repository
- **THEN** `.agents/skills/<skill>/SKILL.md` and the six per-agent wrappers exist for each of the thirteen skills, `.agents/factory/profile.md` and `.agents/factory/SOFTWARE_FACTORY.template.md` exist, and the command exits with 0

#### Scenario: Install in a Scala repository with no MoonBit
- **WHEN** a user runs `mission-control-tools factory install --agents claude,codex --profile scala3-sbt-kyo` and then `mission-control-tools factory check --bundle` on a machine with no `moon` command
- **THEN** both commands exit with 0

### Requirement: Drift of the skill
WHEN a consumer runs `mission-control-tools factory check --bundle` after an edit of a file of the `mission-control` skill or after a change of the tools version without an install, the tools CLI SHALL exit with 1 and name the cause.

#### Scenario: Local edit
- **WHEN** a consumer edits `.agents/skills/mission-control/SKILL.md`
- **THEN** the check prints `mission-control-tools factory: Drift: .agents/skills/mission-control/SKILL.md` and exits with 1

#### Scenario: Version mismatch
- **WHEN** the factory lock records tools version 0.3.0 and the check runs with version 0.4.0
- **THEN** the check prints the tool-version message and exits with 1

### Requirement: Skill frontmatter
The canonical `SKILL.md` of the `mission-control` skill SHALL start with YAML frontmatter that has `name: mission-control` and a `description` that says when an agent uses the skill, and each wrapper SHALL have the same `name` and `description`.

#### Scenario: Wrapper of Claude Code
- **WHEN** the factory bundle makes the Claude Code wrapper
- **THEN** its frontmatter has the `name` and `description` of the canonical skill and its body tells the agent to read `.agents/skills/mission-control/SKILL.md`

### Requirement: Release version in the skill
The canonical `SKILL.md` SHALL state the tools version that ships it, and that version SHALL be the version of `apps/tools/moon.mod`.

#### Scenario: Version bump
- **WHEN** a maintainer runs `moonx scripts/versions.mbtx set-tools 0.4.0`
- **THEN** the skill states version 0.4.0 and `mise run validate:versions` passes

#### Scenario: Old version text
- **WHEN** the skill states a version that is different from `apps/tools/moon.mod`
- **THEN** `mise run validate:versions` fails and names the skill file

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

### Requirement: Consumer files first
The `mission-control` skill SHALL tell an agent that the consumer's own `AGENTS.md` and its own rule files have priority over the skill, and that a local rule goes into a consumer file and not into a managed file.

#### Scenario: Local rule
- **WHEN** an agent wants to add a rule of the consumer repository
- **THEN** the skill tells it to put the rule in a consumer file, because `factory install` refuses a local edit of a managed file

### Requirement: Commands of the same release
Each command that the `mission-control` skill names after `mission-control-tools` or `mission-control` SHALL exist in the command table of the tools CLI or of the main CLI of the same commit, each word after the command SHALL be an option, the value of an option or a placeholder such as `<change-id>`, and a test in this repository SHALL fail when one does not.

#### Scenario: Renamed command
- **WHEN** a maintainer renames a tools command and does not change the skill
- **THEN** the test fails and names the command and the line of the skill

#### Scenario: Command of a later change
- **WHEN** the skill names `mission-control-tools factory converge` and the command table has no such command
- **THEN** the test fails

#### Scenario: Help and placeholders
- **WHEN** the skill names `mission-control --help`, `mission-control-tools factory help` and `mission-control-tools factory open <change-id>`
- **THEN** the test passes

#### Scenario: Argument without a placeholder
- **WHEN** the skill names `mission-control-tools factory open add-widget`
- **THEN** the test fails and names the word `add-widget` and the line

### Requirement: Links of the same release
Each link of the `mission-control` skill to the Mission Control repository SHALL use the tag `tools-v<version>` of the release that ships it, SHALL name a file that exists in this repository at the same commit, and SHALL name only a heading that exists in that file when it has an anchor.

#### Scenario: Link to the ledger guide
- **WHEN** the skill links to `docs/guides/factory-ledger.md` at the tag of its release
- **THEN** the test finds the file at the same commit and passes

#### Scenario: Broken anchor
- **WHEN** a maintainer renames a heading of `SOFTWARE_FACTORY.md` that the skill links to
- **THEN** the test fails and names the link

### Requirement: No MoonBit toolchain
The `mission-control` skill SHALL name no `moon` command, SHALL have no word `moonx` and no `.mbtx` file, and a test in this repository SHALL fail when it does.

#### Scenario: MoonBit task in the skill
- **WHEN** a maintainer adds `moon test` to the skill
- **THEN** the test fails and names the line

#### Scenario: moonx in prose
- **WHEN** a maintainer adds the sentence "Run moonx to build." to the skill
- **THEN** the test fails and names the line

### Requirement: Line endings in a consumer
The `mission-control` skill SHALL give the `.gitattributes` lines that keep the managed files of the factory bundle (skills, wrappers, and `.agents/factory/`) and of the OpenSpec schema with LF line endings.

#### Scenario: Consumer on Windows
- **WHEN** an agent on Windows reads the skill before the first commit of the managed files
- **THEN** the skill gives `text eol=lf` lines for `.agents/skills/**`, `.agents/factory/**`, and each wrapper folder of the selected agent tools
