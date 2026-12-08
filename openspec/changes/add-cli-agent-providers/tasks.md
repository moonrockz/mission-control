# Tasks

## 1. Shared agent contracts and versioned CLI JSONL codecs (`pkgs/contracts`, `moonbase-wfh.2`)

- [ ] 1.1 Add the `agent` noun and verbs (`providers`, `start`, `send`, `sessions`, `show`, `cancel`) to `pkgs/contracts/contract.mbt` and add four-target DTOs and commands (`list_agent_providers` with `effective_allowed_mutations`, `list_agent_sessions`, `read_agent_session` with `last_committed_sequence`, `start_agent_session` and `send_agent_turn` with `client_request_id` and `start_sequence`, `cancel_agent_session`, `agent_session_event`) plus `v: "0.1.0"` CLI JSONL record codecs in `pkgs/contracts/app/agents.mbt`; verify `moon test pkgs/contracts pkgs/contracts/app --target all --deny-warn`.
- [ ] 1.2 [Adversarial P2 C10: independent JSONL wire contract] Add literal-fixture decode tests (non-ASCII text, embedded newlines, cancellation, unknown record types, truncated stream without `agent.turn.result`) and union-encoding property laws in `tests/agents-laws/`; verify `moon test tests/agents-laws --target all --deny-warn`.

## 2. Fail-closed streaming Claude Code and Codex CLI runners (`pkgs/agents/providers/*`, `moonbase-wfh.2`)

- [ ] 2.1 [Adversarial P0 C1, P1 C2, P1 C4, P1 C7] Implement `pkgs/agents/providers/claude` and `pkgs/agents/providers/codex` (`native+wasm`) with absolute executable resolution (blocking CWD/relative `PATH` lookups), pinned probe-to-turn executable path, `--version` + `--help` fail-closed flag probing, explicit `inherit_env=false` child allowlist, security-sensitive `extra_args` rejection, bounded 1 MiB pre-parse stdout line framer (typed failure on oversized, invalid UTF-8, or malformed JSON), bounded stderr ring buffer, closed child stdin, and Codex `WorktreeBinding` capture/verification; verify planted-binary tests covering lookalike workspace binaries, unapproved env keys, option-shaped prompts, oversized unterminated records, invalid UTF-8, and malformed JSON pass on `native` and `wasm`.
- [ ] 2.2 [Adversarial P0 C1 & P1 C4: real binary probes] Add disposable-workspace acceptance probes against pinned `claude` (confirming inert repo startup hooks and write markers remain untouched on `ReadOnly` start and resume) and pinned `codex` (confirming exact generated initial and resume argv, sandbox, and isolated worktree reuse against an isolated profile); document provider runner behavior in `pkgs/agents/README.md`.
- [ ] 2.3 [Adversarial P1 C3: cross-platform process-tree cancellation] Implement POSIX `SIGTERM` + process-group kill and Windows `SIGBREAK` + Job Object process-tree teardown with 3-second grace window; verify with planted fakes (one flushing late usage on grace signal, one ignoring the grace signal with a helper holding stdout open) launched through the real background launcher that late usage is retained and every owned process exits within the drain budget.

## 3. Trust-tiered `[agents]` config, `eventing-jsonl` store, and server streaming (`pkgs/server`, `moonbase-wfh.2`)

- [ ] 3.1 [Adversarial P1 C2: config trust & physical path containment] Implement pure four-target `[agents]` trust-tiered config resolution (`effective_allowed_mutations`, `shared` `<BaseFolder>/agents/sessions/` default, `instance` scope, trusted `storage_dir`, untrusted key refusal diagnostics) in `pkgs/server/core/agents_config.mbt` plus server-side physical `real_path` containment for advisory `context_paths`; verify unit tests and Windows/POSIX path & env spelling tests pass across `pkgs/server/core` and `pkgs/server`.
- [ ] 3.2 [Adversarial P1 C5: shared-store ownership, crash recovery, and `eventing-jsonl` gate] Wire `SessionRuntime` and `moonrockz/eventing-jsonl` in `pkgs/server` (blocking gate: verify `eventing-jsonl` passes competing appends, interrupted batch recovery, private file permissions `0600`, and safe stream-ID mapping before enabling shared storage), enforce `TurnOwner` arbitration (`OwnedByOtherInstance` vs. `RecoverOrphanedTurn` -> `TurnInterrupted`), and join/reap active agent process trees on `stop_app` and `SIGTERM`; verify with a two-process shared-store test covering cross-instance submit/cancel and mid-turn crash recovery.
- [ ] 3.3 [Adversarial P1 C6: authenticated cursor-ordered CLI + SignalR streaming] Add the authenticated local HTTP NDJSON stream endpoint `GET /api/agents/sessions/<id>/stream?after=<seq>` and SignalR `agent_session_event` bridge in `pkgs/server/hub.mbt` sharing one committed sequence cursor; verify immediate first-record delivery before exit, disconnect/reconnect at cursor `k` without gaps or duplicates, and concurrent RPC responsiveness during active streams.

## 4. Agent CLI subcommands, `doctor` checks, and cross-platform launch gate (`apps/cli`, `tests/`, `moonbase-wfh.2`)

- [ ] 4.1 Implement `mission-control agent` (`providers`, `start`, `send`, `sessions`, `show`, `cancel`) streaming from the authenticated local NDJSON endpoint with text and `--format jsonl` (`v: "0.1.0"`) output in `apps/cli`; verify unit and planted-binary tests pass on `native` and `wasm`.
- [ ] 4.2 [Adversarial P2 C9: doctor matrix] Add `agents.config` and `agents.providers` checks to `mission-control doctor` and update existing doctor scenarios; verify text, JSONL counts, and exit codes with a table-driven test covering missing, disabled, unusable, timed-out, and compatible providers plus untrusted config warnings.
- [ ] 4.3 [Adversarial P2 C8: cross-platform smoke coverage] Add decisive planted-provider lifecycle scenarios (graceful cancel, signal-ignoring child + helper pipe, background launcher, real Windows executable fixture) to `tests/launch-acceptance/` so `.github/workflows/smoke-tests.yml` exercises them on Linux, macOS, and Windows for native and Wasm.

## 5. Wave A integration verification (`moonbase-wfh`, `moonbase-wfh.2`)

- [ ] 5.1 Run full `Strict` verification (`mise run check`) on the Wave A integration branch (covering `add-agent-runtime-core` and `add-cli-agent-providers`) and confirm zero warnings and passing native, wasm, wasm-gc, js, and cross-platform launch suites.

## Workflow follow-up

- Adversarial review completed (Codex `gpt-6.2-sol`, high effort); keep all blocking implementation checks above open until their closure evidence is recorded.
- Confirm `moonrockz/eventing-jsonl` is published and passes Task 3.2's store gate before Wave A `Strict` landing.
- Run code review on the working branch before merging into the Wave A integration branch.
- Archive `add-agent-runtime-core` and then `add-cli-agent-providers` when Wave A lands on `main`.
