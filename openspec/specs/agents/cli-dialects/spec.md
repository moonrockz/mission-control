# agents/cli-dialects Specification

## Purpose

Provide pure four-target fail-closed CLI command builders and JSONL stream dialect classifiers for Claude Code and Codex CLIs so argument ordering, mutation-policy isolation, resume bindings, structured output extraction, and stream classification are verified hermetically against recorded fixtures.

## Requirements

### Requirement: Fail-closed Claude Code CLI argument builder
The Claude dialect SHALL build streaming arguments with `--restricted`, `--strict-mcp-config`, `--disable-slash-commands`, and `--include-partial-messages`, SHALL pass `--tools Read,Glob,Grep` for `ReadOnly` and file-edit `--tools` with `--permission-mode acceptEdits` for `WorkspaceWrite`, SHALL reject `IsolatedWorktree`, SHALL append `--resume <handle>` on resume, and SHALL place `--` before the prompt.

#### Scenario: Claude ReadOnly turn uses restricted mode, explicit read-only tools, and positional prompt separator
- **WHEN** the Claude dialect builds arguments for a `ReadOnly` turn with prompt `"-review docs with spaces"`
- **THEN** the arguments include `--restricted`, `--strict-mcp-config`, `--disable-slash-commands`, `--tools`, `Read,Glob,Grep`, and end with `--` followed by `"-review docs with spaces"`

#### Scenario: Claude follow-up turn resumes external session
- **WHEN** the Claude dialect builds arguments for a turn with `ExternalSessionHandle("sess-123")`
- **THEN** the argument array includes `--resume` followed by `"sess-123"` before `--` and the prompt

### Requirement: Claude Code JSONL stream classifier
The Claude dialect SHALL classify recorded Claude Code `stream-json` lines into typed `AgentStreamItem` values including `ExternalHandleCaptured`, partial `stream_event` text and reasoning deltas reconciled against final assistant blocks without duplication, tool activity, `structured_output` JSON when present, final answer text, `TurnDelta` `Usage`, and exact `cost_usd`.

#### Scenario: Claude stream classifier extracts session id, reconciled deltas, structured output, and usage
- **WHEN** the Claude dialect classifies a recorded Claude Code `stream-json` transcript fixture containing `stream_event` deltas, a final assistant block, and a `result` line with `structured_output`
- **THEN** it emits `ExternalHandleCaptured`, non-duplicated assistant text, structured output JSON, and a completed outcome carrying exact token counts and `cost_usd`

### Requirement: Codex CLI argument builder with resume ordering and worktree binding
The Codex dialect SHALL place `-s <read-only|workspace-write>`, `-C <effective_cwd>`, `--skip-git-repo-check`, `--ignore-rules`, and `--json` before any `resume <handle>` subcommand, SHALL pass `--worktree` only on initial `IsolatedWorktree` turns, SHALL resume `IsolatedWorktree` turns using the recorded `WorktreeBinding.checkout_root` as `-C` without `--worktree` (refusing with `WorktreeBindingUnavailable` if absent), and SHALL separate the positional prompt with `--`.

#### Scenario: Codex initial IsolatedWorktree turn sets workspace-write and worktree flags
- **WHEN** the Codex dialect builds arguments for an initial `IsolatedWorktree` turn with working directory `/repo`
- **THEN** the argument array starts with `exec`, `-s`, `workspace-write`, `-C`, `/repo`, `--skip-git-repo-check`, `--ignore-rules`, `--json`, `--worktree`, and ends with `--` and the prompt

#### Scenario: Codex follow-up turn places sandbox and working directory before resume
- **WHEN** the Codex dialect builds arguments for a `ReadOnly` follow-up turn with `ExternalSessionHandle("thread-42")` and working directory `/repo`
- **THEN** `-s`, `read-only`, `-C`, `/repo`, `--skip-git-repo-check`, `--ignore-rules`, and `--json` appear after `exec` and before `resume`, `"thread-42"`, `--`, and the prompt

#### Scenario: Codex refuses IsolatedWorktree resume without a valid WorktreeBinding
- **WHEN** the Codex dialect builds arguments for an `IsolatedWorktree` follow-up turn with no `WorktreeBinding`
- **THEN** it refuses with `WorktreeBindingUnavailable`

### Requirement: Codex JSONL stream classifier with retry tolerance
The Codex dialect SHALL classify `thread.started`, `item.started`, `item.updated`, `item.completed`, `turn.completed`, and `turn.failed` JSONL lines into `AgentStreamItem` values, SHALL tag `turn.completed` usage as `CumulativeSessionSnapshot` with `cached_input_tokens` capped at `input_tokens`, and SHALL buffer top-level `error` lines as diagnostic notices until terminal resolution.

#### Scenario: Codex retryable error followed by turn.completed succeeds
- **WHEN** the Codex dialect classifies a transcript containing a top-level `error` line followed by `item.completed` (`agent_message`) and `turn.completed`
- **THEN** the classifier records a diagnostic notice and resolves the turn as `Completed` with the final answer and `CumulativeSessionSnapshot` usage

#### Scenario: Codex top-level error followed by failed exit without completion fails once
- **WHEN** the Codex dialect classifies a transcript containing a top-level `error` line followed by EOF and non-zero exit without `turn.completed`
- **THEN** the classifier resolves the turn once as `Failed` carrying the recorded error message

### Requirement: Forward-tolerant JSONL dialect parsing
IF a Claude or Codex JSONL stream contains an unrecognized event type or optional extra fields from a newer CLI version, THEN the dialect classifier SHALL ignore or record it as a non-fatal notice and SHALL NOT abort the session stream.

#### Scenario: Unknown event line does not fail the stream
- **WHEN** a dialect classifier receives a valid JSON object line with an unknown `type` field between valid message lines
- **THEN** the classifier continues processing subsequent lines and completes the turn normally
