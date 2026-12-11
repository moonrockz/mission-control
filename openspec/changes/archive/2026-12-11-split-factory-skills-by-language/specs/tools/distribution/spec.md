# Spec Delta

## MODIFIED Requirements

### Requirement: Bundle smoke check on each platform
WHEN the tools release workflow smoke checks a binary on Linux, macOS or Windows, the smoke check SHALL install and check the moonrockz-design bundle and the factory bundle (including `--profile scala3-sbt-kyo` and switching to `--profile custom`) in a new temporary Git repository, and SHALL run the binary with a path from which it removed each directory that has a MoonBit command.

#### Scenario: Windows smoke check
- **WHEN** the smoke check runs the Windows binary
- **THEN** `openspec install --schema moonrockz-design`, `openspec check --bundle`, `factory install --agents all --profile scala3-sbt-kyo`, `factory check --bundle`, and switching to `factory install --profile custom` exit with 0 in the temporary repository

#### Scenario: No MoonBit on the path of the binary
- **WHEN** the smoke check makes the path for the binary on Linux, macOS or Windows
- **THEN** no directory of that path has `moon`, `moon.exe`, `moonx` or `moonx.exe`, and `git --version` exits with 0 with that path
