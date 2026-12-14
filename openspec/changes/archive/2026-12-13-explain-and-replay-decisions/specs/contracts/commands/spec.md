# Spec Delta

## MODIFIED Requirements

### Requirement: Command tree
The contracts SHALL list the commands as a tree covering the `kb`, `config`, `project`, `workspace`, `run`, `product`, `dictionary`, `agent`, `tool`, and `decision` nouns (including `workspace` and `product` lifecycle verbs, `run list`, `dictionary` verbs, `tool` verbs, and `decision evaluate` / `decision replay`), the `desktop` command with `install` and `update`, and the single commands `web`, `token`, `status`, `stop`, `serve`, `mcp`, `doctor`, `dry`, `help`, and `version`.

#### Scenario: Help lists the nouns
- **WHEN** the CLI prints its help text
- **THEN** the text lists `kb`, `config`, `project`, `workspace`, `run`, `product`, `dictionary`, `agent`, `tool`, `decision`, `web`, `token`, `desktop`, `status`, `stop`, `serve`, `mcp`, `doctor`, `dry`, `help` and `version`

#### Scenario: Command with verbs
- **WHEN** a caller parses the command paths `desktop`, `desktop install`, `desktop update` and `desktop upgrade`
- **THEN** the results are the command that opens the window, the install command, and two times the update command, whose CLI path is `desktop update`

#### Scenario: Workspace commands
- **WHEN** a caller parses the command paths `workspace list`, `workspace show`, `workspace sources`, `workspace create`, `workspace rename`, `workspace reset`, and `workspace delete`
- **THEN** the Proton IDs are `mission-control.workspace.list`, `mission-control.workspace.show`, `mission-control.workspace.sources`, `mission-control.workspace.create`, `mission-control.workspace.rename`, `mission-control.workspace.reset`, and `mission-control.workspace.delete`

#### Scenario: Doctor command
- **WHEN** a caller parses the command path `doctor`
- **THEN** the result is `Doctor` with CLI path `doctor` and Proton ID `mission-control.doctor`

#### Scenario: Run command
- **WHEN** a caller parses the command path `run list`
- **THEN** the result has the CLI path `run list` and the Proton ID `mission-control.run.list`

#### Scenario: Product command
- **WHEN** a caller parses the command paths `product list`, `product create`, `product update`, `product archive`, `product restore`, `product bin`, `product trash`, and `product purge`
- **THEN** the Proton IDs are `mission-control.product.list`, `mission-control.product.create`, `mission-control.product.update`, `mission-control.product.archive`, `mission-control.product.restore`, `mission-control.product.bin`, `mission-control.product.trash`, and `mission-control.product.purge`

#### Scenario: Token command
- **WHEN** a caller parses the command path `token`
- **THEN** the result has the CLI path `token` and the Proton ID `mission-control.token`

#### Scenario: Dictionary commands
- **WHEN** a caller parses the command paths `dictionary show`, `dictionary add`, `dictionary alias`, `dictionary deprecate`, `dictionary audit` and `dictionary format`
- **THEN** the Proton IDs are `mission-control.dictionary.show`, `mission-control.dictionary.add`, `mission-control.dictionary.alias`, `mission-control.dictionary.deprecate`, `mission-control.dictionary.audit` and `mission-control.dictionary.format`

#### Scenario: Dictionary noun without a verb
- **WHEN** a caller parses the command path `dictionary`
- **THEN** the parse raises the missing verb error with the noun `dictionary`, as it does for `kb`

#### Scenario: Tool commands parse with canonical Proton IDs
- **WHEN** a caller parses the command paths `tool list`, `tool describe`, and `tool call`
- **THEN** their Proton IDs are `mission-control.tool.list`, `mission-control.tool.describe`, and `mission-control.tool.call`

#### Scenario: Tool noun without a verb raises MissingVerb
- **WHEN** a caller parses the command path `tool`
- **THEN** the parse raises the missing verb error with the noun `tool`

#### Scenario: MCP command parses with canonical Proton ID
- **WHEN** a caller parses the command path `mcp`
- **THEN** the result is `Mcp` with CLI path `mcp` and Proton ID `mission-control.mcp`

#### Scenario: Decision commands parse with canonical Proton IDs
- **WHEN** a caller parses the command paths `decision evaluate` and `decision replay`
- **THEN** their Proton IDs are `mission-control.decision.evaluate` and `mission-control.decision.replay`

## ADDED Requirements

### Requirement: Shared workspace decision command and mutually exclusive CLI input modes
The shared app contracts SHALL declare `read_workspace_decision` (`WorkspaceRef -> WorkspaceDecisionReport`, carrying per-item decisions and workspace fallback replay) with deterministic constructor-wrapper JSON codecs across all four targets. The CLI SHALL treat `--workspace` (calling `read_workspace_decision` without reading stdin) and `--stdin` on `decision evaluate` as mutually exclusive.

#### Scenario: WorkspaceDecisionReport round-trips JSON deterministically
- **WHEN** a caller serializes and deserializes `WorkspaceDecisionReport` containing per-item Rego replay evidence, DRY findings, snapshot snippets, and rubric contributions
- **THEN** every field round-trips identically across all compilation targets

#### Scenario: Decision evaluate with --workspace never reads stdin
- **WHEN** a caller invokes `mission-control decision evaluate --workspace main`
- **THEN** the CLI calls `read_workspace_decision` without reading standard input, and passing both `--workspace` and `--stdin` exits with usage error code `2`
