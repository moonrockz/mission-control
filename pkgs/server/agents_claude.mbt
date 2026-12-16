///|
/// The private event header binds the session to its launcher and, when
/// available, its account. Neither value is part of the public transcript.
#derive(Eq)
priv struct AgentClaudeBinding {
  route : String
  profile : String?
}

///|
fn AgentClaudeBinding::metadata(
  self : AgentClaudeBinding,
) -> @eventing.EventMetadata {
  let custom = { "claude_route": self.route }
  if self.profile is Some(id) {
    custom["claude_profile"] = id
  }
  @eventing.EventMetadata(custom~)
}

///|
priv struct AgentClaudeConnection {
  binding : AgentClaudeBinding
  choice : @app.ClaudeMethod?
}

///|
/// Hash the effective route selectors in a fixed order. Credential values,
/// CLI login state, the model for this turn and Assist choices stay out.
fn agent_claude_route(
  host : @core.HostEnv,
  exe : @agent_common.AbsoluteExecutable,
  config : @agent_claude.ClaudeProviderConfig,
  bare : Bool,
) -> String {
  let candidates : Map[String, String] = Map([])
  for (name, value) in host.env_vars {
    let key = name.to_upper()
    match key {
      "ANTHROPIC_API_KEY"
      | "ANTHROPIC_AUTH_TOKEN"
      | "CLAUDE_CODE_OAUTH_TOKEN"
      | "AWS_ACCESS_KEY_ID"
      | "AWS_SECRET_ACCESS_KEY"
      | "AWS_SESSION_TOKEN"
      | "AWS_BEARER_TOKEN_BEDROCK" => candidates[name] = "present"
      "HOME"
      | "USERPROFILE"
      | "CLAUDE_CONFIG_DIR"
      | "ANTHROPIC_BASE_URL"
      | "AWS_REGION"
      | "AWS_DEFAULT_REGION"
      | "AWS_PROFILE"
      | "AWS_DEFAULT_PROFILE"
      | "AWS_CONFIG_FILE"
      | "AWS_SHARED_CREDENTIALS_FILE"
      | "AWS_ROLE_ARN"
      | "ANTHROPIC_VERTEX_PROJECT_ID"
      | "CLOUD_ML_REGION" => candidates[name] = value
      _ =>
        if key.has_prefix("CLAUDE_CODE_USE_") ||
          key.has_prefix("AWS_ENDPOINT_URL") ||
          (key.has_prefix("ANTHROPIC_") && key.has_suffix("_BASE_URL")) {
          candidates[name] = value
        }
    }
  }
  let child = @agent_common.build_child_env(
    candidates,
    config.env_passthrough(),
    agent_host_platform(host.platform),
  )
  let keys = child.keys().collect()
  keys.sort()
  let selectors : Map[String, Json] = Map([])
  for key in keys {
    selectors[key] = Json::string(child[key])
  }
  let distro = host.env_vars
    .iter()
    .find_first(pair => pair.0 == "WSL_DISTRO_NAME")
  let route : Json = {
    "platform": match host.platform {
      Linux => "linux"
      MacOs => "macos"
      Windows => "windows"
    },
    "wsl": ToJson::to_json(distro.map(pair => pair.1)),
    "executable": Json::string(exe.as_string()),
    "bare": Json::boolean(bare),
    "args": ToJson::to_json(config.extra_args()),
    "passthrough": ToJson::to_json(config.env_passthrough()),
    "selectors": Json::object(selectors),
  }
  intake_hash(route.stringify())
}

///|
/// A pre-upgrade session used the trusted launcher. It can acquire its
/// first durable account ID without a route change. Once bound, no later
/// turn can replace or remove that account, including a partial start retry.
async fn App::bind_agent_connection(
  self : App,
  session : LoadedSession,
  provider : ProbedBuiltInProvider,
  connection : AgentClaudeConnection?,
) -> AgentClaudeBinding? raise Refusal {
  let changed = Refusal(
    "The Claude Code connection changed. Restore the original account and host or start a new session.",
  )
  if session.state.provider_id() is Some(id) && id.as_string() != provider.id {
    raise Refusal(
      "The original session uses a different provider. Start a new session.",
    )
  }
  guard connection is Some(current) else { return None }
  // Probes and context preparation can yield while the account changes.
  // Check the selected profile again under the session lock before commit.
  let (choice, profile) = self.claude_account_profile()
  guard choice.unwrap_or(ExistingConnection) ==
    current.choice.unwrap_or(ExistingConnection) &&
    (current.binding.profile is None || current.binding.profile == profile) else {
    raise changed
  }
  let binding = { ..current.binding, profile, }
  match session.claude_binding {
    None => {
      if session.state.status() != Uninitialized && choice is Some(ApiKey) {
        raise changed
      }
      Some(binding)
    }
    Some(previous) if previous == binding => None
    Some(previous) if previous.profile is None &&
      previous.route == binding.route => Some(binding)
    Some(_) => raise changed
  }
}

///|
/// Reject conflicts before submitting a prompt. Never strip a competing
/// credential to make the requested choice appear available.
fn require_agent_api_key(host : @core.HostEnv) -> Unit raise Refusal {
  let mut found = false
  for (name, value) in host.env_vars {
    let key = name.to_upper()
    if key == "ANTHROPIC_API_KEY" && name == key && !found {
      guard !value.trim().is_empty() && value.trim() == value[:] else {
        raise Refusal(
          "Check ANTHROPIC_API_KEY in the server environment and restart the server.",
        )
      }
      found = true
    } else if key
      is ("ANTHROPIC_API_KEY"
      | "ANTHROPIC_AUTH_TOKEN"
      | "ANTHROPIC_CUSTOM_HEADERS"
      | "CLAUDE_CODE_OAUTH_TOKEN"
      | "CLAUDE_CODE_API_KEY_HELPER"
      | "AWS_BEARER_TOKEN_BEDROCK") ||
      key.has_prefix("CLAUDE_CODE_USE_") ||
      (key.has_prefix("ANTHROPIC_") && key.has_suffix("_BASE_URL")) {
      raise Refusal(
        "The API key conflicts with another Claude Code connection. Review the server environment and account default.",
      )
    }
  }
  guard found else {
    raise Refusal(
      "The selected Claude Code connection requires ANTHROPIC_API_KEY in the server environment.",
    )
  }
}

///|
/// Agents and Studio use the same account default. A trusted inherited
/// connection keeps its ordinary arguments and environment, even if there
/// is no API key. Only an explicit API selection requires bare mode.
async fn App::agent_session_provider(
  self : App,
  config : @core.AgentsConfigResult,
  host : @core.HostEnv,
  requested : String?,
  workspace : @core.FolderPath,
) -> (ProbedBuiltInProvider, AgentClaudeConnection?) raise Refusal {
  let preferred = config.effective_preferred_provider()
  let (choice, profile) = if (requested is Some(id) && id != "claude") ||
    !config.trusted.provider("claude").enabled {
    (None, None)
  } else {
    self.claude_account_profile()
  }
  // A failed check of an explicit Claude connection must not select Codex.
  let provider_id = if requested is None &&
    choice is Some(_) &&
    preferred is (None | Some("claude")) {
    Some("claude")
  } else {
    requested
  }
  let external = Refusal(
    "Mission Control cannot verify a subscription login for this session. Use your own Claude Code session if permitted or change the account default.",
  )
  if provider_id == Some("claude") {
    match choice {
      Some(Subscription) => raise external
      Some(ApiKey) => require_agent_api_key(self.host_env)
      _ => ()
    }
  }
  let bare = choice is Some(ApiKey)
  let probed = probe_builtin_providers_internal(config, host, require_bare=bare)
  let chosen = pick_provider_for_session(probed, provider_id, preferred)
  let exe = match chosen.availability {
    Available(executable~, ..) => executable
    NotFound =>
      raise Refusal("Agent provider '\{chosen.id}' executable was not found.")
    Disabled =>
      raise Refusal(
        "Agent provider '\{chosen.id}' is disabled in trusted configuration.",
      )
    Unusable(..) if bare && chosen.id == "claude" =>
      raise Refusal(
        "The API key connection requires a compatible Claude Code launcher with --bare support.",
      )
    Unusable(reason~) =>
      raise Refusal("Agent provider '\{chosen.id}' is unusable: \{reason}")
  }
  guard chosen.claude_config is Some(launcher) else { return (chosen, None) }
  let provider = match choice {
    None | Some(ExistingConnection) => chosen
    Some(Subscription) => raise external
    Some(ApiKey) => {
      if provider_id is None {
        require_agent_api_key(self.host_env)
      }
      let roots = self.projects.registered_roots().iter().collect()
      push_unique_folder(roots, workspace)
      guard setup_unmanaged_host(
        self.host_env,
        ReadOnlyArray::from_array(roots),
      ) else {
        raise Refusal(
          "Cannot verify the Claude Code policy for API key use. Check with your administrator.",
        )
      }
      let args = launcher.extra_args().iter().collect()
      if args
        .iter()
        .any(arg => arg.has_prefix("--bare=") || arg.has_prefix("--no-bare")) {
        raise Refusal(
          "The trusted Claude Code arguments conflict with the API key connection.",
        )
      }
      if !args.contains("--bare") {
        args.push("--bare")
      }
      let api = @agent_claude.ClaudeProviderConfig(
        enabled=launcher.enabled(),
        executable_override=launcher.executable_override(),
        extra_args=ReadOnlyArray::from_array(args),
        env_passthrough=launcher.env_passthrough(),
        grace_ms=launcher.grace_ms(),
        probe_timeout_ms=launcher.probe_timeout_ms(),
      )
      { ..chosen, claude_config: Some(api), }
    }
  }
  let binding = {
    route: agent_claude_route(host, exe, launcher, bare),
    profile,
  }
  (provider, Some({ binding, choice, }))
}
