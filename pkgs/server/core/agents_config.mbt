// Pure four-target trust-tiered `[agents]` configuration loader, storage path
// resolver, and effective mutation ceiling calculator.
//
// Reuses the isolated trust-layer discovery passes from `mount_config.mbt`
// (`System` and `User` trusted vs. `Project` and `Local` untrusted) and never
// reads `MISSION_CONTROL__AGENTS__*` environment variables.

///|
/// Durable session storage scope selected in trusted `[agents] session_scope`.
#derive(Eq, Debug)
pub(all) enum AgentSessionScope {
  /// Shared user-level storage under `<BaseFolder>/agents/sessions/`.
  Shared
  /// Per-instance storage under `<BaseFolder>/instances/<instance>/agents/sessions/`.
  Instance
}

///|
pub fn AgentSessionScope::wire_name(self : AgentSessionScope) -> String {
  match self {
    Shared => "shared"
    Instance => "instance"
  }
}

///|
pub fn AgentSessionScope::of_wire_name(raw : String) -> AgentSessionScope? {
  match raw {
    "shared" => Some(Shared)
    "instance" => Some(Instance)
    _ => None
  }
}

///|
/// Severity of a diagnostic emitted while loading `[agents]` configuration.
#derive(Eq, Debug)
pub(all) enum AgentsConfigSeverity {
  Warning
  Error
}

///|
/// A structured warning or validation error attached to an `[agents]` key.
#derive(Eq, Debug)
pub(all) struct AgentsConfigDiagnostic {
  key : String
  origin : @app.ConfigOrigin
  trust : @app.TrustTier
  severity : AgentsConfigSeverity
  message : String
}

///|
/// Trusted per-provider configuration under `[agents.providers.<id>]`.
#derive(Eq, Debug)
pub(all) struct AgentProviderConfig {
  enabled : Bool
  command : String?
  model : String?
  extra_args : ReadOnlyArray[String]
  env_passthrough : ReadOnlyArray[String]
  max_mutation_policy : @app.AgentMutationPolicyDto?
  mcp_mode : @app.AgentMcpMode?
}

///|
pub fn AgentProviderConfig::default() -> AgentProviderConfig {
  {
    enabled: true,
    command: None,
    model: None,
    extra_args: [],
    env_passthrough: [],
    max_mutation_policy: None,
    mcp_mode: None,
  }
}

///|
/// Trusted `[agents]` settings loaded exclusively from `System` and `User` layers.
#derive(Eq, Debug)
pub(all) struct AgentsTrustedConfig {
  storage_dir : FolderPath?
  session_scope : AgentSessionScope
  default_provider : String?
  max_mutation_policy : @app.AgentMutationPolicyDto?
  mcp_mode : @app.AgentMcpMode
  providers : ReadOnlyArray[(String, AgentProviderConfig)]
}

///|
pub fn AgentsTrustedConfig::default() -> AgentsTrustedConfig {
  {
    storage_dir: None,
    session_scope: Shared,
    default_provider: None,
    max_mutation_policy: None,
    mcp_mode: @app.AgentMcpMode::default(),
    providers: [],
  }
}

///|
/// Looks up trusted per-provider configuration, defaulting to enabled with no overrides.
pub fn AgentsTrustedConfig::provider(
  self : AgentsTrustedConfig,
  provider_id : String,
) -> AgentProviderConfig {
  for entry in self.providers {
    if entry.0 == provider_id {
      return entry.1
    }
  }
  AgentProviderConfig::default()
}

///|
/// Resolves the effective trusted `AgentMcpMode` for `provider_id`, preferring
/// a per-provider trusted override over the global trusted `[agents] mcp_mode`.
pub fn AgentsTrustedConfig::effective_mcp_mode(
  self : AgentsTrustedConfig,
  provider_id : String,
) -> @app.AgentMcpMode {
  self.provider(provider_id).mcp_mode.unwrap_or(self.mcp_mode)
}

///|
/// Advisory `[agents]` settings that may originate from `Project` / `Local`
/// workspace files without escalating privileges or selecting host binaries.
#derive(Eq, Debug)
pub(all) struct AgentsAdvisoryConfig {
  preferred_provider : String?
  context_paths : ReadOnlyArray[@app.TreePath]
}

///|
pub fn AgentsAdvisoryConfig::empty() -> AgentsAdvisoryConfig {
  { preferred_provider: None, context_paths: [], }
}

///|
/// Complete result of loading `[agents]` across isolated trust layers.
#derive(Eq, Debug)
pub(all) struct AgentsConfigResult {
  trusted : AgentsTrustedConfig
  advisory : AgentsAdvisoryConfig
  diagnostics : ReadOnlyArray[AgentsConfigDiagnostic]
  problems : ReadOnlyArray[@app.SourceProblem]
}

///|
pub fn AgentsConfigResult::warnings(
  self : AgentsConfigResult,
) -> ReadOnlyArray[AgentsConfigDiagnostic] {
  ReadOnlyArray::from_array(
    self.diagnostics.iter().filter(d => d.severity == Warning).collect(),
  )
}

///|
pub fn AgentsConfigResult::errors(
  self : AgentsConfigResult,
) -> ReadOnlyArray[AgentsConfigDiagnostic] {
  ReadOnlyArray::from_array(
    self.diagnostics.iter().filter(d => d.severity == Error).collect(),
  )
}

///|
pub fn AgentsConfigResult::has_errors(self : AgentsConfigResult) -> Bool {
  self.diagnostics.iter().any(d => d.severity == Error) ||
  !self.problems.is_empty()
}

///|
pub fn AgentsConfigResult::has_warnings(self : AgentsConfigResult) -> Bool {
  self.diagnostics.iter().any(d => d.severity == Warning)
}

///|
/// Returns the workspace's effective preferred provider only when it is enabled
/// in trusted configuration; falls back to trusted `default_provider`.
pub fn AgentsConfigResult::effective_preferred_provider(
  self : AgentsConfigResult,
) -> String? {
  match self.advisory.preferred_provider {
    Some(id) if self.trusted.provider(id).enabled => Some(id)
    _ =>
      match self.trusted.default_provider {
        Some(id) if self.trusted.provider(id).enabled => Some(id)
        _ => None
      }
  }
}

///|
/// Pure storage directory resolution for agent session streams.
///
/// Precedence:
/// 1. Trusted explicit `agents.storage_dir`
/// 2. `<BaseFolder>/instances/<instance>/agents/sessions/` when `session_scope == Instance`
/// 3. `<BaseFolder>/agents/sessions/` when `session_scope == Shared` (default)
pub fn resolve_agent_sessions_dir(
  config : AgentsConfigResult,
  instance : InstanceFolder,
) -> FolderPath {
  match config.trusted.storage_dir {
    Some(explicit) => explicit
    None =>
      match config.trusted.session_scope {
        Instance => instance.folder.join(["agents", "sessions"])
        Shared => instance.base.folder.join(["agents", "sessions"])
      }
  }
}

///|
fn mutation_policy_rank(policy : @app.AgentMutationPolicyDto) -> Int32 {
  match policy {
    ReadOnly => 0
    IsolatedWorktree => 1
    WorkspaceWrite => 2
  }
}

///|
fn parse_mutation_policy(raw : String) -> @app.AgentMutationPolicyDto? {
  match raw {
    "read-only" | "ReadOnly" => Some(ReadOnly)
    "isolated-worktree" | "IsolatedWorktree" => Some(IsolatedWorktree)
    "workspace-write" | "WorkspaceWrite" => Some(WorkspaceWrite)
    _ => None
  }
}

///|
/// Computes `effective_allowed_mutations` by intersecting a provider's verified
/// capabilities with the effective trusted `max_mutation_policy` ceiling.
pub fn effective_allowed_mutations(
  provider_supported : ReadOnlyArray[@app.AgentMutationPolicyDto],
  global_ceiling : @app.AgentMutationPolicyDto?,
  provider_ceiling : @app.AgentMutationPolicyDto?,
) -> ReadOnlyArray[@app.AgentMutationPolicyDto] {
  let max_rank = match (global_ceiling, provider_ceiling) {
    (None, None) => 2
    (Some(g), None) => mutation_policy_rank(g)
    (None, Some(p)) => mutation_policy_rank(p)
    (Some(g), Some(p)) => {
      let gr = mutation_policy_rank(g)
      let pr = mutation_policy_rank(p)
      if gr < pr {
        gr
      } else {
        pr
      }
    }
  }
  let out : Array[@app.AgentMutationPolicyDto] = []
  for policy in provider_supported {
    if mutation_policy_rank(policy) <= max_rank && !out.contains(policy) {
      out.push(policy)
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Verifies that a resolved physical target path stays contained within a
/// resolved physical workspace root (respecting platform case rules).
pub fn is_physical_path_within_root(
  workspace_real_root : FolderPath,
  target_real_path : FolderPath,
) -> Bool {
  workspace_real_root.contains(target_real_path)
}

///|
priv struct ParsedProviderId(String)

///|
fn ParsedProviderId::parse(raw : String) -> ParsedProviderId? {
  let len = raw.length()
  if len == 0 || len > 64 {
    return None
  }
  let mut idx = 0
  for ch in raw {
    let ok = if idx == 0 {
      (ch >= 'a' && ch <= 'z') || (ch >= '0' && ch <= '9')
    } else {
      (ch >= 'a' && ch <= 'z') ||
      (ch >= '0' && ch <= '9') ||
      ch == '-' ||
      ch == '_'
    }
    if !ok {
      return None
    }
    idx += 1
  }
  Some(ParsedProviderId(raw))
}

///|
priv struct ParsedEnvVarName(String)

///|
fn ParsedEnvVarName::parse(raw : String) -> ParsedEnvVarName? {
  if raw.is_empty() {
    return None
  }
  let upper = raw.to_upper()
  if upper.has_prefix("MISSION_CONTROL_") {
    return None
  }
  let mut first = true
  for ch in raw {
    let ok = if first {
      (ch >= 'A' && ch <= 'Z') || (ch >= 'a' && ch <= 'z') || ch == '_'
    } else {
      (ch >= 'A' && ch <= 'Z') ||
      (ch >= 'a' && ch <= 'z') ||
      (ch >= '0' && ch <= '9') ||
      ch == '_'
    }
    if !ok {
      return None
    }
    first = false
  }
  Some(ParsedEnvVarName(raw))
}

///|
fn forbidden_extra_arg_reason(args : Array[String]) -> String? {
  for arg in args {
    let lower = arg.to_lower()
    if lower == "--" {
      return Some("extra_args cannot contain '--' option terminator")
    }
    let flag_name = match lower.find("=") {
      Some(eq_idx) => lower[:eq_idx].to_owned()
      None => lower
    }
    let blocked_short_attached = !arg.has_prefix("--") &&
      arg.length() > 2 &&
      (
        arg.has_prefix("-s") ||
        arg.has_prefix("-C") ||
        arg.has_prefix("-c") ||
        arg.has_prefix("-p") ||
        arg.has_prefix("-a") ||
        arg.has_prefix("-w") ||
        arg.has_prefix("-r")
      )
    if blocked_short_attached {
      return Some(
        "extra_args cannot override security, working-dir, or wire-format short flag '\{arg}'",
      )
    }
    let blocked = flag_name == "--permission-mode" ||
      flag_name.has_prefix("--dangerously-") ||
      flag_name == "--allow-dangerously-skip-permissions" ||
      flag_name == "--full-auto" ||
      flag_name == "--yolo" ||
      flag_name == "--ask-for-approval" ||
      flag_name == "-a" ||
      flag_name == "--add-dir" ||
      flag_name == "--sandbox" ||
      flag_name == "-s" ||
      flag_name == "--output-format" ||
      flag_name == "--tools" ||
      flag_name == "--allowedtools" ||
      flag_name == "--allowed-tools" ||
      flag_name == "--disallowedtools" ||
      flag_name == "--disallowed-tools" ||
      flag_name == "--restricted" ||
      flag_name == "--strict-mcp-config" ||
      flag_name == "--mcp-config" ||
      flag_name == "--disable-slash-commands" ||
      flag_name == "--settings" ||
      flag_name == "--setting-sources" ||
      flag_name == "--ignore-rules" ||
      flag_name == "--skip-git-repo-check" ||
      flag_name == "--worktree" ||
      flag_name == "-w" ||
      flag_name == "--cd" ||
      arg == "-C" ||
      arg.has_prefix("-C=") ||
      flag_name == "-c" ||
      flag_name == "--config" ||
      flag_name == "--output-schema" ||
      flag_name == "--json-schema" ||
      flag_name == "--resume" ||
      flag_name == "-r" ||
      flag_name == "--json" ||
      flag_name == "--include-partial-messages" ||
      flag_name == "--verbose" ||
      flag_name == "--print" ||
      flag_name == "-p"
    if blocked {
      return Some(
        "extra_args cannot override security, config, or wire-format flag '\{arg}'",
      )
    }
  }
  None
}

///|
fn trust_tier_label(tier : @app.TrustTier) -> String {
  match tier {
    SystemMount => "System"
    UserMount => "User"
    ProjectMount => "Project"
    LocalMount => "Local"
  }
}

///|
fn is_trusted_tier(tier : @app.TrustTier) -> Bool {
  match tier {
    SystemMount | UserMount => true
    ProjectMount | LocalMount => false
  }
}

///|
priv struct AgentsConfigAcc {
  mut storage_dir : FolderPath?
  mut session_scope : AgentSessionScope
  mut default_provider : String?
  mut max_mutation_policy : @app.AgentMutationPolicyDto?
  mut mcp_mode : @app.AgentMcpMode
  providers : Map[String, AgentProviderConfig]
  mut preferred_provider : String?
  context_paths : Array[@app.TreePath]
}

///|
fn AgentsConfigAcc::new() -> AgentsConfigAcc {
  {
    storage_dir: None,
    session_scope: Shared,
    default_provider: None,
    max_mutation_policy: None,
    mcp_mode: @app.AgentMcpMode::default(),
    providers: Map([]),
    preferred_provider: None,
    context_paths: [],
  }
}

///|
fn AgentsConfigAcc::to_trusted(self : AgentsConfigAcc) -> AgentsTrustedConfig {
  let keys = self.providers.keys().collect()
  keys.sort()
  let entries : Array[(String, AgentProviderConfig)] = []
  for key in keys {
    if self.providers.get(key) is Some(cfg) {
      entries.push((key, cfg))
    }
  }
  {
    storage_dir: self.storage_dir,
    session_scope: self.session_scope,
    default_provider: self.default_provider,
    max_mutation_policy: self.max_mutation_policy,
    mcp_mode: self.mcp_mode,
    providers: ReadOnlyArray::from_array(entries),
  }
}

///|
fn AgentsConfigAcc::to_advisory(self : AgentsConfigAcc) -> AgentsAdvisoryConfig {
  {
    preferred_provider: self.preferred_provider,
    context_paths: ReadOnlyArray::from_array(self.context_paths),
  }
}

///|
fn parse_string_array(
  value : Json,
  key : String,
  origin : @app.ConfigOrigin,
  tier : @app.TrustTier,
  severity : AgentsConfigSeverity,
  diagnostics : Array[AgentsConfigDiagnostic],
) -> Array[String]? {
  guard value is Array(items) else {
    diagnostics.push({
      key,
      origin,
      trust: tier,
      severity,
      message: "`\{key}` must be a list of strings.",
    })
    return None
  }
  let out : Array[String] = []
  for item in items {
    match item {
      String(s) => out.push(s)
      _ => {
        diagnostics.push({
          key,
          origin,
          trust: tier,
          severity,
          message: "`\{key}` must contain only strings.",
        })
        return None
      }
    }
  }
  Some(out)
}

///|
fn extract_file_agents(
  raw_path : String,
  cfg : @config.Config,
  role : @config.FileRole,
  platform : Platform,
  acc : AgentsConfigAcc,
  problems : Array[@app.SourceProblem],
  diagnostics : Array[AgentsConfigDiagnostic],
) -> Unit {
  let origin = display_origin_of(raw_path, platform)
  let tier = trust_tier_of_file_role(role)
  let trusted = is_trusted_tier(tier)
  let maybe_json : Result[Json?, @config.ConfigError] = Ok(
    config_table_json(cfg, "agents"),
  ) catch {
    err => Err(err)
  }
  let agents_json = match maybe_json {
    Ok(None) => return
    Ok(Some(json)) => json
    Err(err) => {
      problems.push(
        @app.SourceProblem::ConfigParseFailed(origin~, reason=err.message()),
      )
      return
    }
  }
  guard agents_json is Object(fields) else {
    diagnostics.push({
      key: "agents",
      origin,
      trust: tier,
      severity: if trusted {
        Error
      } else {
        Warning
      },
      message: "`agents` must be a table.",
    })
    return
  }
  let keys = fields.keys().collect()
  keys.sort()
  for key in keys {
    guard fields.get(key) is Some(val) else { continue }
    let full_key = "agents.\{key}"
    match key {
      "storage_dir" =>
        if !trusted {
          diagnostics.push({
            key: full_key,
            origin,
            trust: tier,
            severity: Warning,
            message: "`\{full_key}` is refused in untrusted \{trust_tier_label(tier)} configuration.",
          })
        } else {
          match val {
            String(raw_dir) => {
              let fp : FolderPath? = Some(
                FolderPath::FolderPath(raw_dir, platform),
              ) catch {
                _ => None
              }
              match fp {
                Some(dir) => acc.storage_dir = Some(dir)
                None =>
                  diagnostics.push({
                    key: full_key,
                    origin,
                    trust: tier,
                    severity: Error,
                    message: "`\{full_key}` must be an absolute folder path.",
                  })
              }
            }
            _ =>
              diagnostics.push({
                key: full_key,
                origin,
                trust: tier,
                severity: Error,
                message: "`\{full_key}` must be a string path.",
              })
          }
        }
      "session_scope" =>
        if !trusted {
          diagnostics.push({
            key: full_key,
            origin,
            trust: tier,
            severity: Warning,
            message: "`\{full_key}` is refused in untrusted \{trust_tier_label(tier)} configuration.",
          })
        } else {
          match val {
            String(raw_scope) =>
              match AgentSessionScope::of_wire_name(raw_scope) {
                Some(scope) => acc.session_scope = scope
                None =>
                  diagnostics.push({
                    key: full_key,
                    origin,
                    trust: tier,
                    severity: Error,
                    message: "`\{full_key}` must be 'shared' or 'instance'.",
                  })
              }
            _ =>
              diagnostics.push({
                key: full_key,
                origin,
                trust: tier,
                severity: Error,
                message: "`\{full_key}` must be 'shared' or 'instance'.",
              })
          }
        }
      "default_provider" =>
        if !trusted {
          diagnostics.push({
            key: full_key,
            origin,
            trust: tier,
            severity: Warning,
            message: "`\{full_key}` is refused in untrusted \{trust_tier_label(tier)} configuration.",
          })
        } else {
          match val {
            String(raw_id) =>
              match ParsedProviderId::parse(raw_id) {
                Some(ParsedProviderId(id)) => acc.default_provider = Some(id)
                None =>
                  diagnostics.push({
                    key: full_key,
                    origin,
                    trust: tier,
                    severity: Error,
                    message: "`\{full_key}` must be a valid lower-case provider identifier.",
                  })
              }
            _ =>
              diagnostics.push({
                key: full_key,
                origin,
                trust: tier,
                severity: Error,
                message: "`\{full_key}` must be a valid lower-case provider identifier.",
              })
          }
        }
      "max_mutation_policy" =>
        if !trusted {
          diagnostics.push({
            key: full_key,
            origin,
            trust: tier,
            severity: Warning,
            message: "`\{full_key}` is refused in untrusted \{trust_tier_label(tier)} configuration.",
          })
        } else {
          match val {
            String(raw_policy) =>
              match parse_mutation_policy(raw_policy) {
                Some(policy) => acc.max_mutation_policy = Some(policy)
                None =>
                  diagnostics.push({
                    key: full_key,
                    origin,
                    trust: tier,
                    severity: Error,
                    message: "`\{full_key}` must be read-only, isolated-worktree, or workspace-write.",
                  })
              }
            _ =>
              diagnostics.push({
                key: full_key,
                origin,
                trust: tier,
                severity: Error,
                message: "`\{full_key}` must be read-only, isolated-worktree, or workspace-write.",
              })
          }
        }
      "mcp_mode" =>
        if !trusted {
          diagnostics.push({
            key: full_key,
            origin,
            trust: tier,
            severity: Warning,
            message: "`\{full_key}` is refused in untrusted \{trust_tier_label(tier)} configuration.",
          })
        } else {
          match val {
            String(raw_mode) =>
              match @app.AgentMcpMode::of_wire_name(raw_mode) {
                Some(mode) => acc.mcp_mode = mode
                None =>
                  diagnostics.push({
                    key: full_key,
                    origin,
                    trust: tier,
                    severity: Error,
                    message: "`\{full_key}` must be 'off', 'auto', or 'required'.",
                  })
              }
            _ =>
              diagnostics.push({
                key: full_key,
                origin,
                trust: tier,
                severity: Error,
                message: "`\{full_key}` must be 'off', 'auto', or 'required'.",
              })
          }
        }
      "preferred_provider" =>
        match val {
          String(raw_id) =>
            match ParsedProviderId::parse(raw_id) {
              Some(ParsedProviderId(id)) => acc.preferred_provider = Some(id)
              None =>
                diagnostics.push({
                  key: full_key,
                  origin,
                  trust: tier,
                  severity: if trusted {
                    Error
                  } else {
                    Warning
                  },
                  message: "`\{full_key}` must be a valid lower-case provider identifier.",
                })
            }
          _ =>
            diagnostics.push({
              key: full_key,
              origin,
              trust: tier,
              severity: if trusted {
                Error
              } else {
                Warning
              },
              message: "`\{full_key}` must be a valid lower-case provider identifier.",
            })
        }
      "context_paths" => {
        let severity : AgentsConfigSeverity = if trusted {
          Error
        } else {
          Warning
        }
        if parse_string_array(
            val, full_key, origin, tier, severity, diagnostics,
          )
          is Some(raw_paths) {
          let next : Array[@app.TreePath] = []
          for raw in raw_paths {
            let parsed : @app.TreePath? = Some(@app.TreePath::TreePath(raw)) catch {
              _ => None
            }
            match parsed {
              Some(tp) => if !next.contains(tp) { next.push(tp) }
              None =>
                diagnostics.push({
                  key: full_key,
                  origin,
                  trust: tier,
                  severity,
                  message: "`\{full_key}` rejected non-relative or unsafe path '\{raw}'.",
                })
            }
          }
          acc.context_paths.clear()
          for tp in next {
            acc.context_paths.push(tp)
          }
        }
      }
      "providers" =>
        if !trusted {
          match val {
            Object(provs) => {
              let pkeys = provs.keys().collect()
              pkeys.sort()
              if pkeys.is_empty() {
                diagnostics.push({
                  key: full_key,
                  origin,
                  trust: tier,
                  severity: Warning,
                  message: "`\{full_key}` is refused in untrusted \{trust_tier_label(tier)} configuration.",
                })
              } else {
                for pid in pkeys {
                  match provs.get(pid) {
                    Some(Object(pfields)) => {
                      let pfkeys = pfields.keys().collect()
                      pfkeys.sort()
                      if pfkeys.is_empty() {
                        diagnostics.push({
                          key: "agents.providers.\{pid}",
                          origin,
                          trust: tier,
                          severity: Warning,
                          message: "`agents.providers.\{pid}` is refused in untrusted \{trust_tier_label(tier)} configuration.",
                        })
                      } else {
                        for pfk in pfkeys {
                          let k = "agents.providers.\{pid}.\{pfk}"
                          diagnostics.push({
                            key: k,
                            origin,
                            trust: tier,
                            severity: Warning,
                            message: "`\{k}` is refused in untrusted \{trust_tier_label(tier)} configuration.",
                          })
                        }
                      }
                    }
                    _ =>
                      diagnostics.push({
                        key: "agents.providers.\{pid}",
                        origin,
                        trust: tier,
                        severity: Warning,
                        message: "`agents.providers.\{pid}` is refused in untrusted \{trust_tier_label(tier)} configuration.",
                      })
                  }
                }
              }
            }
            _ =>
              diagnostics.push({
                key: full_key,
                origin,
                trust: tier,
                severity: Warning,
                message: "`\{full_key}` is refused in untrusted \{trust_tier_label(tier)} configuration.",
              })
          }
        } else {
          extract_trusted_providers(val, origin, tier, acc, diagnostics)
        }
      _ =>
        diagnostics.push({
          key: full_key,
          origin,
          trust: tier,
          severity: Warning,
          message: "`\{full_key}` is not a recognized agents setting.",
        })
    }
  }
}

///|
fn extract_trusted_providers(
  val : Json,
  origin : @app.ConfigOrigin,
  tier : @app.TrustTier,
  acc : AgentsConfigAcc,
  diagnostics : Array[AgentsConfigDiagnostic],
) -> Unit {
  guard val is Object(provs) else {
    diagnostics.push({
      key: "agents.providers",
      origin,
      trust: tier,
      severity: Error,
      message: "`agents.providers` must be a table of provider settings.",
    })
    return
  }
  let pids = provs.keys().collect()
  pids.sort()
  for pid in pids {
    guard provs.get(pid) is Some(entry) else { continue }
    let prefix = "agents.providers.\{pid}"
    guard ParsedProviderId::parse(pid) is Some(ParsedProviderId(parsed_pid)) else {
      diagnostics.push({
        key: prefix,
        origin,
        trust: tier,
        severity: Error,
        message: "`\{prefix}` is not a valid provider identifier.",
      })
      continue
    }
    let pid = parsed_pid
    guard entry is Object(pfields) else {
      diagnostics.push({
        key: prefix,
        origin,
        trust: tier,
        severity: Error,
        message: "`\{prefix}` must be a table.",
      })
      continue
    }
    let prev = acc.providers.get(pid).unwrap_or(AgentProviderConfig::default())
    let mut enabled = prev.enabled
    let mut command = prev.command
    let mut model = prev.model
    let mut extra_args = prev.extra_args
    let mut env_passthrough = prev.env_passthrough
    let mut max_mutation_policy = prev.max_mutation_policy
    let mut mcp_mode = prev.mcp_mode
    let pfkeys = pfields.keys().collect()
    pfkeys.sort()
    for pfk in pfkeys {
      guard pfields.get(pfk) is Some(pval) else { continue }
      let k = "\{prefix}.\{pfk}"
      match pfk {
        "enabled" =>
          match pval {
            True => enabled = true
            False => enabled = false
            _ =>
              diagnostics.push({
                key: k,
                origin,
                trust: tier,
                severity: Error,
                message: "`\{k}` must be a boolean.",
              })
          }
        "command" =>
          match pval {
            String(raw_cmd) if !raw_cmd.trim().is_empty() =>
              command = Some(raw_cmd.trim().to_owned())
            _ =>
              diagnostics.push({
                key: k,
                origin,
                trust: tier,
                severity: Error,
                message: "`\{k}` must be a non-empty string.",
              })
          }
        "model" =>
          match pval {
            String(raw_model) if !raw_model.trim().is_empty() =>
              model = Some(raw_model.trim().to_owned())
            _ =>
              diagnostics.push({
                key: k,
                origin,
                trust: tier,
                severity: Error,
                message: "`\{k}` must be a non-empty string.",
              })
          }
        "extra_args" =>
          if parse_string_array(pval, k, origin, tier, Error, diagnostics)
            is Some(args) {
            match forbidden_extra_arg_reason(args) {
              Some(reason) =>
                diagnostics.push({
                  key: k,
                  origin,
                  trust: tier,
                  severity: Error,
                  message: "`\{k}` rejected: \{reason}.",
                })
              None => extra_args = ReadOnlyArray::from_array(args)
            }
          }
        "env_passthrough" =>
          if parse_string_array(pval, k, origin, tier, Error, diagnostics)
            is Some(names) {
            let parsed_names : Array[String] = []
            let mut valid = true
            for name in names {
              match ParsedEnvVarName::parse(name) {
                Some(ParsedEnvVarName(ok_name)) => parsed_names.push(ok_name)
                None => {
                  valid = false
                  diagnostics.push({
                    key: k,
                    origin,
                    trust: tier,
                    severity: Error,
                    message: "`\{k}` rejected disallowed or invalid environment variable name '\{name}'.",
                  })
                }
              }
            }
            if valid {
              env_passthrough = ReadOnlyArray::from_array(parsed_names)
            }
          }
        "max_mutation_policy" =>
          match pval {
            String(raw_policy) =>
              match parse_mutation_policy(raw_policy) {
                Some(policy) => max_mutation_policy = Some(policy)
                None =>
                  diagnostics.push({
                    key: k,
                    origin,
                    trust: tier,
                    severity: Error,
                    message: "`\{k}` must be read-only, isolated-worktree, or workspace-write.",
                  })
              }
            _ =>
              diagnostics.push({
                key: k,
                origin,
                trust: tier,
                severity: Error,
                message: "`\{k}` must be read-only, isolated-worktree, or workspace-write.",
              })
          }
        "mcp_mode" =>
          match pval {
            String(raw_mode) =>
              match @app.AgentMcpMode::of_wire_name(raw_mode) {
                Some(mode) => mcp_mode = Some(mode)
                None =>
                  diagnostics.push({
                    key: k,
                    origin,
                    trust: tier,
                    severity: Error,
                    message: "`\{k}` must be 'off', 'auto', or 'required'.",
                  })
              }
            _ =>
              diagnostics.push({
                key: k,
                origin,
                trust: tier,
                severity: Error,
                message: "`\{k}` must be 'off', 'auto', or 'required'.",
              })
          }
        _ =>
          diagnostics.push({
            key: k,
            origin,
            trust: tier,
            severity: Warning,
            message: "`\{k}` is not a recognized provider setting.",
          })
      }
    }
    acc.providers[pid] = {
      enabled,
      command,
      model,
      extra_args,
      env_passthrough,
      max_mutation_policy,
      mcp_mode,
    }
  }
}

///|
fn extract_agents_pass_reports(
  output : PassLoadOutput,
  platform : Platform,
  skip_paths : Map[String, Bool]?,
  record_paths : Map[String, Bool]?,
  acc : AgentsConfigAcc,
  problems : Array[@app.SourceProblem],
  diagnostics : Array[AgentsConfigDiagnostic],
) -> Unit {
  for report in output.reports {
    guard report.status == Loaded &&
      report.kind is File(role) &&
      report.path is Some(raw_path) else {
      continue
    }
    if skip_paths is Some(skipped) && skipped.contains(raw_path) {
      continue
    }
    if record_paths is Some(recorded) {
      recorded[raw_path] = true
    }
    guard output.raw_files.get(raw_path) is Some(text) else { continue }
    let parsed : Result[@config.Config, @config.ConfigError] = Ok(
      parse_single_file_config(raw_path, text, role),
    ) catch {
      err => Err(err)
    }
    match parsed {
      Err(err) =>
        problems.push(
          @app.SourceProblem::ConfigParseFailed(
            origin=display_origin_of(raw_path, platform),
            reason=err.message(),
          ),
        )
      Ok(cfg) =>
        extract_file_agents(
          raw_path, cfg, role, platform, acc, problems, diagnostics,
        )
    }
  }
}

///|
/// Pure four-target inquiry that loads `[agents]` configuration across isolated
/// `System`, `User`, and workspace (`Project`/`Local`) layers.
///
/// Untrusted layers can never set `storage_dir`, `session_scope`,
/// `default_provider`, `max_mutation_policy`, or `providers.*`.
pub fn load_agents_config(
  workspace_root : FolderPath?,
  host_env : HostEnv,
) -> Inquiry[AgentsConfigResult] {
  let problems : Array[@app.SourceProblem] = []
  let diagnostics : Array[AgentsConfigDiagnostic] = []
  let trusted_paths : Map[String, Bool] = Map([])
  let acc = AgentsConfigAcc::new()
  let reported_io : Map[String, Bool] = Map([])
  // Pass 1: System config (`SystemMount`)
  drive_config_pass(
    system_mount_builder(host_env),
    "system-config",
    host_env.platform,
    @config.FileTree::new(),
    Map([]),
    problems,
    reported_io,
    8,
  ).then(sys_out => {
    extract_agents_pass_reports(
      sys_out,
      host_env.platform,
      None,
      Some(trusted_paths),
      acc,
      problems,
      diagnostics,
    )
    // Pass 2: User config (`UserMount`)
    drive_config_pass(
      user_mount_builder(host_env),
      "user-config",
      host_env.platform,
      @config.FileTree::new(),
      Map([]),
      problems,
      reported_io,
      8,
    ).then(user_out => {
      extract_agents_pass_reports(
        user_out,
        host_env.platform,
        None,
        Some(trusted_paths),
        acc,
        problems,
        diagnostics,
      )
      // Pass 3: Workspace config (`ProjectMount` / `LocalMount`), isolated from trusted files.
      let ws_step : Inquiry[Unit] = match workspace_root {
        None => Done(())
        Some(root) =>
          drive_config_pass(
            workspace_mount_builder(host_env, root),
            root.to_string(),
            host_env.platform,
            @config.FileTree::new(),
            Map([]),
            problems,
            reported_io,
            8,
          ).map(ws_out => {
            extract_agents_pass_reports(
              ws_out,
              host_env.platform,
              Some(trusted_paths),
              None,
              acc,
              problems,
              diagnostics,
            )
          })
      }
      ws_step.map(_ => {
        trusted: acc.to_trusted(),
        advisory: acc.to_advisory(),
        diagnostics: ReadOnlyArray::from_array(diagnostics),
        problems: ReadOnlyArray::from_array(problems),
      })
    })
  })
}

///|
pub extend AgentSessionScope with Eq::{not_equal, equal}

///|
pub extend AgentSessionScope with @debug.Debug::{to_repr}

///|
pub extend AgentsConfigSeverity with Eq::{not_equal, equal}

///|
pub extend AgentsConfigSeverity with @debug.Debug::{to_repr}

///|
pub extend AgentsConfigDiagnostic with Eq::{not_equal, equal}

///|
pub extend AgentsConfigDiagnostic with @debug.Debug::{to_repr}

///|
pub extend AgentProviderConfig with Eq::{not_equal, equal}

///|
pub extend AgentProviderConfig with @debug.Debug::{to_repr}

///|
pub extend AgentsTrustedConfig with Eq::{not_equal, equal}

///|
pub extend AgentsTrustedConfig with @debug.Debug::{to_repr}

///|
pub extend AgentsAdvisoryConfig with Eq::{not_equal, equal}

///|
pub extend AgentsAdvisoryConfig with @debug.Debug::{to_repr}

///|
pub extend AgentsConfigResult with Eq::{not_equal, equal}

///|
pub extend AgentsConfigResult with @debug.Debug::{to_repr}
