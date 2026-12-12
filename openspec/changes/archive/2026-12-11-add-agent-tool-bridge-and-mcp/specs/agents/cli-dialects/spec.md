# Spec Delta

## MODIFIED Requirements

### Requirement: Fail-closed Claude Code CLI argument builder
The Claude dialect SHALL pass `--restricted`, `--strict-mcp-config`, `--disable-slash-commands`, and `--include-partial-messages`, SHALL pass `--mcp-config <path>` paired with exact `--allowedTools` `mcp__mission-control__*` names only when an isolated MCP config is supplied, SHALL bound `--tools` by `MutationPolicy`, SHALL reject `IsolatedWorktree`, SHALL append `--resume <handle>` on resume, and SHALL support stdin prompt delivery or `-- <prompt>`.

#### Scenario: Claude ReadOnly turn uses restricted mode, explicit read-only tools, and positional prompt separator
- **WHEN** the Claude dialect builds arguments for a `ReadOnly` turn with no MCP config and prompt `"-review docs with spaces"`
- **THEN** the arguments include `--restricted`, `--strict-mcp-config`, `--disable-slash-commands`, `--tools`, `Read,Glob,Grep`, omit `--mcp-config` and `--allowedTools`, and end with `--` followed by `"-review docs with spaces"`

#### Scenario: Claude turn with isolated MCP config passes strict-mcp-config and exact allowedTools
- **WHEN** the Claude dialect builds arguments for a turn supplying ephemeral MCP config `"/private/mc-mcp.json"` and allowed tools `["mcp__mission-control__read_scorecard"]`
- **THEN** the arguments include `--restricted`, `--strict-mcp-config`, `--mcp-config`, `"/private/mc-mcp.json"`, `--allowedTools`, `"mcp__mission-control__read_scorecard"`

#### Scenario: Claude follow-up turn resumes external session
- **WHEN** the Claude dialect builds arguments for a turn with `ExternalSessionHandle("sess-123")`
- **THEN** the argument array includes `--resume` followed by `"sess-123"` before `--` and the prompt

### Requirement: Claude Code JSONL stream classifier
The Claude dialect SHALL classify Claude Code `stream-json` lines into `AgentStreamItem` values including `ExternalHandleCaptured`, `McpServerStatusObserved` from `system` init `mcp_servers` (including empty `[]`), reconciled text and reasoning deltas without duplication, tool activity, `structured_output`, final answer text, `TurnDelta` `Usage`, and exact `cost_usd`.

#### Scenario: Claude stream classifier extracts session id, reconciled deltas, structured output, and usage
- **WHEN** the Claude dialect classifies a recorded Claude Code `stream-json` transcript fixture containing `stream_event` deltas, a final assistant block, and a `result` line with `structured_output`
- **THEN** it emits `ExternalHandleCaptured`, non-duplicated assistant text, structured output JSON, and a completed outcome carrying exact token counts and `cost_usd`

#### Scenario: Claude stream classifier observes empty or non-connected MCP server status
- **WHEN** the Claude dialect classifies a `system` init JSONL line whose `mcp_servers` array is `[]` or lists `{"name": "mission-control", "status": "failed"}`
- **THEN** the classifier emits `McpServerStatusObserved` with the observed entries without aborting the stream

### Requirement: Codex CLI argument builder with resume ordering and worktree binding
The Codex dialect SHALL place `-s <read-only|workspace-write>`, `-C <effective_cwd>`, `--skip-git-repo-check`, `--ignore-rules`, `--ignore-user-config` and `--disable apps` (when supported by probe), and `--json` before any `resume <handle>` subcommand, SHALL pass `--worktree` only on initial `IsolatedWorktree` turns, SHALL resume `IsolatedWorktree` using `WorktreeBinding.checkout_root`, and SHALL support stdin prompt (`-`) or `-- <prompt>`.

#### Scenario: Codex initial IsolatedWorktree turn sets workspace-write and worktree flags
- **WHEN** the Codex dialect builds arguments for an initial `IsolatedWorktree` turn with working directory `/repo`
- **THEN** the argument array starts with `exec`, `-s`, `workspace-write`, `-C`, `/repo`, `--skip-git-repo-check`, `--ignore-rules`, `--json`, `--worktree`, and ends with `--` and the prompt

#### Scenario: Codex follow-up turn places sandbox and working directory before resume
- **WHEN** the Codex dialect builds arguments for a `ReadOnly` follow-up turn with `ExternalSessionHandle("thread-42")` and working directory `/repo`
- **THEN** `-s`, `read-only`, `-C`, `/repo`, `--skip-git-repo-check`, `--ignore-rules`, and `--json` appear after `exec` and before `resume`, `"thread-42"`, `--`, and the prompt

#### Scenario: Codex refuses IsolatedWorktree resume without a valid WorktreeBinding
- **WHEN** the Codex dialect builds arguments for an `IsolatedWorktree` follow-up turn with no `WorktreeBinding`
- **THEN** it refuses with `WorktreeBindingUnavailable`

#### Scenario: Codex isolates ambient MCP namespaces when probed flags are available
- **WHEN** the Codex dialect builds arguments with `isolate_ambient_mcp = true` and stdin prompt delivery
- **THEN** the arguments include `--ignore-user-config`, `--disable`, `apps` before any `resume`, and pass `-` to read the prompt from stdin
