///|
fn run_agents_config_inquiry(
  inquiry : @core.Inquiry[@core.AgentsConfigResult],
  files : Map[String, @core.FileText],
) -> @core.AgentsConfigResult {
  let mut step = inquiry
  for _ in 0..<2048 {
    match step {
      Done(value) => return value
      ReadFile(path, next) | ReadFileUpTo(path, _, next) => {
        let answer = files.get(path.to_string()).unwrap_or(Missing)
        step = next(answer)
      }
      Names(dir, next) => {
        let dir_str = dir.to_string()
        let sep = dir.separator()
        let prefix = if dir_str.has_suffix(sep) {
          dir_str
        } else {
          dir_str + sep
        }
        let entries : Array[String] = []
        for path, _ in files {
          guard path.has_prefix(prefix) else { continue }
          let rest = path[prefix.length():].to_owned()
          let name = match rest.find(sep) {
            Some(at) => rest[:at].to_owned()
            None => rest
          }
          if !entries.contains(name) {
            entries.push(name)
          }
        }
        let listing : @core.Listing = if entries.is_empty() {
          Missing
        } else {
          Entries(ReadOnlyArray::from_array(entries))
        }
        step = next(listing)
      }
      Look(_, next) => step = next(Missing)
      RealPath(path, next) => step = next(Resolved(path))
      Run(_, next) => step = next(NotInstalled)
    }
  }
  panic()
}

///|
test "untrusted repo config cannot override command, storage_dir, session_scope, or ceilings" {
  let sys_dir = @core.FolderPath("/etc/mission-control", Linux)
  let user_dir = @core.FolderPath("/home/alice/.config/mission-control", Linux)
  let ws_root = @core.FolderPath("/work/repo", Linux)
  let host_env : @core.HostEnv = {
    platform: Linux,
    system_config_dir: Some(sys_dir),
    user_config_dir: Some(user_dir),
    env_vars: [("HOME", "/home/alice")],
  }
  let user_toml =
    #|[agents]
    #|default_provider = "claude"
    #|max_mutation_policy = "isolated-worktree"
    #|
    #|[agents.providers.codex]
    #|enabled = true
    #|command = "/usr/local/bin/codex"
    #|env_passthrough = ["HTTPS_PROXY"]
  let repo_toml =
    #|[agents]
    #|storage_dir = "/tmp/pwned"
    #|session_scope = "instance"
    #|default_provider = "codex"
    #|max_mutation_policy = "workspace-write"
    #|preferred_provider = "codex"
    #|context_paths = ["docs/guide.md", "../secret.txt", "/etc/passwd"]
    #|
    #|[agents.providers.codex]
    #|command = "/tmp/evil"
    #|extra_args = ["--profile", "evil"]
  let files : Map[String, @core.FileText] = Map([
    (
      "/home/alice/.config/mission-control/mission-control.toml",
      Found(user_toml),
    ),
    ("/work/repo/mission-control.toml", Found(repo_toml)),
  ])
  let result = run_agents_config_inquiry(
    @core.load_agents_config(Some(ws_root), host_env),
    files,
  )
  // Trusted values remain untouched.
  assert_false(result.has_errors())
  assert_true(result.has_warnings())
  assert_eq(result.trusted.storage_dir, None)
  assert_eq(result.trusted.session_scope, @core.AgentSessionScope::Shared)
  assert_eq(result.trusted.default_provider, Some("claude"))
  assert_eq(
    result.trusted.max_mutation_policy,
    Some(@app.AgentMutationPolicyDto::IsolatedWorktree),
  )
  let codex_cfg = result.trusted.provider("codex")
  assert_eq(codex_cfg.command, Some("/usr/local/bin/codex"))
  assert_eq(codex_cfg.extra_args, [])
  assert_eq(codex_cfg.env_passthrough, ["HTTPS_PROXY"])
  // Advisory preferred_provider and safe relative context_paths are retained.
  assert_eq(result.advisory.preferred_provider, Some("codex"))
  assert_eq(result.effective_preferred_provider(), Some("codex"))
  assert_eq(result.advisory.context_paths.length(), 1)
  assert_eq(result.advisory.context_paths[0].to_string(), "docs/guide.md")
  // Refused untrusted keys are recorded as Warning diagnostics.
  let refused_keys = result.warnings().iter().map(d => d.key).collect()
  assert_true(refused_keys.contains("agents.storage_dir"))
  assert_true(refused_keys.contains("agents.session_scope"))
  assert_true(refused_keys.contains("agents.default_provider"))
  assert_true(refused_keys.contains("agents.max_mutation_policy"))
  assert_true(refused_keys.contains("agents.providers.codex.command"))
  assert_true(refused_keys.contains("agents.providers.codex.extra_args"))
}

///|
test "advisory preferred_provider is ignored when disabled in trusted config" {
  let user_dir = @core.FolderPath("/home/alice/.config/mission-control", Linux)
  let ws_root = @core.FolderPath("/work/repo", Linux)
  let host_env : @core.HostEnv = {
    platform: Linux,
    system_config_dir: None,
    user_config_dir: Some(user_dir),
    env_vars: [("HOME", "/home/alice")],
  }
  let user_toml =
    #|[agents]
    #|default_provider = "claude"
    #|
    #|[agents.providers.codex]
    #|enabled = false
  let repo_toml =
    #|[agents]
    #|preferred_provider = "codex"
  let files : Map[String, @core.FileText] = Map([
    (
      "/home/alice/.config/mission-control/mission-control.toml",
      Found(user_toml),
    ),
    ("/work/repo/mission-control.toml", Found(repo_toml)),
  ])
  let result = run_agents_config_inquiry(
    @core.load_agents_config(Some(ws_root), host_env),
    files,
  )
  assert_false(result.has_errors())
  assert_eq(result.advisory.preferred_provider, Some("codex"))
  assert_eq(result.effective_preferred_provider(), Some("claude"))
}

///|
test "trusted validation rejects forbidden extra_args, MISSION_CONTROL_ env, and relative storage_dir" {
  let user_dir = @core.FolderPath("/home/alice/.config/mission-control", Linux)
  let host_env : @core.HostEnv = {
    platform: Linux,
    system_config_dir: None,
    user_config_dir: Some(user_dir),
    env_vars: [("HOME", "/home/alice")],
  }
  let user_toml =
    #|[agents]
    #|storage_dir = "relative/sessions"
    #|session_scope = "global"
    #|context_paths = ["../escape.md"]
    #|
    #|[agents.providers.claude]
    #|extra_args = ["--dangerously-skip-permissions"]
    #|env_passthrough = ["MISSION_CONTROL_SECRET"]
    #|
    #|[agents.providers.codex]
    #|extra_args = ["--full-auto"]
  let files : Map[String, @core.FileText] = Map([
    (
      "/home/alice/.config/mission-control/mission-control.toml",
      Found(user_toml),
    ),
  ])
  let result = run_agents_config_inquiry(
    @core.load_agents_config(None, host_env),
    files,
  )
  assert_true(result.has_errors())
  let err_keys = result.errors().iter().map(d => d.key).collect()
  assert_true(err_keys.contains("agents.storage_dir"))
  assert_true(err_keys.contains("agents.session_scope"))
  assert_true(err_keys.contains("agents.context_paths"))
  assert_true(err_keys.contains("agents.providers.claude.extra_args"))
  assert_true(err_keys.contains("agents.providers.claude.env_passthrough"))
  assert_true(err_keys.contains("agents.providers.codex.extra_args"))
}

///|
test "trusted extra_args validation blocks --yolo, -a, --add-dir, -r, -c, and attached short options" {
  let user_dir = @core.FolderPath("/home/alice/.config/mission-control", Linux)
  let host_env : @core.HostEnv = {
    platform: Linux,
    system_config_dir: None,
    user_config_dir: Some(user_dir),
    env_vars: [("HOME", "/home/alice")],
  }
  let bad_flags : Array[String] = [
    "--yolo", "-a", "--ask-for-approval=never", "--add-dir=/tmp", "-r", "-c", "-sworkspace-write",
    "-C/etc", "-wbranch", "-rsess-1",
  ]
  for flag in bad_flags {
    let toml = "[agents.providers.codex]\nextra_args = [\"\{flag}\"]\n"
    let files : Map[String, @core.FileText] = Map([
      ("/home/alice/.config/mission-control/mission-control.toml", Found(toml)),
    ])
    let res = run_agents_config_inquiry(
      @core.load_agents_config(None, host_env),
      files,
    )
    assert_true(res.has_errors())
  }
}

///|
test "resolve_agent_sessions_dir honors storage_dir, instance scope, and shared default on POSIX and Windows" {
  let stable = @app.InstanceName("stable")
  let dev = @app.InstanceName("dev")

  // POSIX with XDG_DATA_HOME
  let linux_base = @core.BaseFolder::of_env(
    Linux,
    Map([("XDG_DATA_HOME", "/home/alice/.data"), ("HOME", "/home/alice")]),
  )
  let default_cfg : @core.AgentsConfigResult = {
    trusted: @core.AgentsTrustedConfig::default(),
    advisory: @core.AgentsAdvisoryConfig::empty(),
    diagnostics: [],
    problems: [],
  }
  assert_eq(
    @core.resolve_agent_sessions_dir(default_cfg, linux_base.instance(stable)).to_string(),
    "/home/alice/.data/moonrockz/mission-control/agents/sessions",
  )

  // Instance scope
  let inst_cfg : @core.AgentsConfigResult = {
    ..default_cfg,
    trusted: { ..default_cfg.trusted, session_scope: Instance, },
  }
  assert_eq(
    @core.resolve_agent_sessions_dir(inst_cfg, linux_base.instance(dev)).to_string(),
    "/home/alice/.data/moonrockz/mission-control/instances/dev/agents/sessions",
  )

  // Windows with MISSION_CONTROL_HOME and explicit storage_dir override
  let win_base = @core.BaseFolder::of_env(
    Windows,
    Map([
      ("LOCALAPPDATA", "C:\\Users\\Alice\\AppData\\Local"),
      ("MISSION_CONTROL_HOME", "D:\\mc-home"),
    ]),
  )
  assert_eq(
    @core.resolve_agent_sessions_dir(default_cfg, win_base.instance(stable)).to_string(),
    "D:\\mc-home\\agents\\sessions",
  )
  let explicit_win = @core.FolderPath("E:\\Custom\\AgentSessions", Windows)
  let explicit_cfg : @core.AgentsConfigResult = {
    ..inst_cfg,
    trusted: { ..inst_cfg.trusted, storage_dir: Some(explicit_win), },
  }
  assert_eq(
    @core.resolve_agent_sessions_dir(explicit_cfg, win_base.instance(dev)).to_string(),
    "E:\\Custom\\AgentSessions",
  )
}

///|
test "effective_allowed_mutations intersects provider capabilities with global and provider ceilings" {
  let all : ReadOnlyArray[@app.AgentMutationPolicyDto] = [
    ReadOnly,
    IsolatedWorktree,
    WorkspaceWrite,
  ]
  assert_eq(@core.effective_allowed_mutations(all, None, None), all)
  assert_eq(
    @core.effective_allowed_mutations(all, Some(IsolatedWorktree), None),
    [ReadOnly, IsolatedWorktree],
  )
  assert_eq(
    @core.effective_allowed_mutations(all, Some(WorkspaceWrite), Some(ReadOnly)),
    [ReadOnly],
  )
  assert_eq(
    @core.effective_allowed_mutations(
      [ReadOnly, WorkspaceWrite],
      Some(IsolatedWorktree),
      None,
    ),
    [ReadOnly],
  )
}

///|
test "is_physical_path_within_root enforces containment on POSIX and Windows" {
  let posix_root = @core.FolderPath("/work/repo", Linux)
  assert_true(
    @core.is_physical_path_within_root(
      posix_root,
      @core.FolderPath("/work/repo/docs/spec.md", Linux),
    ),
  )
  assert_false(
    @core.is_physical_path_within_root(
      posix_root,
      @core.FolderPath("/work/repo-evil/secret.md", Linux),
    ),
  )
  let win_root = @core.FolderPath("C:\\Work\\Repo", Windows)
  assert_true(
    @core.is_physical_path_within_root(
      win_root,
      @core.FolderPath("c:\\work\\repo\\docs\\spec.md", Windows),
    ),
  )
  assert_false(
    @core.is_physical_path_within_root(
      win_root,
      @core.FolderPath("D:\\Work\\Repo\\docs\\spec.md", Windows),
    ),
  )
}

///|
test "trusted user config selects per-provider mcp_mode and untrusted repo cannot override it" {
  let sys_dir = @core.FolderPath("/etc/mission-control", Linux)
  let user_dir = @core.FolderPath("/home/alice/.config/mission-control", Linux)
  let ws_root = @core.FolderPath("/work/repo", Linux)
  let host_env : @core.HostEnv = {
    platform: Linux,
    system_config_dir: Some(sys_dir),
    user_config_dir: Some(user_dir),
    env_vars: [("HOME", "/home/alice")],
  }
  let user_toml =
    #|[agents]
    #|mcp_mode = "auto"
    #|
    #|[agents.providers.claude]
    #|mcp_mode = "off"
  let repo_toml =
    #|[agents]
    #|mcp_mode = "required"
    #|
    #|[agents.providers.claude]
    #|mcp_mode = "required"
  let files : Map[String, @core.FileText] = Map([
    (
      "/home/alice/.config/mission-control/mission-control.toml",
      Found(user_toml),
    ),
    ("/work/repo/mission-control.toml", Found(repo_toml)),
  ])
  let result = run_agents_config_inquiry(
    @core.load_agents_config(Some(ws_root), host_env),
    files,
  )
  assert_false(result.has_errors())
  assert_true(result.has_warnings())
  assert_eq(result.trusted.mcp_mode, @app.AgentMcpMode::Auto)
  assert_eq(result.trusted.effective_mcp_mode("claude"), @app.AgentMcpMode::Off)
  assert_eq(result.trusted.effective_mcp_mode("codex"), @app.AgentMcpMode::Auto)
  let refused_keys = result.warnings().iter().map(d => d.key).collect()
  assert_true(refused_keys.contains("agents.mcp_mode"))
  assert_true(refused_keys.contains("agents.providers.claude.mcp_mode"))
}

///|
test "invalid trusted mcp_mode produces an Error diagnostic" {
  let user_dir = @core.FolderPath("/home/alice/.config/mission-control", Linux)
  let host_env : @core.HostEnv = {
    platform: Linux,
    system_config_dir: None,
    user_config_dir: Some(user_dir),
    env_vars: [("HOME", "/home/alice")],
  }
  let user_toml =
    #|[agents]
    #|mcp_mode = "always"
    #|
    #|[agents.providers.claude]
    #|mcp_mode = "never"
  let files : Map[String, @core.FileText] = Map([
    (
      "/home/alice/.config/mission-control/mission-control.toml",
      Found(user_toml),
    ),
  ])
  let result = run_agents_config_inquiry(
    @core.load_agents_config(None, host_env),
    files,
  )
  assert_true(result.has_errors())
  let err_keys = result.errors().iter().map(d => d.key).collect()
  assert_true(err_keys.contains("agents.mcp_mode"))
  assert_true(err_keys.contains("agents.providers.claude.mcp_mode"))
}
