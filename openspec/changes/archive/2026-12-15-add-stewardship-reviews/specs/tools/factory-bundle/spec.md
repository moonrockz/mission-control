## MODIFIED Requirements

### Requirement: Factory install
WHEN a user runs `mission-control-tools factory install`, the tools CLI SHALL install the canonical files of each skill of the factory bundle of its version, the wrappers of the selected agent tools, `.agents/factory/SOFTWARE_FACTORY.template.md`, and `.agents/factory/profile.md` when the selected profile is not `custom`, with the rules of the managed-bundles capability, SHALL write the factory lock, and SHALL print `factory: OK (mission-control-tools <version>)`.

#### Scenario: Fresh consumer repository
- **WHEN** a user runs `mission-control-tools factory install --agents claude,codex --profile scala3-sbt-kyo` in a Git repository with no factory files
- **THEN** the canonical files of the thirteen factory skills, the Claude Code wrappers, `.agents/factory/profile.md`, `.agents/factory/SOFTWARE_FACTORY.template.md`, and `.config/factory.lock.json` exist, no wrapper of a different agent tool exists, and the command exits with 0

#### Scenario: No MoonBit toolchain
- **WHEN** a user runs the install and the check in a repository on a machine with no `moon` command on the path
- **THEN** both commands exit with 0 and start no MoonBit process
