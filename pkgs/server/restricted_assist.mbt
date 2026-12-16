///|
/// Only the prompt may include selected data. Schema and system context
/// are static instructions from the server and go into the argument list.
priv struct RestrictedAssistInput {
  prompt : Json
  system_context : String
  schema : Json
}

///|
/// No path, credential, user data or provider output crosses this boundary.
priv enum AssistUnavailable {
  MissingCredential
  UnsupportedEndpoint
  UntrustedConfig
  HostPolicy
  UnsafeStorage
  MissingExecutable
  UnsupportedProvider
  RequestCancelled
  RequestTimedOut
  Authentication
  Network
  Quota
  Billing
  NoAnswer
  ProviderFailed
}

///|
fn AssistUnavailable::notice(self : AssistUnavailable) -> String {
  let reason = match self {
    MissingCredential =>
      "The server has no Anthropic API key. Check its environment."
    UnsupportedEndpoint =>
      "The server specifies an unsupported Anthropic endpoint."
    UntrustedConfig => "Check the trusted read-only Claude Code configuration."
    HostPolicy =>
      "This host has managed policy or the server cannot verify its absence."
    UnsafeStorage =>
      "The server could not prepare a private folder outside the project."
    MissingExecutable =>
      "Install native Claude Code outside the repository. Assistance requires all tools disabled."
    UnsupportedProvider =>
      "Check that native Claude Code supports disabling tools, discovery and session storage."
    RequestCancelled => "Request cancelled."
    RequestTimedOut =>
      "The provider timed out. Check the sources before you try again."
    Authentication =>
      "Claude Code rejected the API credential. Check the server environment."
    Network =>
      "Claude Code reported a connection failure. Check network access."
    Quota => "Claude Code reported a rate limit. Try again later."
    Billing => "Claude Code reported a billing problem. Check the API account."
    NoAnswer => "The provider returned no usable answer."
    ProviderFailed => "Claude Code could not finish the request."
  }
  reason + " You can continue manually."
}

///|
fn restricted_env(folder : @core.FolderPath) -> Map[String, String] {
  let env = match folder.platform() {
    Windows => assist_windows_env()
    Linux | MacOs => Map([("PATH", "/usr/bin:/bin")])
  }
  for
    key in ["HOME", "USERPROFILE", "TMPDIR", "TEMP", "TMP", "CLAUDE_CONFIG_DIR"] {
    env[key] = folder.to_string()
  }
  if folder.platform() is Windows {
    env["APPDATA"] = folder.to_string()
    env["LOCALAPPDATA"] = folder.to_string()
  }
  env
}

///|
fn RestrictedAssistInput::turn(
  self : RestrictedAssistInput,
  working_dir : @agents_core.WorkingDir,
  model : String?,
) -> @agents_core.TurnRequest raise Refusal {
  let text = self.prompt.stringify()
  guard @utf8.encode(text).length() <= 65536 else {
    raise Refusal("Choose fewer sources and try again.")
  }
  try {
    let context = @agents_core.ContextPacket(
      action_id=@agents_core.ActionId("assist-restricted"),
      target=Workspace(workspace_id="assist"),
      prompt=@agents_core.PromptText(text),
      system_context=self.system_context,
      output_schema=Some(self.schema),
    )
    @agents_core.TurnRequest(
      turn_id=@agents_core.TurnId("assist"),
      context~,
      mutation_policy=ReadOnly,
      working_dir~,
      stdin_prompt=true,
      model=match model {
        Some(name) => Some(@agents_core.ModelName(name))
        None => None
      },
    )
  } catch {
    _ => raise Refusal("Check the read-only provider and selected sources.")
  }
}

///|
fn restricted_config(
  config : @core.AgentsConfigResult,
  existing~ : Bool = false,
) -> Bool {
  let provider = config.trusted.provider("claude")
  !config.has_errors() &&
  provider.enabled &&
  provider.extra_args.is_empty() &&
  (
    provider.env_passthrough.is_empty() ||
    (
      existing &&
      provider.env_passthrough
      .iter()
      .all(k => {
        k
        is ("AWS_PROFILE"
        | "AWS_SESSION_TOKEN"
        | "AWS_SECRET_ACCESS_KEY"
        | "AWS_ACCESS_KEY_ID"
        | "AWS_REGION"
        | "ANTHROPIC_MODEL"
        | "CLAUDE_CODE_USE_BEDROCK"
        | "AWS_EC2_METADATA_DISABLED")
      })
    )
  ) &&
  !(config.trusted.effective_mcp_mode("claude") is Required) &&
  @core.effective_allowed_mutations(
    [ReadOnly],
    config.trusted.max_mutation_policy,
    provider.max_mutation_policy,
  ).contains(ReadOnly)
}

///|
async fn App::restricted_assist(
  self : App,
  workspace : @app.WorkspaceRef?,
  active : ActiveAgentTurn,
  input : RestrictedAssistInput?,
  recheck : async () -> Unit raise Refusal,
  existing~ : Bool = false,
) -> Json? raise Refusal {
  match
    self.restricted_assist_result(workspace, active, input, recheck, existing~) {
    Ok(result) => result
    Err(problem) => raise Refusal(problem.notice())
  }
}

///|
/// Probe without credentials. Use another fresh directory for the turn.
/// Do not start a general session, register tools or read orientation.
async fn App::restricted_assist_result(
  self : App,
  workspace : @app.WorkspaceRef?,
  active : ActiveAgentTurn,
  input : RestrictedAssistInput?,
  recheck : async () -> Unit raise Refusal,
  existing~ : Bool = false,
) -> Result[Json?, AssistUnavailable] raise Refusal {
  let host = self.host_env
  let platform = agent_host_platform(host.platform)
  if host.env_vars
    .iter()
    .any(pair => pair.0.to_upper() == "ANTHROPIC_BASE_URL" && !pair.1.is_empty()) {
    return Err(UnsupportedEndpoint)
  }
  let route = if existing {
    match self.claude_existing_route() {
      Ok(route) if !route.guided => Some(route)
      Ok(_) =>
        raise Refusal("Use the reviewed external transfer for this connection.")
      Err(reason) => raise Refusal(reason)
    }
  } else {
    if host.env_vars
      .iter()
      .any(pair => {
        pair.0.to_upper()
        is ("CLAUDE_CODE_USE_BEDROCK"
        | "CLAUDE_CODE_USE_VERTEX"
        | "CLAUDE_CODE_USE_FOUNDRY"
        | "ANTHROPIC_AUTH_TOKEN") &&
        !pair.1.is_empty()
      }) {
      raise Refusal(
        "Check conflicting routes in Claude Code settings. No request was sent.",
      )
    }
    if !host.env_vars
      .iter()
      .any(pair => pair.0 == "ANTHROPIC_API_KEY" && !pair.1.trim().is_empty()) {
      return Err(MissingCredential)
    }
    None
  }
  let config = load_agents_config_from_disk(None, host)
  guard restricted_config(config, existing~) else {
    return Err(UntrustedConfig)
  }
  let provider = config.trusted.provider("claude")
  let roots = self.projects.registered_roots().iter().collect()
  if workspace is Some(ws) {
    let root = self.resolve_workspace_root(ws)
    for
      dir in collect_protected_roots_for_workspace(
        self.machine,
        ws.workspace,
        root,
        host,
      ) {
      push_unique_folder(roots, dir)
    }
  }
  let protected_dirs = ReadOnlyArray::from_array(roots)
  guard setup_unmanaged_host(host, protected_dirs) else {
    return Err(HostPolicy)
  }
  let server = @core.FolderPath(self.folder.path(), host.platform) catch {
    _ => return Err(UnsafeStorage)
  }
  let store = @core.resolve_agent_sessions_dir(config, self.folder)
  guard verify_assist_storage_and_scratch_on_machine(
      self.machine,
      store.to_string(),
      server,
      agent_env_map(host),
      protected_dirs,
    )
    is Ok(scratch) &&
    (self.random)(16) is Some(nonce) else {
    return Err(UnsafeStorage)
  }
  let executable = @agent_common.find_executable(
    provider.command.unwrap_or("claude"),
    agent_env_map(host),
    platform,
  ) catch {
    _ => return Err(MissingExecutable)
  }
  guard executable is Some(exe) else { return Err(MissingExecutable) }
  let program = @core.FolderPath(exe.as_string(), host.platform) catch {
    _ => return Err(UnsupportedProvider)
  }
  guard !(program.volume() is Share(..)) &&
    self.machine.real_path(program) is Resolved(real) &&
    !protected_dirs
    .iter()
    .any(root => root.contains(real) || root.contains(program)) &&
    (assist_native_program(real) catch { _ => false }) else {
    return Err(UnsupportedProvider)
  }
  let modified = @fs.mtime(real.to_string(), follow_symlink=false) catch {
    _ => return Err(UnsupportedProvider)
  }
  let changed = @fs.ctime(real.to_string(), follow_symlink=false) catch {
    _ => return Err(UnsupportedProvider)
  }
  guard reverify_assist_scratch_on_machine(self.machine, scratch) is Ok(_) else {
    return Err(UnsafeStorage)
  }
  let base = scratch.safe_scratch_dir()
  let suffix = @runs.sha256_hex(nonce)
  let probe = base.child("probe-" + suffix)
  let dir = base.child("turn-" + suffix)
  ensure_private_folder(base.to_string()) catch {
    _ => return Err(UnsafeStorage)
  }
  @fs.mkdir(probe.to_string(), permission=0o700) catch {
    _ => return Err(UnsafeStorage)
  }
  defer (remove_tree(probe) catch { _ => () })
  guard self.machine.real_path(probe) is Resolved(actual) &&
    probe.same_folder(actual) &&
    restrict_assist_directory(probe, protected_dirs) else {
    return Err(UnsafeStorage)
  }
  if active.cancel_requested.val || self.agents.shutting_down {
    return Err(RequestCancelled)
  }
  let cfg = @agent_claude.ClaudeProviderConfig(
    executable_override=Some(real.to_string()),
    env_passthrough=if existing {
      [
        "CLAUDE_CODE_USE_BEDROCK", "AWS_REGION", "AWS_ACCESS_KEY_ID", "AWS_SECRET_ACCESS_KEY",
        "AWS_SESSION_TOKEN", "AWS_EC2_METADATA_DISABLED", "ANTHROPIC_MODEL",
      ]
    } else {
      []
    },
  )
  let availability = @agent_claude.probe_claude(
    cfg,
    restricted_env(probe),
    platform,
    setup_dir=@agents_core.WorkingDir(probe.to_string()),
  ) catch {
    _ => return Err(UnsupportedProvider)
  }
  guard availability is Available(..) else { return Err(UnsupportedProvider) }
  guard input is Some(packet) else { return Ok(None) }
  let working_dir = @agents_core.WorkingDir(dir.to_string()) catch {
    _ => return Err(UnsafeStorage)
  }
  let turn = packet.turn(
    working_dir,
    match route {
      Some(r) => Some(r.model)
      None => provider.model
    },
  )
  guard setup_unmanaged_host(host, protected_dirs) else {
    return Err(HostPolicy)
  }
  let latest = load_agents_config_from_disk(None, host)
  guard restricted_config(latest, existing~) && latest.trusted == config.trusted else {
    return Err(UntrustedConfig)
  }
  guard reverify_assist_scratch_on_machine(self.machine, scratch) is Ok(_) else {
    return Err(UnsafeStorage)
  }
  @fs.mkdir(dir.to_string(), permission=0o700) catch {
    _ => return Err(UnsafeStorage)
  }
  defer (remove_tree(dir) catch { _ => () })
  guard self.machine.real_path(dir) is Resolved(current) &&
    dir.same_folder(current) &&
    restrict_assist_directory(dir, protected_dirs) else {
    return Err(UnsafeStorage)
  }
  guard self.machine.real_path(program) is Resolved(pinned) &&
    real.same_folder(pinned) &&
    ((@fs.ctime(real.to_string(), follow_symlink=false) == changed &&
    @fs.mtime(real.to_string(), follow_symlink=false) == modified) catch {
      _ => false
    }) else {
    return Err(UnsupportedProvider)
  }
  let env = restricted_env(dir)
  match route {
    Some(r) => r.apply(host, env)
    None => {
      guard host.env_vars
        .iter()
        .find_first(pair => pair.0 == "ANTHROPIC_API_KEY")
        is Some(key) else {
        return Err(MissingCredential)
      }
      env[key.0] = key.1
    }
  }
  let runner = @agent_claude.ClaudeCliProvider(
    availability~,
    config=cfg,
    env_vars=env,
    platform~,
  ) catch {
    _ => return Err(UnsupportedProvider)
  }
  // Windows directory protection may have waited on a separate ACL process.
  // Authorize the live sources after all probes, immediately before dispatch.
  recheck()
  if active.cancel_requested.val || self.agents.shutting_down {
    return Err(RequestCancelled)
  }
  let cancel_signal : async () -> Unit = () => {
    ignore(
      @async.with_timeout_opt(40000, () => {
        while !active.cancel_requested.val {
          active.cancel_signal.wait()
        }
      }),
    )
  }
  let mut problem : AssistUnavailable? = None
  let outcome = runner.run_turn_with_cancel(
    turn,
    _ => (),
    cancel_signal~,
    on_spawn=pid => self.agents.children.register(ClaudeCode, pid, (self.now)()),
    on_assist_error=reason => {
      problem = Some(
        match reason {
          Authentication => Authentication
          Network => Network
          Quota => Quota
          Billing => Billing
          Unknown => ProviderFailed
        },
      )
    },
  ) catch {
    _ => return Err(ProviderFailed)
  }
  if active.cancel_requested.val || self.agents.shutting_down {
    return Err(RequestCancelled)
  }
  if outcome.status() is Cancelled {
    return Err(RequestTimedOut)
  }
  guard outcome.status() is Completed else {
    if existing &&
      problem
      is (Some(Authentication) | Some(Billing) | Some(ProviderFailed) | None) {
      raise Refusal(
        "Bedrock request failed. Check AWS session validity, IAM access, model and region in Claude Code settings.",
      )
    }
    return Err(problem.unwrap_or(ProviderFailed))
  }
  guard outcome.structured_output() is Some(output) else {
    return Err(NoAnswer)
  }
  guard setup_unmanaged_host(host, protected_dirs) else {
    return Err(HostPolicy)
  }
  let final_config = load_agents_config_from_disk(None, host)
  guard restricted_config(final_config, existing~) &&
    final_config.trusted == config.trusted else {
    return Err(UntrustedConfig)
  }
  recheck()
  if active.cancel_requested.val || self.agents.shutting_down {
    return Err(RequestCancelled)
  }
  Ok(Some(output))
}
