///|
/// Raised when a `TurnRequest` cannot be translated into valid fail-closed
/// Codex CLI arguments.
#derive(Eq, Debug)
pub(all) suberror CodexDialectError {
  WorktreeBindingUnavailable
}

///|
/// Returns the static `ProviderDescriptor` for the Codex CLI provider.
pub fn codex_provider_descriptor() -> @core.ProviderDescriptor {
  @core.ProviderDescriptor(
    id=@core.ProviderId::codex(),
    display_name="Codex CLI",
    capabilities=@core.CapabilitySet(
      stream_granularity=ItemUpdates,
      can_resume=true,
      structured_output=true,
      allowed_mutations=[ReadOnly, WorkspaceWrite, IsolatedWorktree],
      transport=LocalCli,
    ),
  ) catch {
    _ => abort("invalid built-in Codex provider descriptor")
  }
}

///|
/// Formats the combined system-context + prompt text passed to Codex either
/// positionally or over stdin (`-`).
pub fn format_codex_prompt(request : @core.TurnRequest) -> String {
  let raw_prompt = request.context().prompt().as_string()
  let sys_ctx = request.context().system_context()
  if sys_ctx.trim().is_empty() {
    raw_prompt
  } else {
    "\{sys_ctx}\n\n\{raw_prompt}"
  }
}

///|
/// Builds fail-closed streaming arguments for `codex exec`, placing all exec
/// flags (`-s`, `-C`, `--skip-git-repo-check`, `--ignore-rules`, `--json`, and
/// initial `--worktree`) before any `resume <handle>` subcommand and separating
/// the positional prompt with `--`.
pub fn build_args(
  request : @core.TurnRequest,
  output_schema_path~ : @core.WorkingDir? = None,
) -> ReadOnlyArray[String] raise CodexDialectError {
  let working_dir = request.working_dir().as_string()
  let is_resume = request.external_handle() is Some(_)
  let (sandbox, effective_cwd, pass_worktree) = match
    request.mutation_policy() {
    ReadOnly => ("read-only", working_dir, false)
    WorkspaceWrite => ("workspace-write", working_dir, false)
    IsolatedWorktree =>
      if is_resume {
        match request.worktree_binding() {
          Some(binding) => ("workspace-write", binding.checkout_root(), false)
          None => raise WorktreeBindingUnavailable
        }
      } else {
        ("workspace-write", working_dir, true)
      }
  }
  let args : Array[String] = [
    "exec", "-s", sandbox, "-C", effective_cwd, "--skip-git-repo-check", "--ignore-rules",
  ]
  if request.isolate_ambient_mcp() {
    args.push("--ignore-user-config")
    args.push("--disable")
    args.push("apps")
  }
  args.push("--json")
  if pass_worktree {
    args.push("--worktree")
  }
  if request.effort() is Some(level) {
    args.push("-c")
    args.push("model_reasoning_effort=\"\{level.as_string()}\"")
  }
  match request.model() {
    Some(m) => {
      args.push("-m")
      args.push(m.as_string())
    }
    None => ()
  }
  match output_schema_path {
    Some(p) => {
      args.push("--output-schema")
      args.push(p.as_string())
    }
    None => ()
  }
  match request.external_handle() {
    Some(handle) => {
      args.push("resume")
      args.push(handle.as_string())
    }
    None => ()
  }
  if request.stdin_prompt() {
    args.push("-")
  } else {
    args.push("--")
    args.push(format_codex_prompt(request))
  }
  ReadOnlyArray::from_array(args)
}

///|
/// Stateful pure JSONL classifier for Codex `exec --json` output.
pub struct CodexStreamClassifier {
  priv base_workspace : @core.WorkingDir?
  priv expect_structured_output : Bool
  priv mut external_handle : @core.ExternalSessionHandle?
  priv mut worktree_binding : @core.WorktreeBinding?
  priv mut effective_working_dir : @core.WorkingDir?
  priv item_text_emitted : Map[String, String]
  priv item_reasoning_emitted : Map[String, String]
  priv mut final_answer : String
  priv buffered_errors : Array[String]
  priv mut usage : @core.Usage?
  priv mut terminal : @core.TurnTerminalStatus?
}

///|
/// Creates a fresh `CodexStreamClassifier` for a single turn.
pub fn CodexStreamClassifier::CodexStreamClassifier(
  base_workspace~ : @core.WorkingDir? = None,
  expect_structured_output~ : Bool = false,
) -> CodexStreamClassifier {
  {
    base_workspace,
    expect_structured_output,
    external_handle: None,
    worktree_binding: None,
    effective_working_dir: None,
    item_text_emitted: Map([]),
    item_reasoning_emitted: Map([]),
    final_answer: "",
    buffered_errors: [],
    usage: None,
    terminal: None,
  }
}

///|
fn codex_int64_or_zero(obj : Map[String, @json.Json], key : String) -> Int64 {
  match obj.get(key) {
    Some(Number(n, ..)) => {
      let v = n.to_int64()
      if v < 0L {
        0L
      } else {
        v
      }
    }
    _ => 0L
  }
}

///|
fn incremental_suffix(previous : String, current : String) -> String {
  if current.is_empty() || current == previous {
    return ""
  }
  if previous.is_empty() {
    return current
  }
  if current.has_prefix(previous) {
    return current[previous.length():].to_owned()
  }
  current
}

///|
fn map_codex_tool_status(
  stage : @core.ToolActivityStatus,
  item : Map[String, @json.Json],
) -> @core.ToolActivityStatus {
  match item.get("status") {
    Some(String("in_progress")) => InProgress
    Some(String("completed")) | Some(String("success")) => Completed
    Some(String("failed")) | Some(String("error")) => Failed
    Some(String("started")) => Started
    Some(String("updated")) => Updated
    _ => stage
  }
}

///|
fn parse_codex_usage(obj : Map[String, @json.Json]) -> @core.Usage? {
  match obj.get("usage") {
    Some(Object(u)) => {
      let input_tokens = codex_int64_or_zero(u, "input_tokens")
      let raw_cached = codex_int64_or_zero(u, "cached_input_tokens")
      let cached_input_tokens = if raw_cached > input_tokens {
        input_tokens
      } else {
        raw_cached
      }
      let output_tokens = codex_int64_or_zero(u, "output_tokens")
      Some(
        @core.Usage(
          input_tokens~,
          cached_input_tokens~,
          output_tokens~,
          scope=CumulativeSessionSnapshot,
        ),
      ) catch {
        _ => None
      }
    }
    _ => None
  }
}

///|
fn CodexStreamClassifier::handle_item(
  self : CodexStreamClassifier,
  stage : @core.ToolActivityStatus,
  item : Map[String, @json.Json],
  out : Array[@core.AgentStreamItem],
) -> Unit {
  let item_id = match item.get("id") {
    Some(String(id)) => id
    _ => "item"
  }
  let item_type = match item.get("type") {
    Some(String(t)) => t
    _ => return
  }
  match item_type {
    "agent_message" =>
      match item.get("text") {
        Some(String(text)) => {
          let prev = self.item_text_emitted.get(item_id).unwrap_or("")
          let delta = incremental_suffix(prev, text)
          if !delta.is_empty() {
            self.item_text_emitted[item_id] = text
            out.push(@core.TextDelta(delta))
          }
          if stage == Completed || !text.is_empty() {
            self.final_answer = text
          }
        }
        _ => ()
      }
    "reasoning" =>
      match item.get("text") {
        Some(String(text)) => {
          let prev = self.item_reasoning_emitted.get(item_id).unwrap_or("")
          let delta = incremental_suffix(prev, text)
          if !delta.is_empty() {
            self.item_reasoning_emitted[item_id] = text
            out.push(@core.ReasoningDelta(delta))
          }
        }
        _ => ()
      }
    "command_execution" => {
      let cmd = match item.get("command") {
        Some(String(c)) => c
        _ => ""
      }
      let status = map_codex_tool_status(stage, item)
      let detail = match item.get("aggregated_output") {
        Some(String(o)) if !o.is_empty() => "\{cmd}\n\{o}"
        _ => cmd
      }
      out.push(@core.ToolActivity(name="command_execution", status~, detail~))
    }
    "file_change" => {
      let status = map_codex_tool_status(stage, item)
      let detail = match item.get("changes") {
        Some(v) => v.stringify()
        None => ""
      }
      out.push(@core.ToolActivity(name="file_change", status~, detail~))
    }
    "mcp_tool_call" => {
      let name = match item.get("tool") {
        Some(String(t)) => t
        _ => "mcp_tool_call"
      }
      let status = map_codex_tool_status(stage, item)
      let detail = match item.get("arguments") {
        Some(v) => v.stringify()
        None => ""
      }
      out.push(@core.ToolActivity(name~, status~, detail~))
    }
    other => {
      let status = map_codex_tool_status(stage, item)
      let detail = match item.get("text") {
        Some(String(t)) => t
        _ => ""
      }
      out.push(@core.ToolActivity(name=other, status~, detail~))
    }
  }
}

///|
/// Classifies one line of Codex `exec --json` stdout and returns zero or more
/// normalized `AgentStreamItem` values.
pub fn CodexStreamClassifier::feed_line(
  self : CodexStreamClassifier,
  line : String,
) -> ReadOnlyArray[@core.AgentStreamItem] {
  let trimmed = line.trim().to_owned()
  if trimmed.is_empty() {
    return []
  }
  let parsed = match (Some(@json.parse(trimmed)) catch { _ => None }) {
    Some(v) => v
    None =>
      return [@core.DiagnosticNotice("ignored malformed codex JSONL line")]
  }
  guard parsed is Object(obj) else {
    return [@core.DiagnosticNotice("ignored non-object codex JSONL line")]
  }
  let out : Array[@core.AgentStreamItem] = []
  let ev_type = match obj.get("type") {
    Some(String(t)) => t
    _ => {
      out.push(@core.DiagnosticNotice("codex JSONL line missing type field"))
      return ReadOnlyArray::from_array(out)
    }
  }
  match ev_type {
    "thread.started" => {
      match obj.get("thread_id") {
        Some(String(raw)) =>
          match (Some(@core.ExternalSessionHandle(raw)) catch { _ => None }) {
            Some(handle) =>
              if self.external_handle != Some(handle) {
                self.external_handle = Some(handle)
                out.push(@core.ExternalHandleObserved(handle))
              }
            None => ()
          }
        _ => ()
      }
      let cwd_opt = match obj.get("worktree_path") {
        Some(String(p)) => Some(@core.WorkingDir(p)) catch { _ => None }
        _ =>
          match obj.get("cwd") {
            Some(String(p)) => Some(@core.WorkingDir(p)) catch { _ => None }
            _ => None
          }
      }
      match cwd_opt {
        Some(cwd) => {
          self.effective_working_dir = Some(cwd)
          match self.base_workspace {
            Some(base_ws) if base_ws != cwd =>
              match
                (Some(
                  @core.WorktreeBinding(
                    checkout_root=cwd.as_string(),
                    base_workspace=base_ws.as_string(),
                  ),
                ) catch {
                  _ => None
                }) {
                Some(binding) => {
                  self.worktree_binding = Some(binding)
                  out.push(@core.WorktreeObserved(binding))
                }
                None => ()
              }
            _ => ()
          }
        }
        None => ()
      }
    }
    "turn.started" => ()
    "item.started" =>
      match obj.get("item") {
        Some(Object(item)) => self.handle_item(Started, item, out)
        _ => ()
      }
    "item.updated" =>
      match obj.get("item") {
        Some(Object(item)) => self.handle_item(Updated, item, out)
        _ => ()
      }
    "item.completed" =>
      match obj.get("item") {
        Some(Object(item)) => self.handle_item(Completed, item, out)
        _ => ()
      }
    "turn.completed" => {
      self.usage = parse_codex_usage(obj)
      self.terminal = Some(Completed)
    }
    "turn.failed" => {
      let msg = match obj.get("error") {
        Some(Object(eo)) =>
          match eo.get("message") {
            Some(String(m)) => m
            _ => "codex turn failed"
          }
        Some(String(m)) => m
        _ =>
          match obj.get("message") {
            Some(String(m)) => m
            _ => "codex turn failed"
          }
      }
      self.terminal = Some(Failed(msg))
    }
    "error" => {
      let msg = match obj.get("message") {
        Some(String(m)) => m
        _ => "codex stream error"
      }
      self.buffered_errors.push(msg)
      out.push(@core.DiagnosticNotice(msg))
    }
    other =>
      out.push(
        @core.DiagnosticNotice("unrecognized codex event type: \{other}"),
      )
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Finalizes classification at EOF and produces the single `TurnOutcome`.
/// Buffered top-level `error` events remain non-fatal notices if
/// `turn.completed` arrived, and fail the turn once otherwise.
pub fn CodexStreamClassifier::finish(
  self : CodexStreamClassifier,
  exit_code~ : Int32 = 0,
  stderr_summary~ : String = "",
) -> @core.TurnOutcome {
  let status : @core.TurnTerminalStatus = match self.terminal {
    Some(s) => s
    None =>
      if self.buffered_errors.length() > 0 {
        let last_err = self.buffered_errors[self.buffered_errors.length() - 1]
        Failed(last_err)
      } else if exit_code != 0 {
        if !stderr_summary.trim().is_empty() {
          Failed(stderr_summary)
        } else {
          Failed("codex exited with code \{exit_code}")
        }
      } else {
        Completed
      }
  }
  let structured_output : @json.Json? = if self.expect_structured_output &&
    status is Completed &&
    !self.final_answer.trim().is_empty() {
    Some(@json.parse(self.final_answer)) catch {
      _ => None
    }
  } else {
    None
  }
  @core.TurnOutcome(
    status~,
    answer=self.final_answer,
    structured_output~,
    external_handle=self.external_handle,
    worktree_binding=self.worktree_binding,
    effective_working_dir=self.effective_working_dir,
    usage=self.usage,
  )
}
