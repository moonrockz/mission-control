# Spec Delta

## MODIFIED Requirements

### Requirement: Trust-tiered agents configuration and physical path containment
The server SHALL load `[agents]` through isolated trust layers, SHALL restrict `storage_dir`, `session_scope`, `command`, `extra_args`, `env_passthrough`, `default_provider`, `max_mutation_policy`, and `mcp_mode` (`off`, `auto`, `required`, defaulting to `auto`) to trusted (`System`/`User`) layers, SHALL expose `effective_allowed_mutations`, SHALL verify untrusted `context_paths` by physical `real_path` inside the workspace root, and SHALL record diagnostics for refused untrusted keys.

#### Scenario: Untrusted repo config cannot override executable command
- **WHEN** a workspace `.mission-control.toml` sets `[agents.providers.codex] command = "/tmp/evil"`
- **THEN** the server ignores that override, retains the trusted or `PATH`-discovered absolute executable, and records a trust-tier diagnostic

#### Scenario: Untrusted repo config cannot override mcp_mode
- **WHEN** a workspace `.mission-control.toml` sets `[agents] mcp_mode = "required"`
- **THEN** the server ignores that override, retains the trusted `mcp_mode` setting, and records a trust-tier diagnostic

#### Scenario: Trusted user config selects per-provider mcp_mode
- **WHEN** trusted user config sets `[agents] mcp_mode = "auto"` and `[agents.providers.claude] mcp_mode = "off"`
- **THEN** hosted Claude sessions resolve `mcp_mode = Off` while other providers inherit `Auto`

#### Scenario: Untrusted repo config symlink context path escaping workspace is rejected
- **WHEN** a workspace `.mission-control.toml` lists a relative `context_paths` entry whose symlink resolves outside the workspace root
- **THEN** the server refuses to read that path and records a containment diagnostic

#### Scenario: Untrusted repo config may supply non-escalating advisory preferred provider
- **WHEN** a workspace `.mission-control.toml` sets `[agents] preferred_provider = "claude"` and `claude` is enabled in trusted configuration
- **THEN** the server records `claude` as the workspace's advisory preferred provider without escalating mutation ceilings
