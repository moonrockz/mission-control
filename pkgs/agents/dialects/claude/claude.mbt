///|
/// Raised when a `TurnRequest` cannot be translated into valid fail-closed
/// Claude Code CLI arguments.
#derive(Eq, Debug)
pub(all) suberror ClaudeDialectError {
  UnsupportedMutationPolicy(@core.MutationPolicy)
}

///|
/// Returns the static `ProviderDescriptor` for the Claude Code CLI provider.
pub fn claude_provider_descriptor() -> @core.ProviderDescriptor {
  @core.ProviderDescriptor(
    id=@core.ProviderId::claude(),
    display_name="Claude Code",
    capabilities=@core.CapabilitySet(
      stream_granularity=TokenDeltas,
      can_resume=true,
      structured_output=true,
      allowed_mutations=[ReadOnly, WorkspaceWrite],
      transport=LocalCli,
    ),
  ) catch {
    _ => abort("invalid built-in Claude provider descriptor")
  }
}

///|
/// Builds fail-closed streaming arguments for `claude` (`-p --output-format
/// stream-json`), isolating project/user settings, MCP servers, and slash
/// commands, bounding tools by `MutationPolicy`, and separating the positional
/// prompt with `--`.
pub fn build_args(
  request : @core.TurnRequest,
) -> ReadOnlyArray[String] raise ClaudeDialectError {
  let args : Array[String] = [
    "-p", "--output-format", "stream-json", "--verbose", "--include-partial-messages",
    "--restricted", "--strict-mcp-config", "--disable-slash-commands",
  ]
  let restricted = request.context().action_id().as_string()
    is ("assist-setup" | "assist-restricted")
  match request.mutation_policy() {
    ReadOnly => {
      args.push("--tools")
      if restricted {
        args.push("")
        args.push("--bare")
        args.push("--no-session-persistence")
      } else {
        args.push("Read,Glob,Grep")
      }
    }
    WorkspaceWrite => {
      args.push("--tools")
      args.push("Read,Edit,Write,MultiEdit,NotebookEdit,Glob,Grep")
      args.push("--permission-mode")
      args.push("acceptEdits")
    }
    IsolatedWorktree => raise UnsupportedMutationPolicy(IsolatedWorktree)
  }
  match request.mcp_config_path() {
    Some(path) => {
      args.push("--mcp-config")
      args.push(path.as_string())
      let allowed = request.allowed_mcp_tools()
      if !allowed.is_empty() {
        args.push("--allowedTools")
        args.push(allowed.iter().collect().join(","))
      }
    }
    None => ()
  }
  let sys_ctx = request.context().system_context()
  if !sys_ctx.trim().is_empty() {
    args.push(
      if restricted {
        "--system-prompt"
      } else {
        "--append-system-prompt"
      },
    )
    args.push(sys_ctx)
  }
  if request.effort() is Some(level) {
    args.push("--effort")
    args.push(level.as_string())
  }
  match request.model() {
    Some(m) => {
      args.push("--model")
      args.push(m.as_string())
    }
    None => ()
  }
  match request.context().output_schema() {
    Some(schema) => {
      args.push("--json-schema")
      args.push(schema.stringify())
    }
    None => ()
  }
  match request.external_handle() {
    Some(handle) => {
      args.push("--resume")
      args.push(handle.as_string())
    }
    None => ()
  }
  if !request.stdin_prompt() {
    args.push("--")
    args.push(request.context().prompt().as_string())
  }
  ReadOnlyArray::from_array(args)
}

///|
/// Stateful pure JSONL classifier for Claude Code `stream-json` output.
pub struct ClaudeStreamClassifier {
  priv mut external_handle : @core.ExternalSessionHandle?
  priv mut effective_working_dir : @core.WorkingDir?
  priv mut message_ordinal : Int32
  priv mut active_stream_msg_key : String
  priv mut last_stream_msg_key : String
  priv mut last_stream_reconciled : Bool
  priv streamed_text_blocks : Map[String, Bool]
  priv streamed_reasoning_blocks : Map[String, Bool]
  priv tool_names_by_id : Map[String, String]
  priv text_buf : StringBuilder
  priv mut result_text : String?
  priv mut structured_output : @json.Json?
  priv mut usage : @core.Usage?
  priv mut terminal : @core.TurnTerminalStatus?
}

///|
/// Creates a fresh `ClaudeStreamClassifier` for a single turn.
pub fn ClaudeStreamClassifier::ClaudeStreamClassifier() -> ClaudeStreamClassifier {
  {
    external_handle: None,
    effective_working_dir: None,
    message_ordinal: 0,
    active_stream_msg_key: "",
    last_stream_msg_key: "",
    last_stream_reconciled: true,
    streamed_text_blocks: Map([]),
    streamed_reasoning_blocks: Map([]),
    tool_names_by_id: Map([]),
    text_buf: StringBuilder(),
    result_text: None,
    structured_output: None,
    usage: None,
    terminal: None,
  }
}

///|
fn block_key(msg_key : String, index : Int32) -> String {
  "\{msg_key}#\{index}"
}

///|
fn ClaudeStreamClassifier::maybe_capture_session_id(
  self : ClaudeStreamClassifier,
  obj : Map[String, @json.Json],
  out : Array[@core.AgentStreamItem],
) -> Unit {
  match obj.get("session_id") {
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
}

///|
fn json_int64_or_zero(obj : Map[String, @json.Json], key : String) -> Int64 {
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
fn parse_decimal_field(
  obj : Map[String, @json.Json],
  key : String,
) -> @numerics.Decimal? {
  match obj.get(key) {
    Some(String(s)) => Some(@numerics.Decimal::Decimal(s)) catch { _ => None }
    Some(Number(_, repr=Some(raw))) =>
      Some(@numerics.Decimal::Decimal(raw)) catch {
        _ => None
      }
    Some(Number(n, repr=None)) =>
      Some(@numerics.Decimal::Decimal(n.to_string())) catch {
        _ => None
      }
    _ => None
  }
}

///|
fn parse_claude_usage(
  obj : Map[String, @json.Json],
  cost_usd : @numerics.Decimal?,
) -> @core.Usage? {
  match obj.get("usage") {
    Some(Object(u)) => {
      let raw_input = json_int64_or_zero(u, "input_tokens")
      let cache_read = json_int64_or_zero(u, "cache_read_input_tokens")
      let cache_create = json_int64_or_zero(u, "cache_creation_input_tokens")
      let explicit_cached = json_int64_or_zero(u, "cached_input_tokens")
      let (total_input, cached_input) = if cache_read > 0L || cache_create > 0L {
        let total = raw_input + cache_read + cache_create
        let cached = if cache_read > total { total } else { cache_read }
        (total, cached)
      } else {
        let cached = if explicit_cached > raw_input {
          raw_input
        } else {
          explicit_cached
        }
        (raw_input, cached)
      }
      let output_tokens = json_int64_or_zero(u, "output_tokens")
      Some(
        @core.Usage(
          input_tokens=total_input,
          cached_input_tokens=cached_input,
          output_tokens~,
          cost_usd~,
          scope=TurnDelta,
        ),
      ) catch {
        _ => None
      }
    }
    _ => None
  }
}

///|
fn ClaudeStreamClassifier::ensure_stream_msg_key(
  self : ClaudeStreamClassifier,
) -> String {
  if self.active_stream_msg_key.is_empty() {
    self.message_ordinal += 1
    let key = "anon-\{self.message_ordinal}"
    self.active_stream_msg_key = key
    self.last_stream_msg_key = key
    self.last_stream_reconciled = false
  }
  self.active_stream_msg_key
}

///|
fn ClaudeStreamClassifier::handle_stream_event(
  self : ClaudeStreamClassifier,
  ev : Map[String, @json.Json],
  out : Array[@core.AgentStreamItem],
) -> Unit {
  let ev_type = match ev.get("type") {
    Some(String(t)) => t
    _ => return
  }
  match ev_type {
    "message_start" => {
      self.message_ordinal += 1
      let key = match ev.get("message") {
        Some(Object(msg)) =>
          match msg.get("id") {
            Some(String(mid)) if !mid.is_empty() => mid
            _ => "anon-\{self.message_ordinal}"
          }
        _ => "anon-\{self.message_ordinal}"
      }
      self.active_stream_msg_key = key
      self.last_stream_msg_key = key
      self.last_stream_reconciled = false
    }
    "content_block_start" => {
      let _ = self.ensure_stream_msg_key()
      match ev.get("content_block") {
        Some(Object(block)) =>
          match block.get("type") {
            Some(String("tool_use")) => {
              let name = match block.get("name") {
                Some(String(n)) => n
                _ => "tool"
              }
              match block.get("id") {
                Some(String(tid)) if !tid.is_empty() =>
                  self.tool_names_by_id[tid] = name
                _ => ()
              }
              out.push(@core.ToolActivity(name~, status=Started, detail=""))
            }
            _ => ()
          }
        _ => ()
      }
    }
    "content_block_delta" => {
      let idx = match ev.get("index") {
        Some(Number(n, ..)) => n.to_int()
        _ => 0
      }
      let msg_key = self.ensure_stream_msg_key()
      let key = block_key(msg_key, idx)
      match ev.get("delta") {
        Some(Object(delta)) =>
          match delta.get("type") {
            Some(String("text_delta")) =>
              match delta.get("text") {
                Some(String(text)) =>
                  if !text.is_empty() {
                    self.streamed_text_blocks[key] = true
                    self.text_buf.write_string(text)
                    out.push(@core.TextDelta(text))
                  }
                _ => ()
              }
            Some(String("thinking_delta")) =>
              match delta.get("thinking") {
                Some(String(text)) =>
                  if !text.is_empty() {
                    self.streamed_reasoning_blocks[key] = true
                    out.push(@core.ReasoningDelta(text))
                  }
                _ => ()
              }
            Some(String("input_json_delta")) => ()
            _ => ()
          }
        _ => ()
      }
    }
    "message_stop" => self.active_stream_msg_key = ""
    "content_block_stop" | "message_delta" => ()
    other =>
      out.push(
        @core.DiagnosticNotice("unrecognized claude stream_event: \{other}"),
      )
  }
}

///|
fn ClaudeStreamClassifier::handle_assistant_message(
  self : ClaudeStreamClassifier,
  msg : Map[String, @json.Json],
  out : Array[@core.AgentStreamItem],
) -> Unit {
  let msg_key = match msg.get("id") {
    Some(String(id)) if !id.is_empty() => {
      if id == self.last_stream_msg_key {
        self.last_stream_reconciled = true
      }
      id
    }
    _ =>
      if !self.last_stream_reconciled && !self.last_stream_msg_key.is_empty() {
        self.last_stream_reconciled = true
        self.last_stream_msg_key
      } else {
        self.message_ordinal += 1
        "assistant-\{self.message_ordinal}"
      }
  }
  match msg.get("content") {
    Some(Array(blocks)) =>
      for idx = 0; idx < blocks.length(); idx = idx + 1 {
        let key = block_key(msg_key, idx)
        match blocks[idx] {
          Object(block) =>
            match block.get("type") {
              Some(String("text")) =>
                if self.streamed_text_blocks.get(key) is None {
                  match block.get("text") {
                    Some(String(text)) =>
                      if !text.is_empty() {
                        self.streamed_text_blocks[key] = true
                        self.text_buf.write_string(text)
                        out.push(@core.TextDelta(text))
                      }
                    _ => ()
                  }
                }
              Some(String("thinking")) =>
                if self.streamed_reasoning_blocks.get(key) is None {
                  match block.get("thinking") {
                    Some(String(text)) =>
                      if !text.is_empty() {
                        self.streamed_reasoning_blocks[key] = true
                        out.push(@core.ReasoningDelta(text))
                      }
                    _ => ()
                  }
                }
              Some(String("tool_use")) => {
                let name = match block.get("name") {
                  Some(String(n)) => n
                  _ => "tool"
                }
                match block.get("id") {
                  Some(String(tid)) if !tid.is_empty() =>
                    self.tool_names_by_id[tid] = name
                  _ => ()
                }
                let detail = match block.get("input") {
                  Some(v) => v.stringify()
                  None => ""
                }
                out.push(@core.ToolActivity(name~, status=Invoked, detail~))
              }
              _ => ()
            }
          _ => ()
        }
      }
    _ => ()
  }
}

///|
fn ClaudeStreamClassifier::handle_user_tool_results(
  self : ClaudeStreamClassifier,
  msg : Map[String, @json.Json],
  out : Array[@core.AgentStreamItem],
) -> Unit {
  match msg.get("content") {
    Some(Array(blocks)) =>
      for b in blocks {
        match b {
          Object(block) =>
            match block.get("type") {
              Some(String("tool_result")) => {
                let name = match block.get("tool_use_id") {
                  Some(String(id)) =>
                    self.tool_names_by_id.get(id).unwrap_or(id)
                  _ => "tool"
                }
                let is_err = match block.get("is_error") {
                  Some(True) => true
                  _ => false
                }
                let detail = match block.get("content") {
                  Some(String(s)) => s
                  Some(other) => other.stringify()
                  None => ""
                }
                out.push(
                  @core.ToolActivity(
                    name~,
                    status=if is_err { Failed } else { Completed },
                    detail~,
                  ),
                )
              }
              _ => ()
            }
          _ => ()
        }
      }
    _ => ()
  }
}

///|
/// Classifies one line of Claude Code `stream-json` stdout and returns zero or
/// more normalized `AgentStreamItem` values.
pub fn ClaudeStreamClassifier::feed_line(
  self : ClaudeStreamClassifier,
  line : String,
) -> ReadOnlyArray[@core.AgentStreamItem] {
  let trimmed = line.trim().to_owned()
  if trimmed.is_empty() {
    return []
  }
  let parsed = match (Some(@json.parse(trimmed)) catch { _ => None }) {
    Some(v) => v
    None =>
      return [@core.DiagnosticNotice("ignored malformed claude JSONL line")]
  }
  guard parsed is Object(obj) else {
    return [@core.DiagnosticNotice("ignored non-object claude JSONL line")]
  }
  let out : Array[@core.AgentStreamItem] = []
  self.maybe_capture_session_id(obj, out)
  let ev_type = match obj.get("type") {
    Some(String(t)) => t
    _ => {
      out.push(@core.DiagnosticNotice("claude JSONL line missing type field"))
      return ReadOnlyArray::from_array(out)
    }
  }
  match ev_type {
    "system" => {
      match obj.get("cwd") {
        Some(String(cwd)) =>
          match (Some(@core.WorkingDir(cwd)) catch { _ => None }) {
            Some(wd) => self.effective_working_dir = Some(wd)
            None => ()
          }
        _ => ()
      }
      let is_init = obj.get("subtype") is Some(String("init"))
      match obj.get("mcp_servers") {
        Some(Array(items)) => {
          let servers : Array[(String, String)] = []
          for item in items {
            match item {
              Object(sobj) => {
                let name = match sobj.get("name") {
                  Some(String(n)) => n
                  _ => ""
                }
                let status = match sobj.get("status") {
                  Some(String(s)) => s
                  _ => "unknown"
                }
                if !name.is_empty() {
                  servers.push((name, status))
                }
              }
              _ => ()
            }
          }
          out.push(
            @core.McpServerStatusObserved(
              servers=ReadOnlyArray::from_array(servers),
            ),
          )
        }
        _ => if is_init { out.push(@core.McpServerStatusObserved(servers=[])) }
      }
    }
    "stream_event" =>
      match obj.get("event") {
        Some(Object(ev)) => self.handle_stream_event(ev, out)
        _ => ()
      }
    "assistant" =>
      match obj.get("message") {
        Some(Object(msg)) => self.handle_assistant_message(msg, out)
        _ => ()
      }
    "user" =>
      match obj.get("message") {
        Some(Object(msg)) => self.handle_user_tool_results(msg, out)
        _ => ()
      }
    "result" => {
      let is_error = match obj.get("is_error") {
        Some(True) => true
        _ => false
      }
      let subtype = match obj.get("subtype") {
        Some(String(s)) => s
        _ => if is_error { "error" } else { "success" }
      }
      match obj.get("result") {
        Some(String(r)) => self.result_text = Some(r)
        _ => ()
      }
      match obj.get("structured_output") {
        Some(Null) | None => ()
        Some(v) => self.structured_output = Some(v)
      }
      let cost_usd = match parse_decimal_field(obj, "total_cost_usd") {
        Some(c) => Some(c)
        None => parse_decimal_field(obj, "cost_usd")
      }
      self.usage = parse_claude_usage(obj, cost_usd)
      if is_error || subtype != "success" {
        let mut reason = match self.result_text {
          Some(r) if !r.trim().is_empty() => r
          _ => ""
        }
        if reason.is_empty() {
          match obj.get("errors") {
            Some(Array(errs)) => {
              let parts : Array[String] = []
              for e in errs {
                match e {
                  String(s) if !s.trim().is_empty() => parts.push(s)
                  _ => ()
                }
              }
              if !parts.is_empty() {
                reason = parts.join("; ")
              }
            }
            _ => ()
          }
        }
        if reason.is_empty() {
          reason = "claude result error: \{subtype}"
        }
        self.terminal = Some(Failed(reason))
      } else {
        self.terminal = Some(Completed)
      }
    }
    other =>
      out.push(
        @core.DiagnosticNotice("unrecognized claude event type: \{other}"),
      )
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Finalizes classification at EOF and produces the single `TurnOutcome`.
pub fn ClaudeStreamClassifier::finish(
  self : ClaudeStreamClassifier,
  exit_code~ : Int32 = 0,
  stderr_summary~ : String = "",
) -> @core.TurnOutcome {
  let streamed = self.text_buf.to_string()
  let answer = match self.result_text {
    Some(r) if !r.is_empty() => r
    _ => streamed
  }
  let status : @core.TurnTerminalStatus = match self.terminal {
    Some(s) => s
    None =>
      if exit_code == 0 {
        Completed
      } else if !stderr_summary.trim().is_empty() {
        Failed(stderr_summary)
      } else {
        Failed("claude exited with code \{exit_code}")
      }
  }
  @core.TurnOutcome(
    status~,
    answer~,
    structured_output=self.structured_output,
    external_handle=self.external_handle,
    effective_working_dir=self.effective_working_dir,
    usage=self.usage,
  )
}
