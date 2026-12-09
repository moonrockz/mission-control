# agents/cli-providers Specification

## Purpose

Provide `native` and `wasm` fail-closed streaming CLI provider runners for Claude Code and Codex implementing `AgentProvider` over `moonbitlang/async/process`, with absolute executable resolution, explicit environment allowlisting, bounded pre-parse stdout framing, process-tree cancellation, and verified capability probing.

## Requirements

### Requirement: Fail-closed startup isolation and capability probing
The CLI providers SHALL resolve each executable to a pinned absolute path (rejecting relative `PATH` entries and Windows CWD lookups), SHALL probe `--version` and `--help` under a bounded timeout for required isolation and resume flags, SHALL classify each provider as `Available`, `NotFound`, `Unusable`, or `Disabled`, and SHALL refuse launch fail-closed if the binary cannot enforce the requested mode.

#### Scenario: Missing executable reports NotFound without failing discovery
- **WHEN** discovery probes for `codex` in an environment where `codex` is absent from `PATH`
- **THEN** the probe returns `NotFound` and other discovered providers remain usable

#### Scenario: Workspace-local lookalike executable is never selected over PATH
- **WHEN** a workspace root contains an executable named `claude` or `codex` and `PATH` contains no empty or relative entries
- **THEN** discovery never resolves the workspace-local binary

#### Scenario: Claude binary lacking required isolation flags is refused fail-closed
- **WHEN** a planted `claude` binary omits `--restricted` from `--help`
- **THEN** the probe classifies it as `Unusable` and `ReadOnly` launch is refused without spawning a turn

### Requirement: Child environment allowlist and flag sanitization
The CLI providers SHALL spawn child processes with `inherit_env = false` using an explicit baseline allowlist plus trusted `env_passthrough` keys, SHALL close child standard input at launch, SHALL reject any trusted `extra_args` entry that attempts to override security-sensitive or wire-format flags (including aliases and `-c` config switches), and SHALL pass prompts and resume handles strictly as data after `--`.

#### Scenario: Unapproved parent environment variable does not reach child CLI
- **WHEN** the server process environment contains an unapproved secret variable `MC_INTERNAL_SECRET=topsecret` and runs a planted CLI that prints its environment
- **THEN** `MC_INTERNAL_SECRET` is absent from the child process environment

### Requirement: Bounded pre-parse stdout framing and streaming turn execution
The CLI providers SHALL read child standard output through a bounded incremental line framer (maximum 1 MiB per line) before UTF-8 validation and JSON parsing, SHALL stream normalized `AgentStreamItem` events into the session sink as lines arrive, SHALL capture a bounded stderr excerpt on failure, and SHALL settle oversized lines, invalid UTF-8, or malformed JSON with a typed `Failed` outcome and clean child termination without blocking concurrent server RPCs.

#### Scenario: Planted fake Claude CLI streams live events and completes
- **WHEN** `ClaudeCliProvider` runs a `ReadOnly` turn against a planted fake CLI emitting recorded Claude `stream-json` lines
- **THEN** the event sink receives `ExternalHandleCaptured` and assistant text events before the process exits, and `TurnOutcome` reports `Completed` with `structured_output` when present, usage, and cost

#### Scenario: Oversized unterminated stdout record fails cleanly without unbounded allocation
- **WHEN** a planted CLI emits one valid JSONL record followed by more than 1 MiB without a newline
- **THEN** the provider terminates the child process, returns `Failed(StreamLineTooLarge)`, and leaves concurrent server RPCs responsive

### Requirement: Cross-platform process-tree cancellation and shutdown reaping
WHEN a caller cancels an active CLI turn or the server shuts down (`stop_app` or `SIGTERM`), the CLI provider SHALL deliver `SIGTERM` on POSIX (bypassing inherited ignored `SIGINT` under background servers) or `SIGBREAK` on Windows with a 3-second grace window to capture late usage, and SHALL terminate the entire child process tree (including descendant helpers holding stdout open) before returning `Cancelled`.

#### Scenario: Cancelling a signal-ignoring child with a helper holding stdout terminates the tree
- **WHEN** a server started through the real background launcher cancels a planted CLI that ignores the grace signal and spawns a helper holding stdout open
- **THEN** both the child and helper exit within the teardown budget, any late flushed usage is retained when emitted, and the provider returns `Cancelled`
