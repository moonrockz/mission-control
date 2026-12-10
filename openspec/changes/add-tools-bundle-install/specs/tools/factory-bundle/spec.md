# Spec Delta

## Purpose

Install and check the portable parts of the software factory in a consumer repository with one released binary, so that a consumer in any language gets the same skills and agent wrappers as the release, and sees each local edit and each version mismatch.

The factory bundle has skills. Each skill has its canonical files under `.agents/skills/<skill>/` and one wrapper for each selected agent tool that does not read `.agents/skills/` itself. A later release can add a skill, a file or a selection key without a new lock format.

| Agent id | Agent tool | Wrapper of the skill `<skill>` |
| --- | --- | --- |
| `claude` | Claude Code | `.claude/skills/<skill>/SKILL.md` |
| `codex` | Codex | none: Codex reads `.agents/skills/` |
| `cursor` | Cursor | `.cursor/skills/<skill>/SKILL.md` |
| `github-copilot` | GitHub Copilot | `.github/skills/<skill>/SKILL.md` |
| `gemini` | Gemini CLI | `.gemini/skills/<skill>/SKILL.md` |
| `grok` | Grok Build | `.grok/skills/<skill>/SKILL.md` |
| `opencode` | OpenCode | `.opencode/skills/<skill>/SKILL.md` |
| `antigravity` | Antigravity | none: Antigravity reads `.agents/skills/` |
| `muse` | Muse | none: Muse reads `.agents/skills/` |

## ADDED Requirements

### Requirement: Factory install
WHEN a user runs `mission-control-tools factory install`, the tools CLI SHALL install the canonical files of each skill of the factory bundle of its version and the wrappers of the selected agent tools, with the rules of the managed-bundles capability, SHALL write the factory lock, and SHALL print `factory: OK (mission-control-tools <version>)`.

#### Scenario: Fresh consumer repository
- **WHEN** a user runs `mission-control-tools factory install --agents claude,codex` in a Git repository with no factory files
- **THEN** the canonical skill files, the Claude Code wrappers and `.config/factory.lock.json` exist, no wrapper of a different agent tool exists, and the command exits with 0

#### Scenario: No MoonBit toolchain
- **WHEN** a user runs the install and the check in a repository on a machine with no `moon` command on the path
- **THEN** both commands exit with 0 and start no MoonBit process

### Requirement: Selection of agent tools
The tools CLI SHALL take `--agents` with a comma-separated list of the agent ids `claude`, `codex`, `cursor`, `github-copilot`, `gemini`, `grok`, `opencode`, `antigravity` and `muse`, or the word `all` alone, and SHALL record the selected ids in the factory lock in the order of the table, whatever the order of the list.

#### Scenario: All agent tools
- **WHEN** a user runs `mission-control-tools factory install --agents all`
- **THEN** the lock records the nine agent ids and the install writes the wrappers of the six agent tools that have a wrapper path

#### Scenario: Unknown agent id
- **WHEN** a user runs `mission-control-tools factory install --agents claude,vim`
- **THEN** the command prints `unknown agent 'vim'` and the usage to standard error and exits with 2 before it reads a file

#### Scenario: Order of the list
- **WHEN** a user runs `mission-control-tools factory install --agents codex,claude`
- **THEN** the lock records the selection `{"agents": ["claude", "codex"]}`

### Requirement: Malformed agent list
WHEN the value of `--agents` is empty, has an empty item, names an agent id two times, or has `all` together with a different item, the tools CLI SHALL print `invalid agent list '<value>'` and the usage to standard error and exit with 2 before it reads a file.

#### Scenario: Malformed lists
- **WHEN** a user runs `mission-control-tools factory install` with `--agents ""`, `--agents claude,`, `--agents claude,claude` or `--agents all,claude`
- **THEN** the command prints the invalid-agent-list message with that value and exits with 2

### Requirement: Selection of a later install
WHEN a user runs `factory install` without `--agents`, the tools CLI SHALL use the selection that the factory lock records, and WHEN the repository has no factory lock, the tools CLI SHALL stop with `The first factory install needs --agents, for example --agents claude,codex or --agents all.` and exit with 1 before it writes a file.

#### Scenario: Update keeps the selection
- **WHEN** the lock records `claude` and `cursor` and a user runs `mission-control-tools factory install` with a later tool version
- **THEN** the install updates the canonical files and the Claude Code and Cursor wrappers and records the same selection

#### Scenario: First install without a selection
- **WHEN** a user runs `mission-control-tools factory install` in a repository without `.config/factory.lock.json`
- **THEN** the command prints the first-install message, exits with 1 and writes no file

### Requirement: Change of the selection
WHEN a user runs `factory install` with a selection that removes an agent tool from the selection of the lock, the tools CLI SHALL retire the wrappers of that agent tool with the retirement rule of the managed-bundles capability.

#### Scenario: Remove an agent tool
- **WHEN** the lock records `claude,cursor` and a user runs `mission-control-tools factory install --agents claude`
- **THEN** the unchanged Cursor wrappers are deleted and the lock records only `claude`

### Requirement: Factory lock
The tools CLI SHALL keep the factory lock at `.config/factory.lock.json` as a JSON object with `"format": 1`, `"bundle": "factory"`, the tool module, the tool version, a `"selection"` object with the `"agents"` list, and a `"files"` object that maps each managed path to its SHA-256.

#### Scenario: Lock content
- **WHEN** tools version 0.3.0 installs the bundle with `--agents claude`
- **THEN** the lock has the format 1, the bundle `factory`, the tool `moonrockz/mission-control-tools`, the version `0.3.0`, the selection `{"agents": ["claude"]}` and one digest for each canonical file and each Claude Code wrapper

### Requirement: Unknown selection key
WHEN `factory install` reads a factory lock whose `"selection"` object has a key that this tool version does not know, the tools CLI SHALL stop with `Factory lock selects <key>, which <tool> <version> does not know. Use the tool version that the lock records.` and exit with 1 before it reads a managed file, with or without `--agents`.

#### Scenario: Lock of a later release with a profile
- **WHEN** the selection of the lock has the key `profile` and the tool version does not know that key
- **THEN** the install prints the unknown-selection message and the files and the lock keep their bytes

### Requirement: Unknown agent id in a lock
WHEN `factory install` reads a factory lock whose `"agents"` list has an id that this tool version does not know, the tools CLI SHALL stop with `Factory lock selects agent <id>, which <tool> <version> does not know. Use the tool version that the lock records.` and exit with 1 before it reads a managed file, with or without `--agents`.

#### Scenario: Agent tool of a later release
- **WHEN** the lock records the agent id `zed` and the tool version does not know it
- **THEN** the install prints the unknown-agent message and the files and the lock keep their bytes

### Requirement: Factory snapshot check
WHEN a user runs `mission-control-tools factory check`, the tools CLI SHALL compare each file that the factory lock records, in path order, with its digest, SHALL NOT compare the file set, the selection or the bytes with the bundle of the binary, SHALL accept a selection key and an agent id that it does not know, and SHALL print `factory snapshot: OK` and exit with 0 when the lock and the files agree.

#### Scenario: Valid snapshot
- **WHEN** the lock and each managed file agree
- **THEN** the command prints `factory snapshot: OK` and exits with 0

#### Scenario: Snapshot of an older tool version
- **WHEN** tools version 0.4.0, whose bundle has more skills, checks a repository that tools version 0.3.0 installed, and nothing is edited
- **THEN** the command prints `factory snapshot: OK` and exits with 0

#### Scenario: Snapshot of a newer lock
- **WHEN** tools version 0.3.0 checks a repository that a later version installed with the selection key `profile`, the agent id `zed` and files that 0.3.0 does not know, and nothing is edited
- **THEN** the command prints `factory snapshot: OK` and exits with 0

### Requirement: Factory bundle check
WHEN a user runs `mission-control-tools factory check --bundle` and the lock records this tool module and version, the tools CLI SHALL also report a file set that is different from the bundle for the recorded selection and a managed file that differs from the bundle in the binary.

#### Scenario: Same version, nothing edited
- **WHEN** the lock records the version of the binary and nothing is edited
- **THEN** the command prints `factory snapshot: OK` and exits with 0

### Requirement: Factory bundle check of a different tool version
WHEN a user runs `mission-control-tools factory check --bundle` and the lock records a different tool module or version, the tools CLI SHALL report the tool-version problem first and then only the problems of the snapshot check, and SHALL NOT compare the file set, the selection or the bytes with the bundle of the binary.

#### Scenario: Pin moved without install
- **WHEN** the lock records tool version 0.3.0 and the binary is version 0.4.0
- **THEN** the command prints `mission-control-tools factory: Factory lock records mission-control-tools 0.3.0; this is mission-control-tools 0.4.0. Run mission-control-tools factory install.` and exits with 1

#### Scenario: Grown bundle
- **WHEN** the bundle of tools version 0.4.0 has a skill that the 0.3.0 lock does not record, and nothing is edited
- **THEN** the check of version 0.4.0 prints only the tool-version line and exits with 1

#### Scenario: Older tool on a newer lock
- **WHEN** tools version 0.3.0 checks a lock of version 0.4.0 with the selection key `profile`, and nothing is edited
- **THEN** the command prints only the tool-version line and exits with 1

#### Scenario: Local drift after a moved pin
- **WHEN** the lock records tool version 0.3.0, the binary is version 0.4.0, and a skill file is edited
- **THEN** the command prints the tool-version line and then the drift line of that file, and exits with 1

### Requirement: Unknown selection in a bundle check
WHEN a user runs `mission-control-tools factory check --bundle`, the lock records this tool module and version, and its selection has a key or an agent id that this tool version does not know, the tools CLI SHALL report `Unsupported factory lock` with the code `unsupported-lock`, SHALL NOT compare the file set with the bundle, and SHALL exit with 1.

#### Scenario: Edited selection
- **WHEN** a user adds the key `profile` to the selection of a lock that the same version wrote
- **THEN** the command prints `mission-control-tools factory: Unsupported factory lock` and exits with 1

#### Scenario: Relocked file
- **WHEN** a user edits a managed file and writes its new digest into the lock by hand
- **THEN** the command prints `mission-control-tools factory: Bundle drift: <path> differs from mission-control-tools <version>` and exits with 1

### Requirement: Factory check problems
The tools CLI SHALL report each problem of a factory check on one line of standard error after `mission-control-tools factory: `, in the order lock, managed files by path, and SHALL use these texts: `Missing file: <path>`, `Unsupported factory lock`, `Unexpected factory file set`, `Missing digest: <path>`, `Drift: <path>`, the line-endings text, the tool-version text and the bundle-drift text.

#### Scenario: Edited skill
- **WHEN** a user edits `.agents/skills/<skill>/SKILL.md` of the bundle
- **THEN** the check prints `mission-control-tools factory: Drift: .agents/skills/<skill>/SKILL.md` and exits with 1

#### Scenario: Deleted wrapper
- **WHEN** a user deletes a Claude Code wrapper that the lock records
- **THEN** the check prints `mission-control-tools factory: Missing file: <path>` for it and exits with 1

#### Scenario: Missing lock
- **WHEN** the repository has no `.config/factory.lock.json`
- **THEN** the check prints `mission-control-tools factory: Missing file: .config/factory.lock.json` and exits with 1

#### Scenario: Two problems
- **WHEN** one skill file is edited and one wrapper is deleted
- **THEN** the check prints two lines, sorted by path, and exits with 1

### Requirement: Factory JSON check report
WHEN a user adds `--json` to `factory check`, the tools CLI SHALL print one JSON object on standard output with the tool name and version, `"command": "factory check"`, the check level, the repository path, an `ok` value and a list of problems, each with a code, an optional path and a message, and SHALL keep the exit code of the text mode.

#### Scenario: Drift as JSON
- **WHEN** a user runs `mission-control-tools factory check --json` and a skill file is edited
- **THEN** standard output is a JSON object with `"ok": false` and one problem with the code `drift` and the path of the file, and the exit code is 1

### Requirement: Factory problem codes
The tools CLI SHALL use the problem codes `missing-file`, `unsupported-lock`, `file-set`, `missing-digest`, `drift`, `line-endings`, `tool-version`, `bundle-drift` and `error` in the factory JSON check report.

#### Scenario: Unreadable repository as JSON
- **WHEN** a user runs `mission-control-tools factory check --json --repo /no/such/repo`
- **THEN** standard output is a JSON object with `"ok": false` and one problem with the code `error`, and the exit code is 1

### Requirement: Factory bundle repository option
The tools CLI SHALL take the repository root of `factory install` and `factory check` from `--repo <path>`, with the current directory as the default, and SHALL refuse a positional argument with exit code 2.

#### Scenario: Positional argument
- **WHEN** a user runs `mission-control-tools factory check ../consumer`
- **THEN** the command prints `unexpected argument '../consumer'` and the usage to standard error and exits with 2
