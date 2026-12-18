// Server-side AI agent session hosting: trust-tiered `[agents]` config loading,
// physical `real_path` containment for advisory `context_paths`, built-in
// `claude` / `codex` CLI provider probing, durable `eventing-jsonl` persistence,
// cross-instance `TurnOwner` arbitration and crash recovery, live SignalR
// `agent_session_event` fan-out, and cursor-ordered HTTP NDJSON streaming.

///|
fn agent_host_platform(platform : @core.Platform) -> @agent_common.HostPlatform {
  match platform {
    Linux => Linux
    MacOs => MacOs
    Windows => Windows
  }
}

///|
fn agent_env_map(host_env : @core.HostEnv) -> Map[String, String] {
  let out : Map[String, String] = Map([])
  for pair in host_env.env_vars {
    out[pair.0] = pair.1
  }
  out
}

///|
fn mutation_policy_to_dto(
  policy : @agents_core.MutationPolicy,
) -> @app.AgentMutationPolicyDto {
  match policy {
    ReadOnly => ReadOnly
    WorkspaceWrite => WorkspaceWrite
    IsolatedWorktree => IsolatedWorktree
  }
}

///|
fn mutation_policy_from_dto(
  policy : @app.AgentMutationPolicyDto,
) -> @agents_core.MutationPolicy {
  match policy {
    ReadOnly => ReadOnly
    WorkspaceWrite => WorkspaceWrite
    IsolatedWorktree => IsolatedWorktree
  }
}

///|
fn tool_status_to_dto(
  s : @agents_core.ToolActivityStatus,
) -> @app.AgentToolActivityStatusDto {
  match s {
    Started => Started
    Invoked => Invoked
    InProgress => InProgress
    Updated => Updated
    Completed => Completed
    Failed => Failed
  }
}

///|
fn usage_note_to_dto(note : @agents_core.UsageNote) -> @app.AgentUsageNoteDto {
  match note {
    BaselineReset => BaselineReset
    DecimalPrecisionExceeded => DecimalPrecisionExceeded
    ProviderNote(message) => ProviderNote(message~)
  }
}

///|
fn usage_to_dto(u : @agents_core.Usage) -> @app.AgentUsageDto {
  {
    input_tokens: u.input_tokens(),
    cached_input_tokens: u.cached_input_tokens(),
    output_tokens: u.output_tokens(),
    cost_usd: u.cost_usd(),
    note: u.note().map(usage_note_to_dto),
  }
}

///|
fn session_status_to_dto(
  s : @agents_core.SessionStatus,
) -> @app.AgentSessionStatusDto {
  match s {
    Uninitialized => Uninitialized
    Ready => Ready
    Running => Running
    Cancelling => Cancelling
    Failed => Failed
    Closed => Closed
  }
}

///|
fn projected_turn_status_to_dto(
  s : @agents_core.ProjectedTurnStatus,
) -> @app.AgentProjectedTurnStatusDto {
  match s {
    Active => Active
    Cancelling => Cancelling
    Completed => Completed
    Failed(reason) => Failed(reason~)
    Cancelled => Cancelled
    Interrupted(reason) => Interrupted(reason~)
  }
}

///|
fn workspace_id_of_target(target : @agents_core.SubjectRef?) -> String {
  match target {
    Some(Workspace(workspace_id~))
    | Some(DocumentPath(workspace_id~, ..))
    | Some(ResourceId(workspace_id~, ..))
    | Some(PartRange(workspace_id~, ..))
    | Some(FindingRef(workspace_id~, ..))
    | Some(DictionaryTarget(workspace_id~, ..))
    | Some(RulePackTarget(workspace_id~, ..)) => workspace_id
    None => ""
  }
}

///|
fn provenance_to_dto(
  prov : @agents_core.SessionProvenance,
) -> @app.AgentSessionProvenanceDto {
  let context_preparation : @app.AgentContextPreparationDto = match
    prov.context_preparation() {
    FreshContext(proof_ref~) => FreshContext(proof_ref=proof_ref.as_string())
    InheritedContext(parent_session~) =>
      InheritedContext(parent_session=parent_session.map(s => s.as_string()))
    UnknownContext => UnknownContext
  }
  {
    model_id: prov.model().map(m => m.id().as_string()),
    context_preparation,
    supervisor: prov.supervisor(),
  }
}

///|
fn summary_view_to_dto(
  view : @agents_core.SessionSummaryView,
) -> @app.AgentSessionSummaryDto {
  {
    session_id: match view.session_id() {
      Some(id) => id.as_string()
      None => ""
    },
    provider_id: match view.provider_id() {
      Some(id) => id.as_string()
      None => ""
    },
    status: session_status_to_dto(view.status()),
    mutation_policy: mutation_policy_to_dto(view.mutation_policy()),
    action_id: view.action_id().as_string(),
    workspace_id: workspace_id_of_target(view.target()),
    turn_count: view.turn_count(),
    target_label: match view.target_label() {
      Some(label) => Some(label.as_string())
      None =>
        match view.target() {
          None | Some(Workspace(..)) => None
          Some(DocumentPath(path~, ..))
          | Some(PartRange(path~, ..))
          | Some(RulePackTarget(pack_path=path, ..)) =>
            Some(path.split("/").last().unwrap_or(path[:]).to_owned())
          Some(ResourceId(resource_id~, ..)) => Some(resource_id)
          Some(FindingRef(rule_id~, ..)) => Some(rule_id)
          Some(DictionaryTarget(graph_id~, ..)) => graph_id
        }
    },
    provenance: view.provenance().map(provenance_to_dto),
    active_turn_id: view.active_turn_id().map(t => t.as_string()),
    external_handle: view.external_handle().map(h => h.as_string()),
    total_usage: usage_to_dto(view.total_usage()),
    last_committed_sequence: view.last_committed_sequence(),
  }
}

///|
fn projected_turn_to_dto(
  turn : @agents_core.ProjectedTurn,
) -> @app.AgentTurnViewDto {
  let activities : Array[@app.AgentToolActivityDto] = []
  for a in turn.tool_activities() {
    activities.push({
      name: a.name(),
      status: tool_status_to_dto(a.status()),
      detail: a.detail(),
    })
  }
  {
    turn_id: turn.turn_id().as_string(),
    prompt: turn.prompt().as_string(),
    status: projected_turn_status_to_dto(turn.status()),
    streamed_text: turn.streamed_text(),
    reasoning_text: turn.reasoning_text(),
    answer: turn.answer(),
    structured_output: turn.structured_output(),
    tool_activities: activities,
    usage: turn.usage().map(usage_to_dto),
    proposals: turn.proposals().iter().map(proposal_to_dto).collect(),
    verification: turn.verification_report().map(verification_report_to_dto),
  }
}

///|
fn session_event_to_wire(
  session_id : String,
  sequence : Int64,
  ev : @agents_core.SessionEvent,
) -> @app.AgentSessionEvent? {
  match ev {
    SessionStarted(provider_id~, mutation_policy~, action_id~, target~, ..) =>
      Some({
        session_id,
        sequence,
        turn_id: None,
        payload: SessionStarted(
          provider_id=provider_id.as_string(),
          mutation_policy=mutation_policy_to_dto(mutation_policy),
          action_id=action_id.as_string(),
          workspace_id=workspace_id_of_target(Some(target)),
        ),
      })
    TurnSubmitted(turn_id~, prompt~, ..) =>
      Some({
        session_id,
        sequence,
        turn_id: Some(turn_id.as_string()),
        payload: TurnSubmitted(
          turn_id=turn_id.as_string(),
          prompt=prompt.as_string(),
        ),
      })
    TextChunkRecorded(turn_id~, text~) =>
      Some({
        session_id,
        sequence,
        turn_id: Some(turn_id.as_string()),
        payload: TextDelta(turn_id=turn_id.as_string(), text~),
      })
    ReasoningChunkRecorded(turn_id~, text~) =>
      Some({
        session_id,
        sequence,
        turn_id: Some(turn_id.as_string()),
        payload: ReasoningDelta(turn_id=turn_id.as_string(), text~),
      })
    ToolActivityRecorded(turn_id~, name~, status~, detail~) =>
      Some({
        session_id,
        sequence,
        turn_id: Some(turn_id.as_string()),
        payload: ToolActivity(
          turn_id=turn_id.as_string(),
          name~,
          status=tool_status_to_dto(status),
          detail~,
        ),
      })
    ExternalHandleCaptured(turn_id~, handle~) =>
      Some({
        session_id,
        sequence,
        turn_id: Some(turn_id.as_string()),
        payload: ExternalHandleCaptured(
          turn_id=turn_id.as_string(),
          handle=handle.as_string(),
        ),
      })
    WorktreeBound(turn_id~, binding~) =>
      Some({
        session_id,
        sequence,
        turn_id: Some(turn_id.as_string()),
        payload: WorktreeBound(
          turn_id=turn_id.as_string(),
          checkout_root=binding.checkout_root(),
          base_workspace=binding.base_workspace(),
        ),
      })
    TurnCompleted(turn_id~, answer~, structured_output~, usage~, ..) =>
      Some({
        session_id,
        sequence,
        turn_id: Some(turn_id.as_string()),
        payload: TurnCompleted(
          turn_id=turn_id.as_string(),
          answer~,
          structured_output~,
          usage=usage.map(usage_to_dto),
        ),
      })
    TurnFailed(turn_id~, reason~, usage~, ..) =>
      Some({
        session_id,
        sequence,
        turn_id: Some(turn_id.as_string()),
        payload: TurnFailed(
          turn_id=turn_id.as_string(),
          reason~,
          usage=usage.map(usage_to_dto),
        ),
      })
    CancelRequested(turn_id~) =>
      Some({
        session_id,
        sequence,
        turn_id: Some(turn_id.as_string()),
        payload: CancelRequested(turn_id=turn_id.as_string()),
      })
    TurnCancelled(turn_id~, usage~, ..) =>
      Some({
        session_id,
        sequence,
        turn_id: Some(turn_id.as_string()),
        payload: TurnCancelled(
          turn_id=turn_id.as_string(),
          usage=usage.map(usage_to_dto),
        ),
      })
    TurnInterrupted(turn_id~, reason~, usage~, ..) =>
      Some({
        session_id,
        sequence,
        turn_id: Some(turn_id.as_string()),
        payload: TurnInterrupted(
          turn_id=turn_id.as_string(),
          reason~,
          usage=usage.map(usage_to_dto),
        ),
      })
    SessionClosed =>
      Some({ session_id, sequence, turn_id: None, payload: SessionClosed, })
    ProvenanceRecorded(provenance~) =>
      Some({
        session_id,
        sequence,
        turn_id: None,
        payload: ProvenanceRecorded(provenance=provenance_to_dto(provenance)),
      })
    ProposalRecorded(turn_id~, proposal~) =>
      Some({
        session_id,
        sequence,
        turn_id: Some(turn_id.as_string()),
        payload: ProposalRecorded(
          turn_id=turn_id.as_string(),
          proposal=proposal_to_dto(proposal),
        ),
      })
    VerificationAttached(turn_id~, proposal_id~, report~, admission~) =>
      Some({
        session_id,
        sequence,
        turn_id: Some(turn_id.as_string()),
        payload: VerificationAttached(
          turn_id=turn_id.as_string(),
          proposal_id=proposal_id.map(p => p.as_string()),
          report=verification_report_to_dto(report),
          admission=admission.map(proposal_admission_to_dto),
        ),
      })
    ProposalApplyStarted(turn_id~, proposal_id~, target_path~, content_digest~) =>
      Some({
        session_id,
        sequence,
        turn_id: Some(turn_id.as_string()),
        payload: ProposalApplyStarted(
          turn_id=turn_id.as_string(),
          proposal_id=proposal_id.as_string(),
          target_path~,
          content_digest~,
        ),
      })
    ProposalApplied(turn_id~, proposal_id~, applied_fingerprint~) =>
      Some({
        session_id,
        sequence,
        turn_id: Some(turn_id.as_string()),
        payload: ProposalApplied(
          turn_id=turn_id.as_string(),
          proposal_id=proposal_id.as_string(),
          applied_fingerprint~,
        ),
      })
  }
}

///|
fn is_terminal_wire_event(
  event : @app.AgentSessionEvent,
  target_turn_id : String?,
) -> Bool {
  match event.payload {
    TurnCompleted(turn_id~, ..)
    | TurnFailed(turn_id~, ..)
    | TurnCancelled(turn_id~, ..)
    | TurnInterrupted(turn_id~, ..) =>
      match target_turn_id {
        Some(wanted) => turn_id == wanted
        None => true
      }
    SessionClosed => true
    _ => false
  }
}

///|
/// Loads `[agents]` configuration directly from the local filesystem using the
/// pure isolated trust-layer inquiry in `pkgs/server/core/agents_config.mbt`.
pub async fn load_agents_config_from_disk(
  workspace_root : @core.FolderPath?,
  host_env : @core.HostEnv,
) -> @core.AgentsConfigResult noraise {
  let mut step = @core.load_agents_config(workspace_root, host_env)
  for _ in 0..<4096 {
    match step {
      Done(value) => return value
      ReadFile(path, next) | ReadFileUpTo(path, _, next) => {
        let answer : @core.FileText = try {
          let bytes = @fs.read_file(path.to_string()).binary()
          if bytes.length() > 1_048_576 {
            TooLarge
          } else {
            Found(@utf8.decode_lossy(bytes))
          }
        } catch {
          @os_error.OSError(_) as err if err.is_ENOENT() => Missing
          err => Failed(reason_of(err))
        }
        step = next(answer)
      }
      Names(dir, next) => {
        let listing : @core.Listing = try {
          let names = @fs.readdir(
            dir.to_string(),
            include_hidden=true,
            include_special=false,
            sort=true,
          )
          Entries(ReadOnlyArray::from_array(names))
        } catch {
          @os_error.OSError(_) as err if err.is_ENOENT() => Missing
          err => Failed(reason_of(err))
        }
        step = next(listing)
      }
      Look(path, next) => {
        let seen : @core.Looked = try {
          match @fs.kind(path.to_string()) {
            Directory => Folder
            Regular => File
            _ => Missing
          }
        } catch {
          _ => Missing
        }
        step = next(seen)
      }
      RealPath(path, next) => {
        let resolved = try {
          let rp = @fs.realpath(path.to_string())
          let fp = @core.FolderPath(rp, host_env.platform)
          @core.RealPathAnswer::Resolved(fp)
        } catch {
          @os_error.OSError(_) as err if err.is_ENOENT() => Missing
          err => Failed(reason_of(err))
        }
        step = next(resolved)
      }
      Run(_, next) => step = next(NotInstalled)
    }
  }
  {
    trusted: @core.AgentsTrustedConfig::default(),
    advisory: @core.AgentsAdvisoryConfig::empty(),
    diagnostics: [],
    problems: [],
  }
}

///|
/// Verifies advisory relative `context_paths` against the workspace root's
/// physical `real_path`, rejecting any symlink or path escaping the root.
pub async fn resolve_advisory_context_paths(
  workspace_root : @core.FolderPath,
  context_paths : ReadOnlyArray[@app.TreePath],
) -> (Array[@core.FolderPath], Array[String]) noraise {
  let allowed : Array[@core.FolderPath] = []
  let diagnostics : Array[String] = []
  if context_paths.is_empty() {
    return (allowed, diagnostics)
  }
  let platform = workspace_root.platform()
  let root_real_str = @fs.realpath(workspace_root.to_string()) catch {
    err => {
      diagnostics.push(
        "Could not resolve physical workspace root '\{workspace_root.to_string()}': \{reason_of(err)}",
      )
      return (allowed, diagnostics)
    }
  }
  let root_real = @core.FolderPath(root_real_str, platform) catch {
    _ => {
      diagnostics.push(
        "Physical workspace root '\{root_real_str}' is not a valid absolute path.",
      )
      return (allowed, diagnostics)
    }
  }
  for rel in context_paths {
    let joined = workspace_root.join_tree(rel)
    let resolved_str = @fs.realpath(joined.to_string()) catch {
      err => {
        diagnostics.push(
          "Advisory context_path '\{rel.to_string()}' could not be resolved: \{reason_of(err)}",
        )
        continue
      }
    }
    let resolved_fp = @core.FolderPath(resolved_str, platform) catch {
      _ => {
        diagnostics.push(
          "Advisory context_path '\{rel.to_string()}' resolved to invalid path '\{resolved_str}'.",
        )
        continue
      }
    }
    if !@core.is_physical_path_within_root(root_real, resolved_fp) {
      diagnostics.push(
        "Refused advisory context_path '\{rel.to_string()}': physical path escapes workspace root.",
      )
      continue
    }
    allowed.push(resolved_fp)
  }
  (allowed, diagnostics)
}

///|
priv struct ProbedBuiltInProvider {
  id : String
  display_name : String
  availability : @agent_common.ProviderAvailability
  declared_capabilities : @app.AgentProviderCapabilitiesDto
  effective_allowed_mutations : Array[@app.AgentMutationPolicyDto]
  is_default : Bool
  is_preferred : Bool
  claude_config : @agent_claude.ClaudeProviderConfig?
  codex_config : @agent_codex.CodexProviderConfig?
  default_model : String?
}

///|
fn ProbedBuiltInProvider::model_options(
  self : ProbedBuiltInProvider,
) -> Array[@app.AgentModelOptionDto] {
  let out = []
  guard self.availability is Available(supports_effort~, ..) else { return out }
  for entry in @runs.default_model_catalog().entries() {
    if entry.provider().as_string() != self.id {
      continue
    }
    // The workflow catalog uses dotted versions. The Claude CLI uses hyphens.
    let id = match entry.id().as_string() {
      "claude-opus-4.6" => "claude-opus-4-6"
      "claude-sonnet-4.6" => "claude-sonnet-4-6"
      "gpt-5.4" => "gpt-5.4"
      "gpt-5.3-codex" => "gpt-5.3-codex"
      _ => continue
    }
    out.push({
      id,
      efforts: if supports_effort {
        [Low, Medium, High]
      } else {
        []
      },
    })
  }
  out
}

///|
fn efforts_for_model(
  options : Array[@app.AgentModelOptionDto],
  model : String?,
) -> Array[@app.AgentEffortDto] {
  for option in options {
    if Some(option.id) == model {
      return option.efforts
    }
  }
  []
}

///|
fn ProbedBuiltInProvider::turn_options(
  self : ProbedBuiltInProvider,
  model : String?,
  effort : @app.AgentEffortDto?,
) -> (@agents_core.ModelName?, @agents_core.Effort?) raise Refusal {
  let selected = if model is None { self.default_model } else { model }
  let name = match selected {
    None => None
    Some(raw) =>
      Some(
        @agents_core.ModelName(raw) catch {
          err => raise Refusal("Invalid model name: \{@debug.to_string(err)}")
        },
      )
  }
  guard effort is Some(level) else { return (name, None) }
  guard efforts_for_model(self.model_options(), selected).contains(level) else {
    raise Refusal(
      "Unsupported effort for this provider and model. Select Auto or choose a supported model.",
    )
  }
  (
    name,
    Some(
      match level {
        Low => Low
        Medium => Medium
        High => High
      },
    ),
  )
}

///|
fn ProbedBuiltInProvider::to_status_dto(
  self : ProbedBuiltInProvider,
) -> @app.AgentProviderStatus {
  let availability : @app.AgentProviderAvailabilityDto = match
    self.availability {
    Available(version~, ..) => Available(version~)
    NotFound => NotFound
    Disabled => Disabled
    Unusable(reason~) => Unusable(reason~)
  }
  let models = self.model_options()
  {
    models,
    default_efforts: efforts_for_model(models, self.default_model),
    id: self.id,
    display_name: self.display_name,
    availability,
    declared_capabilities: self.declared_capabilities,
    effective_allowed_mutations: self.effective_allowed_mutations,
    is_default: self.is_default,
    is_preferred: self.is_preferred,
  }
}

///|
fn format_trusted_agents_config_errors(
  config : @core.AgentsConfigResult,
) -> String? {
  if !config.has_errors() {
    return None
  }
  let parts : Array[String] = []
  for diag in config.errors() {
    parts.push("\{diag.key}: \{diag.message}")
  }
  for prob in config.problems {
    parts.push(@debug.to_string(prob))
  }
  let detail = if parts.is_empty() {
    "invalid trusted [agents] configuration"
  } else {
    parts.join("; ")
  }
  Some("Refused due to trusted [agents] configuration error: \{detail}")
}

///|
fn check_trusted_agents_config_errors(
  config : @core.AgentsConfigResult,
) -> Unit raise Refusal {
  match format_trusted_agents_config_errors(config) {
    Some(msg) => raise Refusal(msg)
    None => ()
  }
}

///|
async fn probe_builtin_providers_internal(
  config : @core.AgentsConfigResult,
  host_env : @core.HostEnv,
  require_bare~ : Bool = false,
) -> Array[ProbedBuiltInProvider] noraise {
  if format_trusted_agents_config_errors(config) is Some(err_reason) {
    let default_id = config.trusted.default_provider
    let preferred_id = config.effective_preferred_provider()
    return [
      {
        id: "claude",
        display_name: "Claude Code",
        availability: @agent_common.ProviderAvailability::Unusable(
          reason=err_reason,
        ),
        declared_capabilities: {
          stream_granularity: TokenDeltas,
          can_resume: true,
          structured_output: true,
          allowed_mutations: [ReadOnly, WorkspaceWrite],
        },
        effective_allowed_mutations: [],
        is_default: default_id == Some("claude"),
        is_preferred: preferred_id == Some("claude"),
        claude_config: None,
        codex_config: None,
        default_model: None,
      },
      {
        id: "codex",
        display_name: "Codex",
        availability: @agent_common.ProviderAvailability::Unusable(
          reason=err_reason,
        ),
        declared_capabilities: {
          stream_granularity: ItemUpdates,
          can_resume: true,
          structured_output: true,
          allowed_mutations: [ReadOnly, WorkspaceWrite],
        },
        effective_allowed_mutations: [],
        is_default: default_id == Some("codex"),
        is_preferred: preferred_id == Some("codex"),
        claude_config: None,
        codex_config: None,
        default_model: None,
      },
    ]
  }
  let env_map = agent_env_map(host_env)
  let platform = agent_host_platform(host_env.platform)
  let default_id = config.trusted.default_provider
  let preferred_id = config.effective_preferred_provider()

  // 1. Claude Code
  let claude_tcfg = config.trusted.provider("claude")
  let claude_pcfg = @agent_claude.ClaudeProviderConfig(
    enabled=claude_tcfg.enabled,
    executable_override=claude_tcfg.command,
    extra_args=claude_tcfg.extra_args,
    env_passthrough=claude_tcfg.env_passthrough,
  )
  let claude_avail = @agent_claude.probe_claude(
    claude_pcfg,
    env_map,
    platform,
    require_bare~,
  ) catch {
    err => @agent_common.ProviderAvailability::Unusable(reason=reason_of(err))
  }
  let claude_supported : ReadOnlyArray[@app.AgentMutationPolicyDto] = match
    claude_avail {
    Available(supported_mutations~, ..) =>
      ReadOnlyArray::from_array(
        supported_mutations.iter().map(mutation_policy_to_dto).collect(),
      )
    _ => [ReadOnly, WorkspaceWrite]
  }
  let claude_effective : Array[@app.AgentMutationPolicyDto] = match
    claude_avail {
    Available(..) =>
      @core.effective_allowed_mutations(
        claude_supported,
        config.trusted.max_mutation_policy,
        claude_tcfg.max_mutation_policy,
      )
      .iter()
      .collect()
    _ => []
  }
  let claude_entry : ProbedBuiltInProvider = {
    id: "claude",
    display_name: "Claude Code",
    availability: claude_avail,
    declared_capabilities: {
      stream_granularity: TokenDeltas,
      can_resume: true,
      structured_output: true,
      allowed_mutations: claude_supported.iter().collect(),
    },
    effective_allowed_mutations: claude_effective,
    is_default: default_id == Some("claude"),
    is_preferred: preferred_id == Some("claude"),
    claude_config: Some(claude_pcfg),
    codex_config: None,
    default_model: claude_tcfg.model,
  }

  // 2. Codex
  let codex_tcfg = config.trusted.provider("codex")
  let codex_pcfg = @agent_codex.CodexProviderConfig(
    enabled=codex_tcfg.enabled,
    executable_override=codex_tcfg.command,
    extra_args=codex_tcfg.extra_args,
    env_passthrough=codex_tcfg.env_passthrough,
  )
  let codex_avail = @agent_codex.probe_codex(codex_pcfg, env_map, platform) catch {
    err => @agent_common.ProviderAvailability::Unusable(reason=reason_of(err))
  }
  let codex_supported : ReadOnlyArray[@app.AgentMutationPolicyDto] = match
    codex_avail {
    Available(supported_mutations~, ..) =>
      ReadOnlyArray::from_array(
        supported_mutations.iter().map(mutation_policy_to_dto).collect(),
      )
    _ => [ReadOnly, WorkspaceWrite]
  }
  let codex_effective : Array[@app.AgentMutationPolicyDto] = match codex_avail {
    Available(..) =>
      @core.effective_allowed_mutations(
        codex_supported,
        config.trusted.max_mutation_policy,
        codex_tcfg.max_mutation_policy,
      )
      .iter()
      .collect()
    _ => []
  }
  let codex_entry : ProbedBuiltInProvider = {
    id: "codex",
    display_name: "Codex",
    availability: codex_avail,
    declared_capabilities: {
      stream_granularity: ItemUpdates,
      can_resume: true,
      structured_output: true,
      allowed_mutations: codex_supported.iter().collect(),
    },
    effective_allowed_mutations: codex_effective,
    is_default: default_id == Some("codex"),
    is_preferred: preferred_id == Some("codex"),
    claude_config: None,
    codex_config: Some(codex_pcfg),
    default_model: codex_tcfg.model,
  }
  [claude_entry, codex_entry]
}

///|
/// Probes the built-in CLI agent providers (`claude` and `codex`) against
/// trusted `[agents]` configuration and host environment. Shared by the
/// server and `mission-control doctor`.
pub async fn probe_agent_providers(
  config : @core.AgentsConfigResult,
  host_env : @core.HostEnv,
) -> Array[@app.AgentProviderStatus] noraise {
  probe_builtin_providers_internal(config, host_env).map(p => p.to_status_dto())
}

///|
priv struct ActiveAgentTurn {
  cancel_requested : Ref[Bool]
  cancel_signal : @cond_var.Cond
  finished : Ref[Bool]
  done_signal : @cond_var.Cond
}

///|
fn ActiveAgentTurn::new() -> ActiveAgentTurn {
  {
    cancel_requested: Ref(false),
    cancel_signal: @cond_var.Cond(),
    finished: Ref(false),
    done_signal: @cond_var.Cond(),
  }
}

///|
fn ActiveAgentTurn::request_cancel(self : ActiveAgentTurn) -> Unit {
  self.cancel_requested.val = true
  self.cancel_signal.broadcast()
}

///|
fn ActiveAgentTurn::mark_finished(self : ActiveAgentTurn) -> Unit {
  self.finished.val = true
  self.done_signal.broadcast()
}

///|
/// Stateful server service coordinating durable agent sessions, `eventing-jsonl`
/// persistence, `TurnOwner` arbitration, active process-tree teardown, and
/// real-time event fan-out.
priv struct AgentService {
  folder : @core.InstanceFolder
  host_env : @core.HostEnv
  now : () -> @app.UnixMillis
  publish : (String, Json) -> Unit
  run_nonce : String
  store_mutex : @async.Mutex
  start_mutex : @async.Mutex
  store : Ref[@jsonl_core.JsonlStore[PrivateOsFileSystem]?]
  store_dir : Ref[String?]
  resolved_store_dir : Ref[String?]
  session_locks : Map[String, @async.Mutex]
  workspace_apply_locks : Map[String, @async.Mutex]
  active_turns : Map[String, ActiveAgentTurn]
  /// Fresh setup offer IDs to evidence digests. No prompts or personal values.
  setup_offers : Map[String, String]
  children : ProviderChildren
  stream_waiters : Map[String, Array[@cond_var.Cond]]
  spawner : Ref[((async () -> Unit) -> Unit)?]
  after_proposal_staged_hook : Ref[(async (String) -> Unit raise Refusal)?]
  after_proposal_rename_hook : Ref[((String) -> Unit raise Refusal)?]
  tool_tokens : Ref[ToolTokens]
  mcp_starter : Ref[Starter?]
  bound_address : Ref[Ref[String]]
  blocked_mcp_cache : Map[String, Bool]
  record_diagnostic_cb : Ref[((String, String) -> Unit)?]
  call_tool_cb : Ref[(async (String, Json) -> Json)?]
  test_provider_runner : Ref[
    (async (
      @agents_core.TurnRequest,
      (@agents_core.AgentStreamItem) -> Unit,
      async () -> Unit,
    ) -> @agents_core.TurnOutcome)?,
  ]
  mut shutting_down : Bool
  mut event_seq_counter : Int64
}

///|
fn AgentService::new(
  folder : @core.InstanceFolder,
  host_env : @core.HostEnv,
  now : () -> @app.UnixMillis,
  publish : (String, Json) -> Unit,
  random : (Int32) -> Bytes?,
) -> AgentService {
  let nonce = match random(16) {
    Some(bytes) => {
      let sb = StringBuilder()
      for b in bytes {
        let hi = (b.to_int() >> 4) & 0x0f
        let lo = b.to_int() & 0x0f
        let hex = "0123456789abcdef"
        sb.write_char(hex[hi].to_int().unsafe_to_char())
        sb.write_char(hex[lo].to_int().unsafe_to_char())
      }
      sb.to_string()
    }
    None => "run-\{now().to_int64()}"
  }
  {
    folder,
    host_env,
    now,
    publish,
    run_nonce: nonce,
    store_mutex: @async.Mutex(),
    start_mutex: @async.Mutex(),
    store: Ref(None),
    store_dir: Ref(None),
    resolved_store_dir: Ref(None),
    session_locks: Map([]),
    workspace_apply_locks: Map([]),
    active_turns: Map([]),
    setup_offers: Map([]),
    children: ProviderChildren(),
    stream_waiters: Map([]),
    spawner: Ref(None),
    after_proposal_staged_hook: Ref(None),
    after_proposal_rename_hook: Ref(None),
    tool_tokens: Ref(ToolTokens::empty()),
    mcp_starter: Ref(None),
    bound_address: Ref(Ref("")),
    blocked_mcp_cache: Map([]),
    record_diagnostic_cb: Ref(None),
    call_tool_cb: Ref(None),
    test_provider_runner: Ref(None),
    shutting_down: false,
    event_seq_counter: 0L,
  }
}

///|
fn AgentService::set_spawner(
  self : AgentService,
  spawn_fn : (async () -> Unit) -> Unit,
) -> Unit {
  self.spawner.val = Some(spawn_fn)
}

///|
fn AgentService::session_lock(
  self : AgentService,
  session_id : String,
) -> @async.Mutex {
  match self.session_locks.get(session_id) {
    Some(m) => m
    None => {
      let m = @async.Mutex()
      self.session_locks[session_id] = m
      m
    }
  }
}

///|
fn AgentService::next_event_id(self : AgentService) -> @eventing.EventId {
  self.event_seq_counter += 1L
  let ts = (self.now)().to_int64()
  let raw = "evt-\{self.run_nonce}-\{ts}-\{self.event_seq_counter}"
  @eventing.EventId(raw) catch {
    _ => abort("generated event id must be valid")
  }
}

///|
fn AgentService::new_session_id(self : AgentService) -> @agents_core.SessionId {
  self.event_seq_counter += 1L
  let ts = (self.now)().to_int64()
  let prefix = if self.run_nonce.length() >= 8 {
    self.run_nonce[:8].to_owned()
  } else {
    self.run_nonce
  }
  let raw = "as-\{ts}-\{prefix}-\{self.event_seq_counter}"
  @agents_core.SessionId(raw) catch {
    _ => abort("generated session id must be valid")
  }
}

///|
fn AgentService::own_turn_owner(self : AgentService) -> @agents_core.TurnOwner {
  @agents_core.TurnOwner(
    instance_id=self.folder.name().to_string(),
    run_nonce=self.run_nonce,
  ) catch {
    _ => abort("instance name and run nonce form a valid TurnOwner")
  }
}

///|
fn AgentService::notify_waiters(
  self : AgentService,
  session_id : String,
) -> Unit {
  match self.stream_waiters.get(session_id) {
    Some(waiters) =>
      for cond in waiters {
        cond.broadcast()
      }
    None => ()
  }
}

///|
fn AgentService::add_waiter(
  self : AgentService,
  session_id : String,
  cond : @cond_var.Cond,
) -> Unit {
  match self.stream_waiters.get(session_id) {
    Some(waiters) => waiters.push(cond)
    None => self.stream_waiters[session_id] = [cond]
  }
}

///|
fn AgentService::remove_waiter(
  self : AgentService,
  session_id : String,
  cond : @cond_var.Cond,
) -> Unit {
  match self.stream_waiters.get(session_id) {
    Some(waiters) => {
      let kept : Array[@cond_var.Cond] = []
      for w in waiters {
        if !physical_equal(w, cond) {
          kept.push(w)
        }
      }
      if kept.is_empty() {
        self.stream_waiters.remove(session_id)
      } else {
        self.stream_waiters[session_id] = kept
      }
    }
    None => ()
  }
}

///|
fn AgentService::clock(self : AgentService) -> @eventing.Clock {
  @eventing.Clock(() => {
    @eventing.Timestamp((self.now)().to_int64()) catch {
      _ => abort("clock timestamp must be valid")
    }
  })
}

///|
fn owner_run_nonce_path(folder : @core.InstanceFolder) -> String {
  let sep = match folder.platform() {
    Windows => "\\"
    Linux | MacOs => "/"
  }
  let base = folder.path()
  if base.has_suffix(sep) {
    "\{base}agent-run.nonce"
  } else {
    "\{base}\{sep}agent-run.nonce"
  }
}

///|
async fn AgentService::publish_run_nonce(self : AgentService) -> Unit noraise {
  try {
    @fs.mkdir(self.folder.path(), permission=0o700, recursive=true) catch {
      @os_error.OSError(_) as e if e.is_EEXIST() => ()
      err => raise err
    }
    @fs.write_file(
      owner_run_nonce_path(self.folder),
      @utf8.encode(self.run_nonce),
      create_mode=CreateOrTruncate,
      permission=0o600,
    )
  } catch {
    _ => ()
  }
}

///|
async fn acquire_store_start_lock(
  store_dir : String,
  platform : @core.Platform,
) -> @fs.File raise Refusal {
  let sep = match platform {
    Windows => "\\"
    Linux | MacOs => "/"
  }
  let lock_path = if store_dir.has_suffix(sep) {
    "\{store_dir}.start.lock"
  } else {
    "\{store_dir}\{sep}.start.lock"
  }
  try {
    @fs.mkdir(store_dir, permission=0o700, recursive=true) catch {
      @os_error.OSError(_) as e if e.is_EEXIST() => ()
      err => raise err
    }
    let file = @fs.open(
      lock_path,
      mode=ReadWrite,
      create_mode=OpenOrCreate,
      permission=0o600,
    )
    errdefer file.close()
    file.lock(Exclusive)
    file
  } catch {
    err => raise Refusal("Could not acquire agent store start lock: \{err}")
  }
}

///|
async fn AgentService::ensure_store(
  self : AgentService,
) -> @jsonl_core.JsonlStore[PrivateOsFileSystem] raise Refusal {
  self.store_mutex.acquire()
  defer self.store_mutex.release()
  self.publish_run_nonce()
  match self.store.val {
    Some(existing) if !existing.is_closed() => existing
    _ => {
      let dir = match self.store_dir.val {
        Some(explicit) => explicit
        None => {
          let cfg = load_agents_config_from_disk(None, self.host_env)
          check_trusted_agents_config_errors(cfg)
          @core.resolve_agent_sessions_dir(cfg, self.folder).to_string()
        }
      }
      let opened = open_private_agent_store(dir, self.clock())
      self.resolved_store_dir.val = Some(dir)
      self.store.val = Some(opened)
      opened
    }
  }
}

///|
/// Cancels every active agent turn, waits for all child process trees to exit
/// within `drain_limit`, wakes stream waiters, and closes the JSONL store.
async fn AgentService::shutdown(
  self : AgentService,
  drain_limit : Duration,
) -> Unit noraise {
  self.shutting_down = true
  let active : Array[ActiveAgentTurn] = self.active_turns.values().collect()
  for turn in active {
    turn.request_cancel()
  }
  for waiters in self.stream_waiters.values() {
    for cond in waiters {
      cond.broadcast()
    }
  }
  let deadline = drain_limit.after(@async.now())
  for turn in active {
    while !turn.finished.val {
      let remaining = Duration::between(@async.now(), deadline).millis()
      if remaining <= 0 {
        break
      }
      let waited : Unit? = @async.with_timeout_opt(remaining, () => {
        turn.done_signal.wait()
      }) catch {
        _ => None
      }
      ignore(waited)
    }
  }
  self.store_mutex.acquire()
  defer self.store_mutex.release()
  match self.store.val {
    Some(store) => {
      store.close() catch {
        _ => ()
      }
      self.store.val = None
    }
    None => ()
  }
}

///|
fn agent_session_stream_id(
  session_id : String,
) -> @eventing.StreamId raise Refusal {
  @eventing.StreamId("agent-session/\{session_id}") catch {
    err =>
      raise Refusal(
        "Invalid session id '\{session_id}': \{@debug.to_string(err)}",
      )
  }
}

///|
priv struct LoadedSession {
  stream_id : @eventing.StreamId
  claude_binding : AgentClaudeBinding?
  state : @agents_core.SessionState
  summary : @agents_core.SessionSummaryView
  transcript : @agents_core.SessionTranscriptView
  version : @eventing.StreamVersion?
  events : Array[(Int64, @agents_core.SessionEvent)]
}

///|
async fn AgentService::load_session(
  self : AgentService,
  store : @jsonl_core.JsonlStore[PrivateOsFileSystem],
  session_id : String,
) -> LoadedSession raise Refusal {
  ignore(self)
  let stream_id = agent_session_stream_id(session_id)
  let stored = store.event_store().read_stream(stream_id) catch {
      err =>
        raise Refusal(
          "Failed to read session '\{session_id}': \{@debug.to_string(err)}",
        )
    }
  let decider = @agents_core.agent_session_decider()
  let codec = @agents_core.session_event_codec()
  let summary_view = @agents_core.session_summary_view()
  let transcript_view = @agents_core.session_transcript_view()
  let mut state = decider.initial()
  let mut summary = summary_view.initial()
  let mut transcript = transcript_view.initial()
  let mut last_ver : @eventing.StreamVersion? = None
  let decoded_events : Array[(Int64, @agents_core.SessionEvent)] = []
  let mut claude_binding = None
  for item in stored {
    if item.metadata().get("claude_route") is Some(route) {
      claude_binding = Some({
        route,
        profile: item.metadata().get("claude_profile"),
      })
    }
    let ev = codec.decode(item.event_type(), item.data()) catch {
      err =>
        raise Refusal(
          "Corrupt agent session event in '\{session_id}': \{@debug.to_string(err)}",
        )
    }
    let seq_num = item.stream_version().to_int64()
    let seq = @agents_core.SessionSequence(seq_num) catch {
      _ => abort("stored stream version is positive")
    }
    let sequenced = @agents_core.SequencedSessionEvent(sequence=seq, event=ev)
    state = decider.evolve(state, ev)
    summary = summary_view.evolve(summary, sequenced)
    transcript = transcript_view.evolve(transcript, sequenced)
    last_ver = Some(item.stream_version())
    decoded_events.push((seq_num, ev))
  }
  {
    stream_id,
    claude_binding,
    state,
    summary,
    transcript,
    version: last_ver,
    events: decoded_events,
  }
}

///|
fn session_rejection_message(rej : @agents_core.SessionRejection) -> String {
  match rej {
    SessionNotStarted => "Agent session has not been started."
    SessionAlreadyStarted => "Agent session has already been started."
    SessionAlreadyClosed => "Agent session is closed."
    UnsupportedMutationPolicy(provider~, policy~) =>
      "Provider '\{provider.as_string()}' does not support mutation policy \{@debug.to_string(policy)}."
    PolicyCeilingExceeded(requested~, ceiling~) =>
      "Requested mutation policy \{@debug.to_string(requested)} exceeds trusted ceiling \{@debug.to_string(ceiling)}."
    TurnAlreadyActive(active_turn_id~) =>
      "Session already has an active turn '\{active_turn_id.as_string()}'."
    NoActiveTurn => "Session has no active turn."
    StaleTurn(turn_id~) => "Turn '\{turn_id.as_string()}' is no longer active."
    OwnerMismatch(expected~, ..) =>
      "Turn owner mismatch for '\{expected.instance_id()}'."
    ProposalNotFound(turn_id~, proposal_id~) =>
      "Proposal '\{proposal_id.as_string()}' not found in turn '\{turn_id.as_string()}'."
    ProposalNotEligible(proposal_id~, ..) =>
      "Proposal '\{proposal_id.as_string()}' is not eligible."
    ProposalTurnMismatch(expected_turn_id~, proposal_turn_id~) =>
      "Proposal belongs to turn '\{proposal_turn_id.as_string()}', expected '\{expected_turn_id.as_string()}'."
    DuplicateProposal(turn_id~, proposal_id~) =>
      "Proposal '\{proposal_id.as_string()}' already exists in turn '\{turn_id.as_string()}'."
    ProposalTargetMismatch(proposal_id~, ..) =>
      "Proposal '\{proposal_id.as_string()}' target path mismatch."
    StartRequestDigestMismatch =>
      "client_request_id was already used for a different Assist form request."
    SingleTurnActionDisallowsFollowUp(action_id~) =>
      "Action '\{action_id.as_string()}' permits only one turn and cannot accept follow-up turns."
    ProvenanceSessionMismatch(expected~, actual~) =>
      "Provenance session '\{actual.as_string()}' does not match session '\{expected.as_string()}'."
    ProvenanceProviderMismatch(expected~, actual~) =>
      "Provenance provider '\{actual.as_string()}' does not match session provider '\{expected.as_string()}'."
  }
}

///|
/// Applies one `SessionCommand` to `session_id` with optimistic concurrency,
/// persists emitted events to `eventing-jsonl`, publishes `agent_session_event`
/// over SignalR, and wakes HTTP NDJSON stream waiters.
async fn AgentService::commit_command(
  self : AgentService,
  store : @jsonl_core.JsonlStore[PrivateOsFileSystem],
  session_id : String,
  loaded : LoadedSession,
  command : @agents_core.SessionCommand,
  claude_binding~ : AgentClaudeBinding? = None,
) -> (LoadedSession, Array[(Int64, @agents_core.SessionEvent)]) raise Refusal {
  let decider = @agents_core.agent_session_decider()
  let codec = @agents_core.session_event_codec()
  let emitted = match decider.decide(command, loaded.state) {
    Ok(events) => events
    Err(rej) => raise Refusal(session_rejection_message(rej))
  }
  if emitted.is_empty() {
    return (loaded, [])
  }
  let proposed : Array[@eventing.ProposedEvent] = []
  for ev in emitted {
    let encoded = codec.encode(ev) catch {
      err =>
        raise Refusal("Failed to encode agent event: \{@debug.to_string(err)}")
    }
    proposed.push(
      encoded.to_proposed_event(
        event_id=self.next_event_id(),
        metadata?=claude_binding.map(b => b.metadata()),
      ),
    )
  }
  let expected : @eventing.ExpectedVersion = match loaded.version {
    None => NoStream
    Some(ver) => Exact(ver)
  }
  let stream_type = @eventing.StreamType("agent_session") catch {
    _ => abort("agent_session is valid StreamType")
  }
  let append_result = store
    .event_store()
    .append(
      loaded.stream_id,
      expected,
      ReadOnlyArray::from_array(proposed),
      stream_type=Some(stream_type),
    ) catch {
      err =>
        raise Refusal(
          "Failed to persist event for session '\{session_id}': \{@debug.to_string(err)}",
        )
    }
  let committed_pairs : Array[(Int64, @agents_core.SessionEvent)] = []
  let base_seq = match loaded.version {
    None => 1L
    Some(ver) => ver.to_int64() + 1L
  }
  let mut state = loaded.state
  let mut summary = loaded.summary
  let mut transcript = loaded.transcript
  let summary_view = @agents_core.session_summary_view()
  let transcript_view = @agents_core.session_transcript_view()
  let all_events = loaded.events.copy()
  for i, ev in emitted {
    let seq_num = base_seq + i.to_int64()
    let seq = @agents_core.SessionSequence(seq_num) catch {
      _ => abort("committed sequence is positive")
    }
    let sequenced = @agents_core.SequencedSessionEvent(sequence=seq, event=ev)
    state = decider.evolve(state, ev)
    summary = summary_view.evolve(summary, sequenced)
    transcript = transcript_view.evolve(transcript, sequenced)
    all_events.push((seq_num, ev))
    committed_pairs.push((seq_num, ev))
    match session_event_to_wire(session_id, seq_num, ev) {
      Some(wire) =>
        (self.publish)(@app.agent_session_event.name(), wire.to_json())
      None => ()
    }
  }
  self.notify_waiters(session_id)
  let next_loaded : LoadedSession = {
    stream_id: loaded.stream_id,
    claude_binding: if claude_binding is Some(_) {
      claude_binding
    } else {
      loaded.claude_binding
    },
    state,
    summary,
    transcript,
    version: append_result.next_expected_version(),
    events: all_events,
  }
  (next_loaded, committed_pairs)
}

///|
priv enum OwnershipStatus {
  NotRunning
  LiveLocal
  LiveForeign(String)
  Recovered(LoadedSession)
}

///|
async fn is_foreign_instance_live(
  base : @core.BaseFolder,
  owner : @agents_core.TurnOwner,
) -> Bool noraise {
  let parsed = @app.InstanceName(owner.instance_id()) catch {
    _ => return false
  }
  let owner_folder = base.instance(parsed)
  let lock_free = lock_is_free(owner_folder) catch { _ => true }
  if lock_free {
    return false
  }
  // If the foreign instance crashed and restarted, it holds its instance lock
  // again under a fresh `run_nonce`. Compare the live run nonce so an orphaned
  // turn from a prior run of that instance can be recovered without waiting for
  // the restarted instance to touch it.
  let live_nonce : String? = try {
    let raw = @fs.read_file(owner_run_nonce_path(owner_folder)).text()
    let trimmed = raw.trim().to_owned()
    if trimmed.is_empty() {
      None
    } else {
      Some(trimmed)
    }
  } catch {
    _ => None
  }
  match live_nonce {
    Some(current_nonce) => current_nonce == owner.run_nonce()
    None => true
  }
}

///|
/// Checks whether an active turn is owned by a live instance or orphaned by a
/// crashed/restarted server. When orphaned, commits `RecoverOrphanedTurn` ->
/// `TurnInterrupted` once (with optimistic concurrency arbitrating concurrent
/// recoverers).
async fn AgentService::reconcile_ownership(
  self : AgentService,
  store : @jsonl_core.JsonlStore[PrivateOsFileSystem],
  session_id : String,
  loaded : LoadedSession,
) -> OwnershipStatus raise Refusal {
  match
    (
      loaded.state.status(),
      loaded.state.active_turn_id(),
      loaded.state.active_owner(),
    ) {
    (Running | Cancelling, Some(turn_id), Some(owner)) => {
      let self_instance = self.folder.name().to_string()
      if owner.instance_id() == self_instance {
        if owner.run_nonce() == self.run_nonce {
          return LiveLocal
        }
        // Same instance restarted after a crash.
        let reason = "Owning server instance '\{self_instance}' restarted before turn completed."
        let recovered = try {
          let (next_loaded, _) = self.commit_command(
            store,
            session_id,
            loaded,
            RecoverOrphanedTurn(
              turn_id~,
              expected_owner=owner,
              reason~,
              usage=None,
            ),
          )
          next_loaded
        } catch {
          // Competing recoverer won; reload latest committed state.
          _ => self.load_session(store, session_id)
        }
        Recovered(recovered)
      } else {
        if is_foreign_instance_live(self.folder.base(), owner) {
          return LiveForeign(owner.instance_id())
        }
        let reason = "Owning server instance '\{owner.instance_id()}' is no longer running."
        let recovered = try {
          let (next_loaded, _) = self.commit_command(
            store,
            session_id,
            loaded,
            RecoverOrphanedTurn(
              turn_id~,
              expected_owner=owner,
              reason~,
              usage=None,
            ),
          )
          next_loaded
        } catch {
          _ => self.load_session(store, session_id)
        }
        Recovered(recovered)
      }
    }
    _ => NotRunning
  }
}

///|
fn find_turn_submitted_sequence(
  events : Array[(Int64, @agents_core.SessionEvent)],
  turn_id : @agents_core.TurnId,
) -> Int64 {
  for pair in events {
    match pair.1 {
      TurnSubmitted(turn_id=tid, ..) if tid == turn_id => return pair.0
      _ => ()
    }
  }
  match events.last() {
    Some(pair) => pair.0
    None => 0L
  }
}

///|
priv enum StartReplayLookup {
  NoExistingSession
  CompletedStart(@app.StartAgentSessionReply)
  PartialStartNeedsTurn(session_id~ : String)
}

///|
/// Finds a previously started session matching `client_request_id` for
/// idempotent `start_agent_session` retry handling, enforcing canonical
/// `start_request_digest` binding for `assist-form` (`TURN-1`, task 3.1).
async fn AgentService::find_session_by_start_request_id(
  self : AgentService,
  store : @jsonl_core.JsonlStore[PrivateOsFileSystem],
  client_request_id : @agents_core.ClientRequestId,
  incoming_action_id : String,
  incoming_digest : String?,
) -> StartReplayLookup raise Refusal {
  ignore(self)
  let all = store.event_store().read_all() catch {
      err =>
        raise Refusal("Failed to scan agent sessions: \{@debug.to_string(err)}")
    }
  let codec = @agents_core.session_event_codec()
  let mut matched_session : String? = None
  for item in all {
    let ev = codec.decode(item.event_type(), item.data()) catch {
      _ => continue
    }
    match ev {
      SessionStarted(
        session_id~,
        action_id~,
        client_request_id=Some(cid),
        start_request_digest~,
        ..
      ) if cid == client_request_id =>
        match
          @core.evaluate_start_request_replay(
            existing_action_id=action_id.as_string(),
            existing_digest=start_request_digest,
            incoming_action_id~,
            incoming_digest~,
          ) {
          ReuseExisting => matched_session = Some(session_id.as_string())
          RejectMismatch(msg) => raise Refusal(msg)
        }
      TurnSubmitted(turn_id~, ..) if matched_session is Some(sid) &&
        item.stream_id().as_string() == "agent-session/\{sid}" =>
        return CompletedStart({
          session_id: sid,
          turn_id: turn_id.as_string(),
          start_sequence: item.stream_version().to_int64(),
        })
      _ => ()
    }
  }
  match matched_session {
    Some(sid) => PartialStartNeedsTurn(session_id=sid)
    None => NoExistingSession
  }
}

///|
async fn App::resolve_agent_workspace(
  self : App,
  raw_workspace : String,
) -> (String, @core.FolderPath) raise Refusal {
  if self.resolve_agent_workspace_ref(raw_workspace) is Some(target) {
    if self.is_demo(target.project) {
      raise Refusal(orbit_offline)
    }
    let root = self.resolve_workspace_root(target)
    self.require_live_agent_folder(root)
    return (raw_workspace, root)
  }
  // Accept an absolute directory path directly (e.g., CLI `--workspace /path`).
  let fp = @core.FolderPath(raw_workspace, self.host_env.platform) catch {
    _ =>
      raise Refusal(
        "Workspace '\{raw_workspace}' is neither a known workspace ID nor an absolute folder path.",
      )
  }
  self.require_live_agent_folder(fp)
  (fp.to_string(), fp)
}

///|
/// Resolves `raw_workspace` to a registered `@app.WorkspaceRef` when it matches
/// a registered checkout or folder, or `None` for an unregistered
/// absolute directory path (SEC-1, P2-9).
fn App::resolve_agent_workspace_ref(
  self : App,
  raw_workspace : String,
) -> @app.WorkspaceRef? {
  for entry in self.projects.entries() {
    for root in entry.known_roots() {
      let workspace = @core.workspace_id_of(root)
      if workspace.to_string() == raw_workspace ||
        root.to_string() == raw_workspace {
        return Some({ project: entry.id, workspace, })
      }
    }
  }
  None
}

///|
async fn App::list_agent_providers(
  self : App,
  request : @app.ListAgentProvidersRequest,
) -> Array[@app.AgentProviderStatus] raise Refusal {
  let ws_root : @core.FolderPath? = match request.workspace_id {
    Some(raw) => Some(self.resolve_agent_workspace(raw).1)
    None if self.setup_project(None) is Some({ demo: true, .. }) =>
      raise Refusal(orbit_offline)
    None => None
  }
  let config = load_agents_config_from_disk(ws_root, self.host_env)
  probe_agent_providers(config, self.host_env)
}

///|
async fn App::list_agent_sessions(
  self : App,
  request : @app.ListAgentSessionsRequest,
) -> Array[@app.AgentSessionSummaryDto] raise Refusal {
  if request.workspace_id is Some(raw) {
    if self.resolve_agent_workspace_ref(raw) is Some(target) &&
      self.is_demo(target.project) {
      ignore(self.orbit_workspace(target))
      return orbit_sessions(target).map(detail => detail.summary)
    }
    if (Some(@core.FolderPath(raw, self.host_env.platform)) catch { _ => None })
      is Some(path) {
      self.require_live_agent_folder(path)
    }
  } else if self.setup_project(None) is Some({ demo: true, id, .. }) {
    guard self.entry_of(id).known_roots() is [root] else {
      raise Refusal(orbit_offline)
    }
    let target : @app.WorkspaceRef = {
      project: id,
      workspace: @core.workspace_id_of(root),
    }
    ignore(self.orbit_workspace(target))
    return orbit_sessions(target).map(detail => detail.summary)
  }
  let store = self.agents.ensure_store()
  let all = store.event_store().read_all() catch {
      err =>
        raise Refusal("Failed to list agent sessions: \{@debug.to_string(err)}")
    }
  let stream_ids : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  // Global log order captures activity across different session streams.
  let scope = request.workspace_id.bind(raw => {
    self.resolve_agent_workspace_ref(raw)
  })
  for i = all.length() - 1; i >= 0; i = i - 1 {
    let item = all[i]
    let raw = item.stream_id().as_string()
    if raw.has_prefix("agent-session/") && !seen.contains(raw) {
      seen[raw] = true
      stream_ids.push(raw["agent-session/".length():].to_owned())
    }
  }
  let out : Array[@app.AgentSessionSummaryDto] = []
  for sid in stream_ids {
    let lock = self.agents.session_lock(sid)
    lock.acquire()
    let loaded = {
      defer lock.release()
      let l = self.agents.load_session(store, sid)
      match self.agents.reconcile_ownership(store, sid, l) {
        Recovered(next_l) => next_l
        _ => l
      }
    }
    let dto = summary_view_to_dto(loaded.summary)
    match request.workspace_id {
      Some(filter) if dto.workspace_id != filter &&
        (
          scope is None ||
          self.resolve_agent_workspace_ref(dto.workspace_id) != scope
        ) => ()
      _ => out.push(dto)
    }
  }
  out
}

///|
async fn App::read_agent_session(
  self : App,
  request : @app.ReadAgentSessionRequest,
) -> @app.AgentSessionDetailDto raise Refusal {
  if request.session_id.has_prefix(orbit_session_prefix) {
    return self.orbit_session(request.session_id)
  }
  let store = self.agents.ensure_store()
  let sid = request.session_id
  let lock = self.agents.session_lock(sid)
  lock.acquire()
  let loaded = {
    defer lock.release()
    let l = self.agents.load_session(store, sid)
    if l.version is None {
      raise Refusal("Agent session '\{sid}' was not found.")
    }
    let after_owner = match self.agents.reconcile_ownership(store, sid, l) {
      Recovered(next_l) => next_l
      _ => l
    }
    self.reconcile_applying_proposals(store, sid, after_owner)
  }
  let turns = loaded.transcript
    .turns()
    .iter()
    .map(projected_turn_to_dto)
    .collect()
  let tail_events : Array[@app.AgentSessionEvent] = []
  match request.after_sequence {
    Some(after) =>
      for pair in loaded.events {
        if pair.0 > after {
          match session_event_to_wire(sid, pair.0, pair.1) {
            Some(ev) => tail_events.push(ev)
            None => ()
          }
        }
      }
    None => ()
  }
  {
    summary: summary_view_to_dto(loaded.summary),
    turns,
    last_committed_sequence: loaded.summary.last_committed_sequence(),
    events: tail_events,
  }
}

///|
fn pick_provider_for_session(
  probed : Array[ProbedBuiltInProvider],
  requested_id : String?,
  preferred_id : String?,
) -> ProbedBuiltInProvider raise Refusal {
  match requested_id {
    Some(id) => {
      for p in probed {
        if p.id == id {
          return p
        }
      }
      raise Refusal("Unknown agent provider '\{id}'.")
    }
    None => {
      if preferred_id is Some(pref) {
        for p in probed {
          if p.id == pref && p.availability is Available(..) {
            return p
          }
        }
      }
      for p in probed {
        if p.availability is Available(..) {
          return p
        }
      }
      raise Refusal(
        "No compatible CLI agent provider is available. Run `mission-control doctor` for details.",
      )
    }
  }
}

///|
fn AgentService::spawn_provider_turn(
  self : AgentService,
  store : @jsonl_core.JsonlStore[PrivateOsFileSystem],
  session_id : String,
  turn_id : @agents_core.TurnId,
  initial_loaded : LoadedSession,
  provider : ProbedBuiltInProvider,
  turn_request : @agents_core.TurnRequest,
  orientation : AgentOrientation,
  authoring_snapshot~ : AuthoringTurnSnapshot? = None,
  form_assist_snapshot~ : FormAssistTurnSnapshot? = None,
  form_assist_verifier~ : (async (
    FormAssistTurnSnapshot,
    @agents_core.TurnOutcome,
  ) -> (String, @app.ProductFormAssistOutcome) noraise)? = None,
  machine~ : &Machine? = None,
  workspace_ref~ : @app.WorkspaceRef? = None,
  mcp_mode~ : @app.AgentMcpMode = @app.AgentMcpMode::default(),
) -> Unit raise Refusal {
  guard self.spawner.val is Some(spawn_fn) else {
    raise Refusal("Agent turn execution runtime is not attached.")
  }
  let active = ActiveAgentTurn::new()
  self.active_turns[session_id] = active
  let live_loaded : Ref[LoadedSession] = Ref(initial_loaded)
  let env_map = agent_env_map(self.host_env)
  let platform = agent_host_platform(self.host_env.platform)
  spawn_fn(async fn() -> Unit {
    defer {
      active.mark_finished()
      self.active_turns.remove(session_id)
      self.notify_waiters(session_id)
    }
    let item_queue : @aqueue.Queue[@agents_core.AgentStreamItem?] = @aqueue.Queue(
      kind=Unbounded,
    )
    let sink : (@agents_core.AgentStreamItem) -> Unit = item => {
      ignore(item_queue.try_put(Some(item))) catch {
        _ => ()
      }
    }
    let wait_cancel : async () -> Unit = async fn() {
      while !active.cancel_requested.val {
        active.cancel_signal.wait()
      }
    }
    let outcome_ref : Ref[@agents_core.TurnOutcome] = Ref(
      @agents_core.TurnOutcome(status=Failed("Agent turn did not complete.")),
    )
    let commit_incremental : async (@agents_core.SessionCommand) -> Unit = async fn(
      cmd,
    ) {
      let next_loaded = try {
        let (nl, _) = self.commit_command(
          store,
          session_id,
          live_loaded.val,
          cmd,
        )
        nl
      } catch {
        _ => {
          // Concurrent command (such as CancelRequested) advanced stream version;
          // reload once from the store and retry against latest state.
          let refreshed = self.load_session(store, session_id)
          let (nl, _) = self.commit_command(store, session_id, refreshed, cmd)
          nl
        }
      }
      live_loaded.val = next_loaded
    }
    @async.with_task_group(tg => {
      // Consumer commits every live stream item in FIFO order immediately as it arrives,
      // advancing `live_loaded` incrementally without re-reading the JSONL log per delta.
      tg.spawn_bg(() => {
        for ;; {
          match item_queue.get() {
            None => break
            Some(item) => {
              let cmd : @agents_core.SessionCommand? = match item {
                TextDelta(text) => Some(RecordStreamChunk(turn_id~, text~))
                ReasoningDelta(text) =>
                  Some(RecordReasoningChunk(turn_id~, text~))
                ToolActivity(name~, status~, detail~) =>
                  Some(RecordToolActivity(turn_id~, name~, status~, detail~))
                ExternalHandleObserved(handle) =>
                  Some(CaptureExternalHandle(turn_id~, handle~))
                WorktreeObserved(binding) =>
                  Some(BindWorktree(turn_id~, binding~))
                McpServerStatusObserved(..) => None
                DiagnosticNotice(msg) => {
                  self.emit_diagnostic("agents_provider_notice", msg)
                  None
                }
              }
              match cmd {
                Some(c) => {
                  let lock = self.session_lock(session_id)
                  lock.acquire()
                  defer lock.release()
                  commit_incremental(c) catch {
                    _ => ()
                  }
                }
                None => ()
              }
            }
          }
        }
      })
      let outcome = self.run_hosted_turn_with_tools(
        session_id,
        turn_id,
        provider,
        turn_request,
        orientation,
        workspace_ref,
        mcp_mode,
        active,
        env_map,
        platform,
        sink,
        wait_cancel,
        assist_scratch=form_assist_snapshot.map(s => s.scratch),
        machine~,
      )
      outcome_ref.val = outcome
      ignore(item_queue.try_put(None)) catch {
        _ => ()
      }
    }) catch {
      _ => ()
    }
    let outcome = outcome_ref.val
    // Task 3.5 CHECK-1: run AssistForm candidate overlay + ProductProfile
    // preview OUTSIDE the session lock so expensive workspace reads never block
    // concurrent cancellation or session reads.
    let verified_form_result : (String, @app.ProductFormAssistOutcome)? = match
      (form_assist_snapshot, form_assist_verifier, outcome.status()) {
      (Some(snap), Some(verify_fn), Completed) if !active.cancel_requested.val =>
        Some(verify_fn(snap, outcome))
      _ => None
    }
    // Commit terminal turn outcome after all queued live items have been persisted.
    let lock = self.session_lock(session_id)
    lock.acquire()
    defer lock.release()
    try {
      if active.cancel_requested.val {
        live_loaded.val = self.load_session(store, session_id)
      }
      // Ensure external handle or worktree binding from final outcome is persisted if not already observed.
      if outcome.external_handle() is Some(handle) &&
        live_loaded.val.state.external_handle() != Some(handle) {
        commit_incremental(CaptureExternalHandle(turn_id~, handle~))
      }
      if outcome.worktree_binding() is Some(binding) &&
        live_loaded.val.state.worktree_binding() != Some(binding) {
        commit_incremental(BindWorktree(turn_id~, binding~))
      }
      match outcome.status() {
        Completed =>
          if form_assist_snapshot is Some(_) {
            if active.cancel_requested.val {
              if live_loaded.val.state.status() == Running {
                commit_incremental(RequestCancel(turn_id~))
              }
              commit_incremental(
                CompleteCancel(turn_id~, usage=outcome.usage()),
              )
            } else {
              match verified_form_result {
                Some((summary_text, form_outcome)) =>
                  commit_incremental(
                    CompleteTurn(
                      turn_id~,
                      answer=summary_text,
                      structured_output=Some(form_outcome.to_json()),
                      usage=outcome.usage(),
                    ),
                  )
                None =>
                  commit_incremental(
                    FailTurn(
                      turn_id~,
                      reason="Assist form verification did not produce an outcome.",
                      usage=outcome.usage(),
                    ),
                  )
              }
            }
          } else {
            if authoring_snapshot is Some(snap) {
              run_post_turn_authoring_verification(
                snap,
                turn_id,
                turn_request.mutation_policy(),
                outcome,
                commit_incremental,
              )
            }
            let (answer, structured_output) = match authoring_snapshot {
              Some({ link_work: Some(link_work), .. }) => {
                let (text, suggestions) = @core.read_link_answer(
                  outcome.answer(),
                  milestone_id=link_work.milestone_id,
                  listed=link_work.listed[:],
                )
                (text, Some(suggestions.to_json()))
              }
              Some({ repair_records: Some(repair_snap), .. }) => {
                let (text, suggestions) = @core.read_repair_records_answer(
                  outcome.answer(),
                  project=repair_snap.project,
                  ledger_damaged=repair_snap.ledger_damaged,
                  agent_name=provider.display_name,
                  known_entities=repair_snap.known_entities[:],
                  active_links=repair_snap.active_links[:],
                  declared_effort_kinds=repair_snap.declared_effort_kinds[:],
                  writable_milestones=repair_snap.writable_milestones[:],
                )
                (text, Some(suggestions.to_json()))
              }
              _ => (outcome.answer(), outcome.structured_output())
            }
            commit_incremental(
              CompleteTurn(
                turn_id~,
                answer~,
                structured_output~,
                usage=outcome.usage(),
              ),
            )
          }
        Cancelled => {
          if live_loaded.val.state.status() == Running {
            commit_incremental(RequestCancel(turn_id~))
          }
          commit_incremental(CompleteCancel(turn_id~, usage=outcome.usage()))
        }
        Failed(reason) | Interrupted(reason) =>
          commit_incremental(FailTurn(turn_id~, reason~, usage=outcome.usage()))
      }
    } catch {
      _ => ()
    }
  })
}

///|
async fn App::start_agent_session(
  self : App,
  request : @app.StartAgentSessionRequest,
) -> @app.StartAgentSessionReply raise Refusal {
  guard !self.agents.shutting_down else {
    raise Refusal("Server is shutting down.")
  }
  let (workspace_id, ws_folder) = self.resolve_agent_workspace(
    request.workspace_id,
  )
  let ws_kind = @fs.kind(ws_folder.to_string()) catch {
    _ =>
      raise Refusal(
        "Workspace folder '\{ws_folder.to_string()}' does not exist.",
      )
  }
  guard ws_kind == Directory else {
    raise Refusal(
      "Workspace path '\{ws_folder.to_string()}' is not a directory.",
    )
  }
  let prompt = @agents_core.PromptText(request.prompt) catch {
    err => raise Refusal("Invalid prompt: \{@debug.to_string(err)}")
  }
  let client_request_id : @agents_core.ClientRequestId? = match
    request.client_request_id {
    Some(raw) =>
      Some(
        @agents_core.ClientRequestId(raw) catch {
          err =>
            raise Refusal("Invalid client_request_id: \{@debug.to_string(err)}")
        },
      )
    None => None
  }
  let action_id_str = request.action.unwrap_or(
    @core.AuthoringAction::General.as_id(),
  )
  let action = match @core.AuthoringAction::parse(action_id_str) {
    Some(a) => a
    None => raise Refusal("Unknown agent authoring action '\{action_id_str}'.")
  }
  let action_id = @agents_core.ActionId(action.as_id()) catch {
    err => raise Refusal("Invalid action id: \{@debug.to_string(err)}")
  }
  let target_dto : @app.AgentActionTargetDto = request.target.unwrap_or(
    WorkspaceTarget(workspace_id~),
  )
  let target_ws = target_workspace_id_of_dto(target_dto)
  if !target_ws.is_empty() &&
    target_ws != workspace_id &&
    target_ws != request.workspace_id {
    raise Refusal(
      "Target workspace '\{target_ws}' does not match session workspace '\{workspace_id}'.",
    )
  }
  if !action.supports_target(target_dto) {
    raise Refusal(
      "Action '\{action.as_id()}' does not support target kind \{@debug.to_string(@core.agent_action_target_kind(target_dto))}.",
    )
  }
  let requested_policy_dto = request.mutation_policy.unwrap_or(ReadOnly)
  let workspace_ref = self.resolve_agent_workspace_ref(workspace_id)
  let mut start_request_digest : String? = None
  let mut verified_assist_scratch : VerifiedAssistScratch? = None
  let mut assist_form_target : @app.ProductFormTarget? = None
  let mut assist_ws_ref : @app.WorkspaceRef? = None
  if action == AssistForm {
    guard target_dto is ProductForm(form) else {
      raise Refusal("Action 'assist-form' requires a ProductForm target.")
    }
    if requested_policy_dto != ReadOnly {
      raise Refusal(
        "Action 'assist-form' requires ReadOnly mutation policy; write policies are refused.",
      )
    }
    guard workspace_ref is Some(ws_ref) else {
      raise Refusal(
        "Action 'assist-form' requires a registered Mission Control workspace.",
      )
    }
    if ws_ref != form.workspace {
      raise Refusal(
        "ProductForm workspace binding does not match the registered session workspace.",
      )
    }
    // Task 3.2 P1 gate: verify storage, scratch, and temp paths BEFORE
    // `ensure_store`, `publish_run_nonce`, provider probes, or dispatch!
    let pre_cfg = load_agents_config_from_disk(Some(ws_folder), self.host_env)
    check_trusted_agents_config_errors(pre_cfg)
    let resolved_store_raw = match self.agents.store_dir.val {
      Some(explicit) => explicit
      None => @core.resolve_agent_sessions_dir(pre_cfg, self.folder).to_string()
    }
    let protected_roots = collect_protected_roots_for_workspace(
      self.machine,
      ws_ref.workspace,
      ws_folder,
      self.host_env,
    )
    let server_folder_fp = @core.FolderPath(
      self.folder.path(),
      self.folder.platform(),
    ) catch {
      _ => raise Refusal("Invalid server instance folder path.")
    }
    let verified = match
      verify_assist_storage_and_scratch_on_machine(
        self.machine,
        resolved_store_raw,
        server_folder_fp,
        agent_env_map(self.host_env),
        protected_roots,
      ) {
      Ok(v) => v
      Err(msg) => raise Refusal(msg)
    }
    verified_assist_scratch = Some(verified)
    assist_form_target = Some(form)
    assist_ws_ref = Some(ws_ref)
    start_request_digest = Some(
      @core.canonical_form_assist_request_digest(
        workspace_id~,
        prompt=request.prompt,
        provider_id=request.provider_id,
        model=request.model,
        effort=request.effort,
        mutation_policy=Some(requested_policy_dto),
        form~,
      ),
    )
  }
  let store = self.agents.ensure_store()
  // A committed request remains replayable after provider configuration changes.
  // Repeat the lookup under the commit lock below for simultaneous starts.
  if client_request_id is Some(cid) {
    match
      self.agents.find_session_by_start_request_id(
        store,
        cid,
        action.as_id(),
        start_request_digest,
      ) {
      CompletedStart(existing) => return existing
      PartialStartNeedsTurn(..) | NoExistingSession => ()
    }
  }
  let config = load_agents_config_from_disk(Some(ws_folder), self.host_env)
  check_trusted_agents_config_errors(config)
  let (advisory_paths, containment_diags) = resolve_advisory_context_paths(
    ws_folder,
    config.advisory.context_paths,
  )
  for msg in containment_diags {
    self.record_diagnostic(
      source=ServerLifecycle,
      severity=Warn,
      name="agents_context_path_refused",
      summary=msg,
    )
  }
  let probe_host_env = match verified_assist_scratch {
    Some(sc) => { ..self.host_env, env_vars: sc.safe_env(), }
    None => self.host_env
  }
  let (chosen, connection) = self.agent_session_provider(
    config,
    probe_host_env,
    request.provider_id,
    ws_folder,
  )
  if !chosen.effective_allowed_mutations.contains(requested_policy_dto) {
    raise Refusal(
      "Mutation policy \{@debug.to_string(requested_policy_dto)} is not allowed for provider '\{chosen.id}' under trusted configuration.",
    )
  }
  let provider_id = @agents_core.ProviderId(chosen.id) catch {
    _ => abort("built-in provider id is valid")
  }
  let mutation_policy = mutation_policy_from_dto(requested_policy_dto)
  let capabilities = @agents_core.CapabilitySet(
    stream_granularity=match chosen.declared_capabilities.stream_granularity {
      TokenDeltas => TokenDeltas
      ItemUpdates => ItemUpdates
      CompletedOnly => CompletedOnly
    },
    can_resume=chosen.declared_capabilities.can_resume,
    structured_output=chosen.declared_capabilities.structured_output,
    allowed_mutations=ReadOnlyArray::from_array(
      chosen.effective_allowed_mutations.map(mutation_policy_from_dto),
    ),
    transport=LocalCli,
  )
  let effective_ceiling : @agents_core.MutationPolicy = {
    let mut best : @agents_core.MutationPolicy = ReadOnly
    for p in chosen.effective_allowed_mutations {
      let mp = mutation_policy_from_dto(p)
      if mp.rank() > best.rank() {
        best = mp
      }
    }
    best
  }
  let turn_id = @agents_core.TurnId("turn-1") catch {
    _ => abort("turn-1 is valid")
  }
  let (model, effort) = chosen.turn_options(request.model, request.effort)
  let working_dir = @agents_core.WorkingDir(ws_folder.to_string()) catch {
    err => raise Refusal("Invalid working directory: \{@debug.to_string(err)}")
  }
  let subject_target = subject_ref_from_target_dto(target_dto, workspace_id)
  let (context, authoring_snap_opt, form_assist_snap_opt) = match
    (assist_form_target, assist_ws_ref, verified_assist_scratch) {
    (Some(form), Some(ws_ref), Some(scratch)) => {
      let (live_ctx, fa_snap) = self.prepare_assist_form_turn(
        form, ws_ref, ws_folder, workspace_id, prompt, scratch,
      )
      (live_ctx, None, Some(fa_snap))
    }
    _ => {
      let (ctx, a_snap) = self.prepare_authoring_turn(
        action,
        subject_target,
        target_dto,
        prompt,
        workspace_id,
        ws_folder,
        mutation_policy,
        None,
        advisory_paths,
        allow_finding_refresh=false,
      )
      (ctx, Some(a_snap), None)
    }
  }
  let orientation = self.agent_orientation(
    workspace_ref,
    ws_folder,
    advisory_paths,
    view=request.view_context,
  )
  // Serialize start idempotency lookup + initial session commit both within
  // this instance and across instances sharing the session store so concurrent
  // retries with the same `client_request_id` cannot create duplicate sessions.
  self.agents.start_mutex.acquire()
  defer self.agents.start_mutex.release()
  let store_start_lock : @fs.File? = match
    (client_request_id, self.agents.resolved_store_dir.val) {
    (Some(_), Some(dir)) =>
      Some(acquire_store_start_lock(dir, self.folder.platform()))
    _ => None
  }
  defer (if store_start_lock is Some(f) { f.close() })
  let mut resume_partial_sid : String? = None
  if client_request_id is Some(cid) {
    match
      self.agents.find_session_by_start_request_id(
        store,
        cid,
        action.as_id(),
        start_request_digest,
      ) {
      CompletedStart(existing) => return existing
      PartialStartNeedsTurn(session_id=partial_sid) =>
        resume_partial_sid = Some(partial_sid)
      NoExistingSession => ()
    }
  }
  let (session_id, sid_str) = match resume_partial_sid {
    Some(existing_sid) => {
      let typed = @agents_core.SessionId(existing_sid) catch {
        _ => self.agents.new_session_id()
      }
      (typed, existing_sid)
    }
    None => {
      let fresh = self.agents.new_session_id()
      (fresh, fresh.as_string())
    }
  }
  let lock = self.agents.session_lock(sid_str)
  lock.acquire()
  defer lock.release()
  let initial = self.agents.load_session(store, sid_str)
  let claude_binding = self.bind_agent_connection(initial, chosen, connection)
  let after_start = if initial.state.status() == Uninitialized {
    let (s, _) = self.agents.commit_command(
      store,
      sid_str,
      initial,
      StartSession(
        session_id~,
        provider_id~,
        capabilities~,
        policy_ceiling=effective_ceiling,
        mutation_policy~,
        action_id~,
        target=subject_target,
        target_label=match authoring_snap_opt {
          Some({ link_work: Some(link_work), .. }) =>
            Some(@agents_core.SessionTargetLabel(link_work.title)) catch {
              _ => None
            }
          Some({ repair_records: Some(repair_snap), .. }) =>
            Some(@agents_core.SessionTargetLabel(repair_snap.title)) catch {
              _ => None
            }
          _ => form_assist_snap_opt.bind(s => s.target_label)
        },
        client_request_id~,
        start_request_digest~,
      ),
      claude_binding~,
    )
    s
  } else {
    initial
  }
  let initial_provenance : @agents_core.SessionProvenance = {
    let proof_ref = @agents_core.ContextProofRef("host:fresh:\{sid_str}") catch {
      _ => abort("valid host fresh-context proof")
    }
    let model_desc : @agents_core.ModelDescriptor? = match model {
      Some(m) => Some(@agents_core.ModelDescriptor(provider=provider_id, id=m))
      None => None
    }
    @agents_core.SessionProvenance(
      session_id~,
      provider_id~,
      model?=model_desc,
      context_preparation=FreshContext(proof_ref~),
    )
  }
  // A retry can resume a start that committed provenance before SubmitTurn.
  let after_prov = if after_start.state.provenance() is Some(_) {
    after_start
  } else {
    self.agents.commit_command(
      store,
      sid_str,
      after_start,
      RecordProvenance(provenance=initial_provenance),
    ).0
  }
  let (after_turn, turn_events) = self.agents.commit_command(
    store,
    sid_str,
    after_prov,
    SubmitTurn(
      turn_id~,
      prompt~,
      owner=self.agents.own_turn_owner(),
      client_request_id~,
    ),
    claude_binding=if initial.state.status() == Uninitialized {
      None
    } else {
      claude_binding
    },
  )
  let start_sequence = if turn_events.length() > 0 {
    turn_events[0].0
  } else {
    2L
  }
  let turn_req = @agents_core.TurnRequest(
    turn_id~,
    context~,
    mutation_policy~,
    working_dir~,
    model~,
    effort~,
    stdin_prompt=form_assist_snap_opt is Some(_),
  )
  let effective_mcp_mode = config.trusted.effective_mcp_mode(chosen.id)
  let verifier_opt : (async (FormAssistTurnSnapshot, @agents_core.TurnOutcome) -> (
    String,
    @app.ProductFormAssistOutcome,
  ) noraise)? = if form_assist_snap_opt is Some(_) {
    Some(async fn(snap, out) noraise {
      self.verify_assist_form_turn_outcome(snap, out)
    })
  } else {
    None
  }
  self.agents.spawn_provider_turn(
    store,
    sid_str,
    turn_id,
    after_turn,
    chosen,
    turn_req,
    orientation,
    authoring_snapshot=authoring_snap_opt,
    form_assist_snapshot=form_assist_snap_opt,
    form_assist_verifier=verifier_opt,
    machine=Some(self.machine),
    workspace_ref~,
    mcp_mode=effective_mcp_mode,
  )
  { session_id: sid_str, turn_id: turn_id.as_string(), start_sequence, }
}

///|
async fn App::send_agent_turn(
  self : App,
  request : @app.SendAgentTurnRequest,
) -> @app.SendAgentTurnReply {
  require_live_session(request.session_id)
  guard !self.agents.shutting_down else {
    raise Refusal("Server is shutting down.")
  }
  let sid = request.session_id
  let prompt = @agents_core.PromptText(request.prompt) catch {
    err => raise Refusal("Invalid prompt: \{@debug.to_string(err)}")
  }
  let client_request_id : @agents_core.ClientRequestId? = match
    request.client_request_id {
    Some(raw) =>
      Some(
        @agents_core.ClientRequestId(raw) catch {
          err =>
            raise Refusal("Invalid client_request_id: \{@debug.to_string(err)}")
        },
      )
    None => None
  }
  let store = self.agents.ensure_store()
  let lock = self.agents.session_lock(sid)
  lock.acquire()
  defer lock.release()
  let mut loaded = self.agents.load_session(store, sid)
  if loaded.version is None {
    raise Refusal("Agent session '\{sid}' was not found.")
  }
  if loaded.state.action_id().as_string() == "assist-form" {
    raise Refusal(
      "Action 'assist-form' permits only one turn; start a new Assist form request from the form instead.",
    )
  }
  let ownership = self.agents.reconcile_ownership(store, sid, loaded)
  match ownership {
    LiveForeign(other) =>
      raise AgentOwnedByOtherInstance(
        instance_id=other,
        message="Session '\{sid}' is owned by running instance '\{other}'.",
      )
    Recovered(next_l) => loaded = next_l
    LiveLocal | NotRunning => ()
  }
  // Check idempotency BEFORE refusing `LiveLocal` so a retry of an in-flight
  // turn with the same `client_request_id` returns the existing turn cleanly.
  if client_request_id is Some(cid) {
    match loaded.state.turn_id_for_request(cid) {
      Some(existing_tid) => {
        let seq = find_turn_submitted_sequence(loaded.events, existing_tid)
        return {
          session_id: sid,
          turn_id: existing_tid.as_string(),
          start_sequence: seq,
        }
      }
      None => ()
    }
  }
  if ownership is LiveLocal {
    raise Refusal("Session '\{sid}' already has an active turn.")
  }
  let provider_id_str = match loaded.state.provider_id() {
    Some(pid) => pid.as_string()
    None => raise Refusal("Agent session '\{sid}' has no provider.")
  }
  let raw_ws = workspace_id_of_target(loaded.state.target())
  let (workspace_id, ws_folder) = self.resolve_agent_workspace(raw_ws)
  let config = load_agents_config_from_disk(Some(ws_folder), self.host_env)
  check_trusted_agents_config_errors(config)
  let (advisory_paths, containment_diags) = resolve_advisory_context_paths(
    ws_folder,
    config.advisory.context_paths,
  )
  for msg in containment_diags {
    self.record_diagnostic(
      source=ServerLifecycle,
      severity=Warn,
      name="agents_context_path_refused",
      summary=msg,
    )
  }
  let (chosen, connection) = self.agent_session_provider(
    config,
    self.host_env,
    Some(provider_id_str),
    ws_folder,
  )
  let policy_dto = mutation_policy_to_dto(loaded.state.mutation_policy())
  if !chosen.effective_allowed_mutations.contains(policy_dto) {
    raise Refusal(
      "Mutation policy \{@debug.to_string(policy_dto)} is no longer allowed for provider '\{chosen.id}'.",
    )
  }
  let next_num = loaded.state.turn_count() + 1
  let turn_id = @agents_core.TurnId("turn-\{next_num}") catch {
    _ => abort("turn id must be valid")
  }
  let working_dir = @agents_core.WorkingDir(ws_folder.to_string()) catch {
    err => raise Refusal("Invalid working directory: \{@debug.to_string(err)}")
  }
  let (model, effort) = chosen.turn_options(request.model, request.effort)
  let action_id_str = loaded.state.action_id().as_string()
  let action = match @core.AuthoringAction::parse(action_id_str) {
    Some(a) => a
    None => raise Refusal("Unknown agent authoring action '\{action_id_str}'.")
  }
  let subject_target : @agents_core.SubjectRef = loaded.state
    .target()
    .unwrap_or(Workspace(workspace_id~))
  let target_dto = target_dto_from_subject_ref(subject_target)
  let (context, authoring_snap) = self.prepare_authoring_turn(
    action,
    subject_target,
    target_dto,
    prompt,
    workspace_id,
    ws_folder,
    loaded.state.mutation_policy(),
    loaded.state.worktree_binding(),
    advisory_paths,
    allow_finding_refresh=true,
  )
  let workspace_ref = self.resolve_agent_workspace_ref(workspace_id)
  let orientation = self.agent_orientation(
    workspace_ref, ws_folder, advisory_paths,
  )
  let claude_binding = self.bind_agent_connection(loaded, chosen, connection)
  let before_turn = match
    (loaded.state.session_id(), loaded.state.provider_id()) {
    (Some(existing_sid), Some(existing_pid)) => {
      let model_desc : @agents_core.ModelDescriptor? = match model {
        Some(m) =>
          Some(@agents_core.ModelDescriptor(provider=existing_pid, id=m))
        None => None
      }
      let context_preparation : @agents_core.ContextPreparation = if loaded.state.external_handle()
        is Some(_) {
        InheritedContext(parent_session=Some(existing_sid))
      } else {
        UnknownContext
      }
      let followup_prov = @agents_core.SessionProvenance(
        session_id=existing_sid,
        provider_id=existing_pid,
        model?=model_desc,
        context_preparation~,
      )
      let (updated, _) = self.agents.commit_command(
        store,
        sid,
        loaded,
        RecordProvenance(provenance=followup_prov),
        claude_binding~,
      )
      updated
    }
    _ => loaded
  }
  let (after_turn, turn_events) = self.agents.commit_command(
    store,
    sid,
    before_turn,
    SubmitTurn(
      turn_id~,
      prompt~,
      owner=self.agents.own_turn_owner(),
      client_request_id~,
    ),
  )
  let start_sequence = if turn_events.length() > 0 {
    turn_events[0].0
  } else {
    loaded.summary.last_committed_sequence()
  }
  let turn_req = @agents_core.TurnRequest(
    turn_id~,
    context~,
    mutation_policy=loaded.state.mutation_policy(),
    working_dir~,
    model~,
    effort~,
    external_handle=loaded.state.external_handle(),
    worktree_binding=loaded.state.worktree_binding(),
  )
  let effective_mcp_mode = config.trusted.effective_mcp_mode(chosen.id)
  self.agents.spawn_provider_turn(
    store,
    sid,
    turn_id,
    after_turn,
    chosen,
    turn_req,
    orientation,
    authoring_snapshot=Some(authoring_snap),
    workspace_ref~,
    mcp_mode=effective_mcp_mode,
  )
  { session_id: sid, turn_id: turn_id.as_string(), start_sequence, }
}

///|
async fn App::cancel_agent_session(
  self : App,
  request : @app.CancelAgentSessionRequest,
) -> @app.CancelAgentSessionReply {
  require_live_session(request.session_id)
  let sid = request.session_id
  let store = self.agents.ensure_store()
  let lock = self.agents.session_lock(sid)
  lock.acquire()
  defer lock.release()
  let mut loaded = self.agents.load_session(store, sid)
  if loaded.version is None {
    raise Refusal("Agent session '\{sid}' was not found.")
  }
  match self.agents.reconcile_ownership(store, sid, loaded) {
    LiveForeign(other) =>
      raise AgentOwnedByOtherInstance(
        instance_id=other,
        message="Session '\{sid}' is owned by running instance '\{other}'.",
      )
    Recovered(next_l) =>
      return {
        session_id: sid,
        turn_id: None,
        status: session_status_to_dto(next_l.state.status()),
      }
    NotRunning =>
      return {
        session_id: sid,
        turn_id: None,
        status: session_status_to_dto(loaded.state.status()),
      }
    LiveLocal => ()
  }
  let active_tid = loaded.state.active_turn_id()
  if active_tid is Some(tid) {
    if loaded.state.status() == Running {
      let (next_l, _) = self.agents.commit_command(
        store,
        sid,
        loaded,
        RequestCancel(turn_id=tid),
      )
      loaded = next_l
    }
    if self.agents.active_turns.get(sid) is Some(active) {
      active.request_cancel()
    }
  }
  {
    session_id: sid,
    turn_id: active_tid.map(t => t.as_string()),
    status: session_status_to_dto(loaded.state.status()),
  }
}

///|
/// Replays committed events strictly after `after_sequence` and tails live
/// commits in monotonic sequence order until the turn's terminal event arrives
/// (or the server stops).
async fn AgentService::stream_session_events(
  self : AgentService,
  session_id : String,
  after~ : Int64,
  turn_id~ : String? = None,
  emit : async (@app.AgentSessionEvent) -> Unit,
) -> Unit {
  require_live_session(session_id)
  let store = self.ensure_store()
  // Confirm session exists before opening stream.
  let initial = self.load_session(store, session_id)
  if initial.version is None {
    raise Refusal("Agent session '\{session_id}' was not found.")
  }
  let cond = @cond_var.Cond()
  self.add_waiter(session_id, cond)
  defer self.remove_waiter(session_id, cond)
  let mut cursor = after
  for ;; {
    let loaded = self.load_session(store, session_id)
    let mut saw_terminal = false
    for pair in loaded.events {
      if pair.0 > cursor {
        cursor = pair.0
        match session_event_to_wire(session_id, pair.0, pair.1) {
          Some(wire) => {
            emit(wire)
            if is_terminal_wire_event(wire, turn_id) {
              saw_terminal = true
              break
            }
          }
          None => ()
        }
      }
    }
    if saw_terminal {
      return
    }
    // Check if target turn (or session) is already terminal without any more live work.
    let turn_already_done = match turn_id {
      Some(wanted) => {
        let mut done = false
        for t in loaded.transcript.turns() {
          if t.turn_id().as_string() == wanted {
            match t.status() {
              Completed | Failed(_) | Cancelled | Interrupted(_) => done = true
              Active | Cancelling => ()
            }
          }
        }
        done
      }
      None =>
        match loaded.state.status() {
          Ready | Failed | Closed => true
          Uninitialized | Running | Cancelling => false
        }
    }
    if turn_already_done || self.shutting_down {
      return
    }
    // Wait for the next committed event notification (with 150ms fallback poll
    // so cross-instance shared-store readers also observe commits promptly).
    let waited : Unit? = @async.with_timeout_opt(150, () => cond.wait()) catch {
      _ => None
    }
    ignore(waited)
  }
}
