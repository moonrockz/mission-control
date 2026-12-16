///|
/// Trusted configuration for probing and running the local Claude Code CLI.
#derive(Eq, Debug)
pub struct ClaudeProviderConfig {
  priv enabled : Bool
  priv executable_override : String?
  priv extra_args : ReadOnlyArray[String]
  priv env_passthrough : ReadOnlyArray[String]
  priv grace_ms : Int32
  priv probe_timeout_ms : Int32
}

///|
/// Constructs a `ClaudeProviderConfig`.
pub fn ClaudeProviderConfig::ClaudeProviderConfig(
  enabled~ : Bool = true,
  executable_override~ : String? = None,
  extra_args~ : ReadOnlyArray[String] = [],
  env_passthrough~ : ReadOnlyArray[String] = [],
  grace_ms~ : Int32 = @common.default_cancel_grace_ms,
  probe_timeout_ms~ : Int32 = @common.default_probe_timeout_ms,
) -> ClaudeProviderConfig {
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
/// Returns whether the Claude Code provider is enabled in trusted config.
pub fn ClaudeProviderConfig::enabled(self : ClaudeProviderConfig) -> Bool {
  self.enabled
}

///|
/// Returns the optional trusted executable path override.
pub fn ClaudeProviderConfig::executable_override(
  self : ClaudeProviderConfig,
) -> String? {
  self.executable_override
}

///|
/// Returns the trusted extra CLI arguments appended before `--`.
pub fn ClaudeProviderConfig::extra_args(
  self : ClaudeProviderConfig,
) -> ReadOnlyArray[String] {
  self.extra_args
}

///|
/// Returns the trusted extra environment variable names passed through.
pub fn ClaudeProviderConfig::env_passthrough(
  self : ClaudeProviderConfig,
) -> ReadOnlyArray[String] {
  self.env_passthrough
}

///|
/// Returns the graceful cancellation window in milliseconds.
pub fn ClaudeProviderConfig::grace_ms(self : ClaudeProviderConfig) -> Int32 {
  self.grace_ms
}

///|
/// Returns the capability probe timeout in milliseconds.
pub fn ClaudeProviderConfig::probe_timeout_ms(
  self : ClaudeProviderConfig,
) -> Int32 {
  self.probe_timeout_ms
}

///|
let required_claude_flags : ReadOnlyArray[String] = [
  "--restricted", "--strict-mcp-config", "--disable-slash-commands", "--tools", "--output-format",
  "--include-partial-messages",
]

///|
/// Probes the resolved Claude Code CLI executable for `--version` and `--help`
/// isolation flags under a bounded timeout. Setup also requires a private
/// working directory and support for stateless turns without tools or hooks.
/// An explicit API connection requires bare mode even for stateful turns.
pub async fn probe_claude(
  config : ClaudeProviderConfig,
  env_vars : Map[String, String],
  platform : @common.HostPlatform,
  setup_dir? : @core.WorkingDir,
  require_bare~ : Bool = false,
) -> @common.ProviderAvailability {
  if !config.enabled {
    return Disabled
  }
  let target = config.executable_override.unwrap_or("claude")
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
      working_dir?=setup_dir,
      timeout_ms=config.probe_timeout_ms,
    ) {
    Some((0, out, _)) => out.trim().to_owned()
    Some((code, _, err)) =>
      return Unusable(
        reason="claude --version exited with code \{code}: \{err.trim().to_owned()}",
      )
    None => return Unusable(reason="claude --version probe timed out")
  }
  let help_text = match
    @common.run_probe_command(
      exe,
      ["--help"],
      child_env,
      working_dir?=setup_dir,
      timeout_ms=config.probe_timeout_ms,
    ) {
    Some((0, out, err)) =>
      if setup_dir is Some(_) || require_bare {
        out
      } else {
        out + "\n" + err
      }
    Some((code, _, err)) =>
      return Unusable(
        reason="claude --help exited with code \{code}: \{err.trim().to_owned()}",
      )
    None => return Unusable(reason="claude --help probe timed out")
  }
  for flag in required_claude_flags {
    if !help_text.contains(flag) {
      return Unusable(
        reason="unsupported Claude CLI version or missing isolation flag \{flag}",
      )
    }
  }
  if require_bare && !assist_options(help_text).contains("--bare") {
    return Unusable(
      reason="The API key connection requires Claude Code with --bare support.",
    )
  }
  if setup_dir is Some(_) {
    let options = assist_options(help_text)
    if version.is_empty() {
      return Unusable(reason="Missing version")
    }
    for flag in required_claude_flags {
      if !options.contains(flag) {
        return Unusable(reason="Missing isolation flag \{flag}")
      }
    }
    for
      flag in [
        "--bare", "--no-session-persistence", "--json-schema", "--system-prompt",
      ] {
      if !options.contains(flag) {
        return Unusable(reason="Missing setup isolation flag \{flag}")
      }
    }
  }
  let supports_isolated_mcp = help_text.contains("--mcp-config") &&
    help_text.contains("--allowedTools")
  Available(
    version~,
    executable=exe,
    supports_effort=help_text.contains("--effort"),
    supported_mutations=[ReadOnly, WorkspaceWrite],
    supports_isolated_mcp~,
    supports_ambient_mcp_isolation=true,
  )
}

///|
/// Fail-closed streaming `AgentProvider` backed by a pinned local `claude` CLI
/// executable.
pub struct ClaudeCliProvider {
  priv executable : @common.AbsoluteExecutable
  priv version : String
  priv config : ClaudeProviderConfig
  priv env_vars : Map[String, String]
  priv platform : @common.HostPlatform
}

///|
/// Constructs a `ClaudeCliProvider` from a verified `Available` probe result
/// and validated `extra_args`.
pub fn ClaudeCliProvider::ClaudeCliProvider(
  availability~ : @common.ProviderAvailability,
  config~ : ClaudeProviderConfig,
  env_vars~ : Map[String, String],
  platform~ : @common.HostPlatform,
) -> ClaudeCliProvider raise @common.ProviderLaunchError {
  @common.validate_extra_args(config.extra_args)
  match availability {
    Available(version~, executable~, ..) =>
      { executable, version, config, env_vars, platform, }
    NotFound => raise @common.ProviderUnavailable("claude executable not found")
    Disabled => raise @common.ProviderUnavailable("claude provider is disabled")
    Unusable(reason~) => raise @common.ProviderUnavailable(reason)
  }
}

///|
/// Returns the pinned absolute executable path used for every turn.
pub fn ClaudeCliProvider::executable(
  self : ClaudeCliProvider,
) -> @common.AbsoluteExecutable {
  self.executable
}

///|
/// Returns the probed Claude CLI version string.
pub fn ClaudeCliProvider::version(self : ClaudeCliProvider) -> String {
  self.version
}

///|
fn format_frame_error(err : @common.StreamFrameError) -> String {
  match err {
    StreamLineTooLarge(limit~) =>
      "StreamLineTooLarge: stdout line exceeded \{limit} bytes"
    StreamInvalidUtf8 =>
      "StreamInvalidUtf8: child stdout contained invalid UTF-8"
    StreamMalformedJson(msg) => "StreamMalformedJson: \{msg}"
  }
}

///|
/// Runs one streaming turn with an optional caller cancellation signal,
/// retaining any late usage flushed during the cancellation grace window.
pub async fn ClaudeCliProvider::run_turn_with_cancel(
  self : ClaudeCliProvider,
  request : @core.TurnRequest,
  sink : (@core.AgentStreamItem) -> Unit,
  cancel_signal? : async () -> Unit,
  on_spawn? : (Int32) -> () -> Unit,
  on_assist_error? : (ClaudeAssistError) -> Unit,
) -> @core.TurnOutcome {
  let base_args = @claude_dialect.build_args(request) catch {
    err =>
      return @core.TurnOutcome(
        status=Failed(
          "claude dialect refused request: \{@debug.to_string(err)}",
        ),
      )
  }
  let argv = @common.splice_extra_args(base_args, self.config.extra_args) catch {
    err =>
      return @core.TurnOutcome(
        status=Failed(
          "claude launcher refused extra_args: \{@debug.to_string(err)}",
        ),
      )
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
    Some(request.context().prompt().as_string())
  } else {
    None
  }
  let clf = @claude_dialect.ClaudeStreamClassifier()
  let restricted = request.context().action_id().as_string()
    is ("assist-setup" | "assist-restricted")
  let stream = AssistStream()
  let mut failed = false
  let mut completed = false
  let res = @common.run_streaming_cli(
    self.executable,
    argv,
    working_dir=request.working_dir(),
    env=child_env,
    platform=self.platform,
    on_line=line => {
      if restricted {
        match assist_frame(line, stream~) {
          Issue(reason) => {
            if !failed && on_assist_error is Some(report) {
              report(reason)
            }
            failed = true
          }
          Success => {
            if completed {
              failed = true
            }
            completed = true
          }
          Other => ()
        }
      }
      for item in clf.feed_line(line) {
        if restricted &&
          item is ToolActivity(name~, ..) &&
          name != "StructuredOutput" {
          failed = true
          continue
        }
        sink(item)
      }
    },
    grace_ms=self.config.grace_ms,
    stdin_text~,
    cancel_signal?,
    on_spawn?,
  )
  match res {
    Exited(exit_code~, stderr_summary~) =>
      if restricted && (exit_code != 0 || failed || !completed) {
        @core.TurnOutcome(status=Failed("No usable provider result."))
      } else {
        clf.finish(exit_code~, stderr_summary~)
      }
    FramingFailed(error~, stderr_summary~) => {
      let base = clf.finish(exit_code=1, stderr_summary~)
      @core.TurnOutcome(
        status=Failed(format_frame_error(error)),
        answer=base.answer(),
        structured_output=base.structured_output(),
        external_handle=base.external_handle(),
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
        effective_working_dir=base.effective_working_dir(),
        usage=base.usage(),
      )
    }
  }
}

///|
pub impl @core.AgentProvider for ClaudeCliProvider with fn descriptor(_self) {
  @claude_dialect.claude_provider_descriptor()
}

///|
pub impl @core.AgentProvider for ClaudeCliProvider with fn run_turn(
  self,
  request,
  sink,
) {
  self.run_turn_with_cancel(request, sink)
}
