///|
/// Trusted configuration for probing and running the local Codex CLI.
#derive(Eq, Debug)
pub struct CodexProviderConfig {
  priv enabled : Bool
  priv executable_override : String?
  priv extra_args : ReadOnlyArray[String]
  priv env_passthrough : ReadOnlyArray[String]
  priv grace_ms : Int32
  priv probe_timeout_ms : Int32
}

///|
/// Constructs a `CodexProviderConfig`.
pub fn CodexProviderConfig::CodexProviderConfig(
  enabled~ : Bool = true,
  executable_override~ : String? = None,
  extra_args~ : ReadOnlyArray[String] = [],
  env_passthrough~ : ReadOnlyArray[String] = [],
  grace_ms~ : Int32 = @common.default_cancel_grace_ms,
  probe_timeout_ms~ : Int32 = @common.default_probe_timeout_ms,
) -> CodexProviderConfig {
  {
    enabled,
    executable_override,
    extra_args,
    env_passthrough,
    grace_ms,
    probe_timeout_ms,
  }
}

///|
/// Returns whether the Codex CLI provider is enabled in trusted config.
pub fn CodexProviderConfig::enabled(self : CodexProviderConfig) -> Bool {
  self.enabled
}

///|
/// Returns the optional trusted executable path override.
pub fn CodexProviderConfig::executable_override(
  self : CodexProviderConfig,
) -> String? {
  self.executable_override
}

///|
/// Returns the trusted extra CLI arguments spliced before `resume` / `--`.
pub fn CodexProviderConfig::extra_args(
  self : CodexProviderConfig,
) -> ReadOnlyArray[String] {
  self.extra_args
}

///|
/// Returns the trusted extra environment variable names passed through.
pub fn CodexProviderConfig::env_passthrough(
  self : CodexProviderConfig,
) -> ReadOnlyArray[String] {
  self.env_passthrough
}

///|
/// Returns the graceful cancellation window in milliseconds.
pub fn CodexProviderConfig::grace_ms(self : CodexProviderConfig) -> Int32 {
  self.grace_ms
}

///|
/// Returns the capability probe timeout in milliseconds.
pub fn CodexProviderConfig::probe_timeout_ms(
  self : CodexProviderConfig,
) -> Int32 {
  self.probe_timeout_ms
}

///|
let required_codex_exec_flags : ReadOnlyArray[String] = [
  "--json", "-s", "-C", "--ignore-rules", "resume",
]

///|
/// Probes the resolved Codex CLI executable for `--version` and `exec --help`
/// flags under a bounded timeout. Advertises `IsolatedWorktree` only when
/// `--worktree` is confirmed present.
pub async fn probe_codex(
  config : CodexProviderConfig,
  env_vars : Map[String, String],
  platform : @common.HostPlatform,
) -> @common.ProviderAvailability {
  if !config.enabled {
    return Disabled
  }
  let target = config.executable_override.unwrap_or("codex")
  let exe = match @common.find_executable(target, env_vars, platform) {
    Some(e) => e
    None => return NotFound
  }
  let child_env = @common.build_child_env(
    env_vars,
    config.env_passthrough,
    platform,
  )
  let version = match
    @common.run_probe_command(
      exe,
      ["--version"],
      child_env,
      timeout_ms=config.probe_timeout_ms,
    ) {
    Some((0, out, _)) => out.trim().to_owned()
    Some((code, _, err)) =>
      return Unusable(
        reason="codex --version exited with code \{code}: \{err.trim().to_owned()}",
      )
    None => return Unusable(reason="codex --version probe timed out")
  }
  let help_text = match
    @common.run_probe_command(
      exe,
      ["exec", "--help"],
      child_env,
      timeout_ms=config.probe_timeout_ms,
    ) {
    Some((0, out, err)) => out + "\n" + err
    Some((code, _, err)) =>
      return Unusable(
        reason="codex exec --help exited with code \{code}: \{err.trim().to_owned()}",
      )
    None => return Unusable(reason="codex exec --help probe timed out")
  }
  for flag in required_codex_exec_flags {
    if !help_text.contains(flag) {
      return Unusable(
        reason="unsupported Codex CLI version or missing flag \{flag}",
      )
    }
  }
  let supported : Array[@core.MutationPolicy] = [ReadOnly, WorkspaceWrite]
  if help_text.contains("--worktree") {
    supported.push(IsolatedWorktree)
  }
  let supports_ambient_mcp_isolation = help_text.contains(
      "--ignore-user-config",
    ) &&
    help_text.contains("--disable")
  Available(
    version~,
    executable=exe,
    supports_effort=help_text.contains("--config") &&
      help_text.contains("model_reasoning_effort"),
    supported_mutations=ReadOnlyArray::from_array(supported),
    supports_isolated_mcp=false,
    supports_ambient_mcp_isolation~,
  )
}

///|
/// Fail-closed streaming `AgentProvider` backed by a pinned local `codex` CLI
/// executable.
pub struct CodexCliProvider {
  priv executable : @common.AbsoluteExecutable
  priv version : String
  priv supported_mutations : ReadOnlyArray[@core.MutationPolicy]
  priv supports_ambient_mcp_isolation : Bool
  priv config : CodexProviderConfig
  priv env_vars : Map[String, String]
  priv platform : @common.HostPlatform
}

///|
/// Constructs a `CodexCliProvider` from a verified `Available` probe result
/// and validated `extra_args`.
pub fn CodexCliProvider::CodexCliProvider(
  availability~ : @common.ProviderAvailability,
  config~ : CodexProviderConfig,
  env_vars~ : Map[String, String],
  platform~ : @common.HostPlatform,
) -> CodexCliProvider raise @common.ProviderLaunchError {
  @common.validate_extra_args(config.extra_args)
  match availability {
    Available(
      version~,
      executable~,
      supported_mutations~,
      supports_ambient_mcp_isolation~,
      ..
    ) =>
      {
        executable,
        version,
        supported_mutations,
        supports_ambient_mcp_isolation,
        config,
        env_vars,
        platform,
      }
    NotFound => raise @common.ProviderUnavailable("codex executable not found")
    Disabled => raise @common.ProviderUnavailable("codex provider is disabled")
    Unusable(reason~) => raise @common.ProviderUnavailable(reason)
  }
}

///|
/// Returns the pinned absolute executable path used for every turn.
pub fn CodexCliProvider::executable(
  self : CodexCliProvider,
) -> @common.AbsoluteExecutable {
  self.executable
}

///|
/// Returns the probed Codex CLI version string.
pub fn CodexCliProvider::version(self : CodexCliProvider) -> String {
  self.version
}

///|
fn format_codex_frame_error(err : @common.StreamFrameError) -> String {
  match err {
    StreamLineTooLarge(limit~) =>
      "StreamLineTooLarge: stdout line exceeded \{limit} bytes"
    StreamInvalidUtf8 =>
      "StreamInvalidUtf8: child stdout contained invalid UTF-8"
    StreamMalformedJson(msg) => "StreamMalformedJson: \{msg}"
  }
}

///|
/// Resolves the host temporary directory from `env_vars` using case-insensitive
/// `TEMP`/`TMP` lookup on Windows and `TMPDIR` on POSIX.
pub fn temp_dir_from_env(
  env_vars : Map[String, String],
  platform : @common.HostPlatform,
) -> String {
  match platform {
    Windows => {
      let mut temp_val : String? = None
      let mut tmp_val : String? = None
      env_vars.each((k, v) => {
        if !v.trim().is_empty() {
          let upper = k.to_upper()
          if upper == "TEMP" && temp_val is None {
            temp_val = Some(v.trim().to_owned())
          } else if upper == "TMP" && tmp_val is None {
            tmp_val = Some(v.trim().to_owned())
          }
        }
      })
      match temp_val {
        Some(v) => v
        None => tmp_val.unwrap_or("C:\\Windows\\Temp")
      }
    }
    Linux | MacOs => env_vars.get("TMPDIR").unwrap_or("/tmp")
  }
}

///|
let next_schema_file_seq : Ref[Int64] = Ref(0L)

///|
async fn write_temp_schema_file(
  env_vars : Map[String, String],
  platform : @common.HostPlatform,
  turn_id : @core.TurnId,
  schema_json : String,
) -> @core.WorkingDir? {
  let tmp_dir = temp_dir_from_env(env_vars, platform)
  let sep = if platform is Windows { "\\" } else { "/" }
  let clean_dir = if tmp_dir.has_suffix(sep) {
    tmp_dir[0:tmp_dir.length() - 1].to_owned()
  } else {
    tmp_dir
  }
  let payload = @utf8.encode(schema_json)
  let now_ms = @async.now()
  for attempt = 0; attempt < 64; attempt = attempt + 1 {
    next_schema_file_seq.val += 1L
    let seq = next_schema_file_seq.val
    let path = "\{clean_dir}\{sep}mc-codex-schema-\{turn_id.as_string()}-\{now_ms}-\{seq}-\{attempt}.json"
    let ok : Bool = try {
      @fs.write_file(path, payload, create_mode=CreateNew, permission=0o600)
      true
    } catch {
      _ => false
    }
    if ok {
      return Some(@core.WorkingDir(path)) catch { _ => None }
    }
  }
  None
}

///|
/// Runs one streaming turn with an optional caller cancellation signal,
/// retaining any late usage flushed during the cancellation grace window.
pub async fn CodexCliProvider::run_turn_with_cancel(
  self : CodexCliProvider,
  request : @core.TurnRequest,
  sink : (@core.AgentStreamItem) -> Unit,
  cancel_signal? : async () -> Unit,
  on_spawn? : (Int32) -> () -> Unit,
) -> @core.TurnOutcome {
  if !self.supported_mutations.contains(request.mutation_policy()) {
    return @core.TurnOutcome(
      status=Failed(
        "codex executable does not support requested mutation policy",
      ),
    )
  }
  // On IsolatedWorktree resume, verify the bound worktree checkout still
  // exists on disk as a directory and execute Codex inside that checkout root
  // instead of falling back to the base workspace.
  let spawn_working_dir : @core.WorkingDir = match
    (request.mutation_policy(), request.external_handle()) {
    (IsolatedWorktree, Some(_)) =>
      match request.worktree_binding() {
        Some(binding) => {
          let checkout_root = binding.checkout_root()
          let is_dir = try (@fs.kind(checkout_root) is Directory) catch {
            _ => false
          }
          if !is_dir {
            return @core.TurnOutcome(
              status=Failed(
                "codex isolated worktree checkout is missing or not a directory: \{checkout_root}",
              ),
            )
          }
          @core.WorkingDir(checkout_root) catch {
            err =>
              return @core.TurnOutcome(
                status=Failed(
                  "codex isolated worktree checkout path is invalid: \{@debug.to_string(err)}",
                ),
              )
          }
        }
        None =>
          return @core.TurnOutcome(
            status=Failed(
              "codex isolated worktree resume requires a persisted worktree binding",
            ),
          )
      }
    _ => request.working_dir()
  }
  let schema_path_opt : @core.WorkingDir? = match
    request.context().output_schema() {
    Some(schema) =>
      match
        write_temp_schema_file(
          self.env_vars,
          self.platform,
          request.turn_id(),
          schema.stringify(),
        ) {
        Some(path) => Some(path)
        None =>
          return @core.TurnOutcome(
            status=Failed("failed to write temporary Codex output schema file"),
          )
      }
    None => None
  }
  let effective_request = if self.supports_ambient_mcp_isolation &&
    !request.isolate_ambient_mcp() {
    @core.TurnRequest(
      turn_id=request.turn_id(),
      context=request.context(),
      mutation_policy=request.mutation_policy(),
      working_dir=request.working_dir(),
      model=request.model(),
      effort=request.effort(),
      external_handle=request.external_handle(),
      worktree_binding=request.worktree_binding(),
      mcp_config_path=request.mcp_config_path(),
      allowed_mcp_tools=request.allowed_mcp_tools(),
      stdin_prompt=request.stdin_prompt(),
      isolate_ambient_mcp=true,
      extra_env=request.extra_env(),
    )
  } else {
    request
  }
  let base_args = @codex_dialect.build_args(
    effective_request,
    output_schema_path=schema_path_opt,
  ) catch {
    err => {
      if schema_path_opt is Some(p) {
        let _ = @fs.remove(p.as_string(), allow_missing=true) catch { _ => () }
      }
      return @core.TurnOutcome(
        status=Failed("codex dialect refused request: \{@debug.to_string(err)}"),
      )
    }
  }
  let argv = @common.splice_extra_args(base_args, self.config.extra_args) catch {
    err => {
      if schema_path_opt is Some(p) {
        let _ = @fs.remove(p.as_string(), allow_missing=true) catch { _ => () }
      }
      return @core.TurnOutcome(
        status=Failed(
          "codex launcher refused extra_args: \{@debug.to_string(err)}",
        ),
      )
    }
  }
  let child_env = @common.build_child_env(
    self.env_vars,
    self.config.env_passthrough,
    self.platform,
  )
  for pair in request.extra_env() {
    child_env[pair.0] = pair.1
  }
  let stdin_text : String? = if request.stdin_prompt() {
    Some(@codex_dialect.format_codex_prompt(request))
  } else {
    None
  }
  let clf = @codex_dialect.CodexStreamClassifier(
    base_workspace=Some(request.working_dir()),
    expect_structured_output=request.context().output_schema() is Some(_),
  )
  let res = @common.run_streaming_cli(
    self.executable,
    argv,
    working_dir=spawn_working_dir,
    env=child_env,
    platform=self.platform,
    on_line=line => {
      for item in clf.feed_line(line) {
        sink(item)
      }
    },
    grace_ms=self.config.grace_ms,
    stdin_text~,
    cancel_signal?,
    on_spawn?,
  )
  if schema_path_opt is Some(p) {
    let _ = @fs.remove(p.as_string(), allow_missing=true) catch { _ => () }
  }
  match res {
    Exited(exit_code~, stderr_summary~) =>
      clf.finish(exit_code~, stderr_summary~)
    FramingFailed(error~, stderr_summary~) => {
      let base = clf.finish(exit_code=1, stderr_summary~)
      @core.TurnOutcome(
        status=Failed(format_codex_frame_error(error)),
        answer=base.answer(),
        structured_output=base.structured_output(),
        external_handle=base.external_handle(),
        worktree_binding=base.worktree_binding(),
        effective_working_dir=base.effective_working_dir(),
        usage=base.usage(),
      )
    }
    Cancelled(stderr_summary~) => {
      let base = clf.finish(exit_code=130, stderr_summary~)
      @core.TurnOutcome(
        status=Cancelled,
        answer=base.answer(),
        structured_output=base.structured_output(),
        external_handle=base.external_handle(),
        worktree_binding=base.worktree_binding(),
        effective_working_dir=base.effective_working_dir(),
        usage=base.usage(),
      )
    }
  }
}

///|
pub impl @core.AgentProvider for CodexCliProvider with fn descriptor(_self) {
  @codex_dialect.codex_provider_descriptor()
}

///|
pub impl @core.AgentProvider for CodexCliProvider with fn run_turn(
  self,
  request,
  sink,
) {
  self.run_turn_with_cancel(request, sink)
}
