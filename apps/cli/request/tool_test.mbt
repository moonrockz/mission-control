///|
test "tool list parses filters, allow-writes, and format" {
  let req = @request.Request::parse(Tool(List), [
    "--tag", "read", "--namespace", "products", "--allow-writes", "--format", "jsonl",
  ])
  assert_eq(
    req,
    ToolList({
      tag: Some("read"),
      namespace_filter: Some("products"),
      allow_writes: true,
      instance: { instance: None, format: Jsonl, },
    }),
  )
  assert_eq(req.format(), Jsonl)
  let bad_fmt = try
    @request.Request::parse(Tool(List), ["--format", "json"])
  catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(
    bad_fmt,
    Some(InvalidValue("--format", "json", "use text or jsonl")),
  )
}

///|
test "tool describe parses tool id, --schema json|ts, and --format" {
  let req_ts = @request.Request::parse(Tool(Describe), [
    "read_scorecard", "--schema", "ts", "--format", "jsonl",
  ])
  assert_eq(
    req_ts,
    ToolDescribe({
      tool: "read_scorecard",
      schema: TypeScript,
      instance: { instance: None, format: Jsonl, },
    }),
  )
  let req_default = @request.Request::parse(Tool(Describe), ["app_info"])
  assert_eq(
    req_default,
    ToolDescribe({
      tool: "app_info",
      schema: JsonSchema,
      instance: { instance: None, format: Text, },
    }),
  )
  let missing = try @request.Request::parse(Tool(Describe), []) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(missing, Some(MissingArgument("TOOL_ID")))
  let bad_schema = try
    @request.Request::parse(Tool(Describe), ["app_info", "--schema", "yaml"])
  catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(
    bad_schema,
    Some(InvalidValue("--schema", "yaml", "use json or ts")),
  )
}

///|
test "tool call parses --json-arg, --stdin, --workspace, --allow-writes, and rejects conflicts" {
  let req = @request.Request::parse(Tool(Call), [
    "read_document_text", "--stdin", "--workspace", "main", "--allow-writes", "--format",
    "jsonl",
  ])
  assert_eq(
    req,
    ToolCall({
      tool: "read_document_text",
      json_arg: None,
      stdin: true,
      workspace: Some("main"),
      allow_writes: true,
      instance: { instance: None, format: Jsonl, },
    }),
  )
  let conflict = try
    @request.Request::parse(Tool(Call), [
      "read_document_text", "--json-arg", "{}", "--stdin",
    ])
  catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(conflict, Some(Conflict("--json-arg", "--stdin")))
}

///|
test "mcp parses read-only default, allow-writes, progressive, hosted flags, and rejects conflicts" {
  let def = @request.Request::parse(Mcp, [])
  assert_eq(
    def,
    Mcp({
      instance: None,
      workspace: None,
      allow_writes: false,
      progressive: false,
      hosted_token_env: None,
      server_url: None,
    }),
  )
  let full = @request.Request::parse(Mcp, [
    "--allow-writes", "--progressive", "--hosted-token-env", "MC_TURN_TOKEN", "--server-url",
    "http://127.0.0.1:3090",
  ])
  assert_eq(
    full,
    Mcp({
      instance: None,
      workspace: None,
      allow_writes: true,
      progressive: true,
      hosted_token_env: Some("MC_TURN_TOKEN"),
      server_url: Some("http://127.0.0.1:3090"),
    }),
  )
  let rw_conflict = try
    @request.Request::parse(Mcp, ["--read-only", "--allow-writes"])
  catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(rw_conflict, Some(Conflict("--read-only", "--allow-writes")))
  let needs_url = try
    @request.Request::parse(Mcp, ["--hosted-token-env", "MC_TOKEN"])
  catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(needs_url, Some(Needs("--hosted-token-env", "--server-url")))
  let needs_env = try
    @request.Request::parse(Mcp, ["--server-url", "http://127.0.0.1:3090"])
  catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(needs_env, Some(Needs("--server-url", "--hosted-token-env")))
  let inst_conflict = try
    @request.Request::parse(Mcp, [
      "--instance", "dev", "--hosted-token-env", "MC_TOKEN", "--server-url", "http://127.0.0.1:3090",
    ])
  catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(inst_conflict, Some(Conflict("--hosted-token-env", "--instance")))
  let ws_conflict = try
    @request.Request::parse(Mcp, [
      "--workspace", "main", "--hosted-token-env", "MC_TOKEN", "--server-url", "http://127.0.0.1:3090",
    ])
  catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(ws_conflict, Some(Conflict("--hosted-token-env", "--workspace")))
}
