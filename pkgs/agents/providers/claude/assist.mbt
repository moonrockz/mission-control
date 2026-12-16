///|
/// Redacted failure codes for stateless assistance. Only structured
/// metadata can identify a specific cause. Never classify model prose.
pub(all) enum ClaudeAssistError {
  Authentication
  Network
  Quota
  Billing
  Unknown
}

///|
priv enum AssistFrame {
  Issue(ClaudeAssistError)
  Success
  Other
}

///|
/// Keep the virtual schema tool separate from file, shell and server
/// tools. Accept a tool result only when its id came from a schema call.
fn assist_block(block : Json, ids : Map[String, Bool]) -> Bool {
  guard block is Object(obj) else { return false }
  match obj.get("type") {
    Some(String("tool_use")) => {
      guard obj.get("name") is Some(String("StructuredOutput")) &&
        obj.get("id") is Some(String(id)) &&
        !id.is_empty() else {
        return false
      }
      ids[id] = true
      true
    }
    Some(String("tool_result")) =>
      obj.get("tool_use_id") is Some(String(id)) && ids.contains(id)
    Some(String("text" | "thinking" | "redacted_thinking")) => true
    _ => false
  }
}

///|
/// Full responses name tool calls by ID. Partial JSON identifies a block by
/// index within one message, so it needs an open schema block in that message.
priv struct AssistStream {
  schema_ids : Map[String, Bool]
  mut open_schema : Int32?
}

///|
fn AssistStream::AssistStream() -> AssistStream {
  { schema_ids: Map([]), open_schema: None, }
}

///|
fn AssistStream::event(
  self : AssistStream,
  event : Map[String, Json],
) -> AssistFrame {
  let index = match event.get("index") {
    Some(Number(n, ..)) if n >= 0.0 &&
      n <= 2147483647.0 &&
      n.to_int().to_double() == n => Some(n.to_int())
    _ => None
  }
  if event.get("delta") is Some(Object(delta)) &&
    delta.get("type") is Some(String("input_json_delta")) {
    guard event.get("type") is Some(String("content_block_delta")) &&
      self.open_schema is Some(active) &&
      index == Some(active) &&
      delta.get("partial_json") is Some(String(_)) else {
      return Issue(Unknown)
    }
    return Other
  }
  if event.get("content_block") is Some(block) {
    guard event.get("type") is Some(String("content_block_start")) &&
      assist_block(block, self.schema_ids) else {
      return Issue(Unknown)
    }
    if block is Object(fields) && fields.get("type") is Some(String("tool_use")) {
      guard index is Some(_) else { return Issue(Unknown) }
      self.open_schema = index
    } else {
      self.open_schema = None
    }
  } else {
    match event.get("type") {
      Some(
        String(
          "message_start"
          | "message_stop"
          | "content_block_stop"
          | "message_delta",
        ),
      ) => self.open_schema = None
      Some(String("content_block_start" | "input_json_delta")) =>
        return Issue(Unknown)
      _ => ()
    }
  }
  Other
}

///|
fn assist_frame(
  line : String,
  stream~ : AssistStream = AssistStream(),
) -> AssistFrame {
  guard (@json.parse(line, reject_duplicate_keys=true) catch {
      _ => return Issue(Unknown)
    })
    is Object(obj) else {
    return Issue(Unknown)
  }
  if obj.get("message") is Some(Object(message)) &&
    message.get("content") is Some(Array(blocks)) {
    for block in blocks {
      guard assist_block(block, stream.schema_ids) else {
        return Issue(Unknown)
      }
    }
  }
  if !(obj.get("type") is Some(String("stream_event"))) {
    stream.open_schema = None
  }
  match obj.get("type") {
    Some(
      String("tool_progress" | "tool_use_summary" | "tool_use" | "tool_result"),
    ) => Issue(Unknown)
    Some(String("input_json_delta")) => Issue(Unknown)
    Some(String("stream_event")) =>
      match obj.get("event") {
        Some(Object(event)) => stream.event(event)
        _ => Issue(Unknown)
      }
    Some(String("assistant")) =>
      match obj.get("error") {
        None | Some(Null) => Other
        Some(String("authentication_failed")) => Issue(Authentication)
        Some(String("billing_error")) => Issue(Billing)
        Some(String("rate_limit")) => Issue(Quota)
        Some(String("network_error" | "connection_error")) => Issue(Network)
        _ => Issue(Unknown)
      }
    Some(String("result")) =>
      if obj.get("is_error") is Some(False) &&
        obj.get("subtype") is Some(String("success")) &&
        obj.get("structured_output") is Some(Object(_)) {
        Success
      } else {
        Issue(Unknown)
      }
    Some(String("system")) => {
      for key in ["tools", "mcp_servers", "plugins", "skills", "agents"] {
        match obj.get(key) {
          None | Some(Array([])) => ()
          // Claude may provide this virtual response schema as a tool.
          Some(Array([String("StructuredOutput")])) if key == "tools" => ()
          _ => return Issue(Unknown)
        }
      }
      Other
    }
    _ => Other
  }
}

///|
/// Only a declaration in the option column is evidence of support.
/// Ignore descriptions, examples and references to other options.
fn assist_options(help : String) -> Map[String, Bool] {
  let options : Map[String, Bool] = Map([])
  for line in help.split("\n") {
    // Claude's option column starts after two spaces. A wrapped
    // description can itself start with a flag in a later column.
    guard line.strip_prefix("  ") is Some(body) && body.has_prefix("-") else {
      continue
    }
    let text = body.trim().to_owned().replace_all(old="\t", new="  ")
    let declaration = match text.find("  ") {
      Some(pos) => text[:pos].to_owned()
      None => text
    }
    let long = match declaration {
      ['-', 'A'..<='Z' | 'a'..<='z', ',', ' ', .. rest] => rest.to_owned()
      _ => declaration
    }
    let fields = long.split(" ").collect()
    let flag = match fields {
      [flag] => flag
      [flag, argument] if (argument.has_prefix("<") && argument.has_suffix(">")) ||
        (argument.has_prefix("[") && argument.has_suffix("]")) => flag
      _ => continue
    }
    if flag.has_prefix("--") {
      options[flag.to_owned()] = true
    }
  }
  options
}
