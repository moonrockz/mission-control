// Pure unit tests for `apps/cli/command/mcp_protocol.mbt` (MCP-1).

///|
fn default_mcp_opts(
  allow_writes~ : Bool = false,
  progressive~ : Bool = false,
  hosted_mode~ : Bool = false,
) -> @command.McpServerOptions {
  {
    allow_writes,
    progressive,
    hosted_mode,
    workspace: None,
    server_version: "0.15.0",
  }
}

///|
test "mcp protocol: initialize, notifications/initialized, ping, unknown method, and malformed JSON recovery" {
  let opts = default_mcp_opts()

  // Unknown method before initialize (e.g., Claude `server/discover`) returns -32601.
  let disc = @command.mcp_parse_and_route_line(
    "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"server/discover\"}", opts,
  )
  guard disc is Reply(Object(dobj)) else { fail("expected Reply") }
  assert_eq(dobj.get("id"), Some(Json::number(1.0)))
  guard dobj.get("error") is Some(Object(derr)) else { fail("expected error") }
  assert_eq(derr.get("code"), Some(Json::number(-32601.0)))

  // Malformed JSON returns -32700 without panicking.
  let bad = @command.mcp_parse_and_route_line("{not valid json", opts)
  guard bad is Reply(Object(bobj)) else { fail("expected Reply") }
  guard bobj.get("error") is Some(Object(berr)) else { fail("expected error") }
  assert_eq(berr.get("code"), Some(Json::number(-32700.0)))

  // Oversized (> 1 MiB) frame returns -32700 without parsing.
  let huge = String::make(1_048_577, 'x')
  let over = @command.mcp_parse_and_route_line(huge, opts)
  guard over is Reply(Object(oobj)) else { fail("expected Reply") }
  guard oobj.get("error") is Some(Object(oerr)) else { fail("expected error") }
  assert_eq(oerr.get("code"), Some(Json::number(-32700.0)))

  // initialize negotiates protocolVersion and advertises tools capability.
  let init_2025 = @command.mcp_parse_and_route_line(
    "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"initialize\",\"params\":{\"protocolVersion\":\"2025-11-25\"}}",
    opts,
  )
  guard init_2025 is Reply(Object(iobj)) else { fail("expected Reply") }
  guard iobj.get("result") is Some(Object(ires)) else {
    fail("expected result")
  }
  assert_eq(ires.get("protocolVersion"), Some(Json::string("2025-03-26")))
  assert_true(ires.get("capabilities") is Some(Object(_)))

  let init_2024 = @command.mcp_parse_and_route_line(
    "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"initialize\",\"params\":{\"protocolVersion\":\"2024-11-05\"}}",
    opts,
  )
  guard init_2024 is Reply(Object(i24)) else { fail("expected Reply") }
  guard i24.get("result") is Some(Object(r24)) else { fail("expected result") }
  assert_eq(r24.get("protocolVersion"), Some(Json::string("2024-11-05")))

  // notifications/initialized produces NoReply.
  assert_eq(
    @command.mcp_parse_and_route_line(
      "{\"jsonrpc\":\"2.0\",\"method\":\"notifications/initialized\"}", opts,
    ),
    NoReply,
  )

  // ping returns empty object result.
  let ping = @command.mcp_parse_and_route_line(
    "{\"jsonrpc\":\"2.0\",\"id\":\"p1\",\"method\":\"ping\"}", opts,
  )
  assert_eq(
    ping,
    Reply({
      "jsonrpc": Json::string("2.0"),
      "id": Json::string("p1"),
      "result": Json::object({}),
    }),
  )
}

///|
test "mcp protocol: progressive mode advertises exactly 3 tools and routes search/describe/call" {
  let opts = default_mcp_opts(progressive=true)
  let list_action = @command.mcp_parse_and_route_line(
    "{\"jsonrpc\":\"2.0\",\"id\":10,\"method\":\"tools/list\"}", opts,
  )
  guard list_action is Reply(Object(lobj)) else {
    fail("expected immediate Reply in progressive mode")
  }
  guard lobj.get("result") is Some(Object(lres)) &&
    lres.get("tools") is Some(Array(tools)) else {
    fail("expected tools array")
  }
  assert_eq(tools.length(), 3)
  let names : Array[String] = []
  for t in tools {
    guard t is Object(tobj) else { fail("expected object") }
    guard tobj.get("name") is Some(String(n)) else { fail("expected name") }
    guard tobj.get("inputSchema") is Some(Object(sobj)) &&
      sobj.get("type") == Some(Json::string("object")) else {
      fail("every MCP tool inputSchema must have object root")
    }
    names.push(n)
  }
  assert_eq(names, ["mc_tool_search", "mc_tool_describe", "mc_tool_call"])

  let search = @command.mcp_parse_and_route_line(
    "{\"jsonrpc\":\"2.0\",\"id\":11,\"method\":\"tools/call\",\"params\":{\"name\":\"mc_tool_search\",\"arguments\":{\"query\":\"score\"}}}",
    opts,
  )
  assert_eq(
    search,
    NeedToolSearch(
      id=Json::number(11.0),
      query=Some("score"),
      namespace_filter=None,
      tag=None,
      allow_writes=false,
    ),
  )

  let desc = @command.mcp_parse_and_route_line(
    "{\"jsonrpc\":\"2.0\",\"id\":12,\"method\":\"tools/call\",\"params\":{\"name\":\"mc_tool_describe\",\"arguments\":{\"tool\":\"read_scorecard\",\"schema\":\"ts\"}}}",
    opts,
  )
  assert_eq(
    desc,
    NeedToolDescribe(
      id=Json::number(12.0),
      tool="read_scorecard",
      schema=TypeScript,
    ),
  )

  let call = @command.mcp_parse_and_route_line(
    "{\"jsonrpc\":\"2.0\",\"id\":13,\"method\":\"tools/call\",\"params\":{\"name\":\"mc_tool_call\",\"arguments\":{\"tool\":\"read_document_text\",\"arguments\":{\"path\":\"README.md\"}}}}",
    opts,
  )
  assert_eq(
    call,
    NeedToolCall(
      id=Json::number(13.0),
      tool="read_document_text",
      arguments={ "path": Json::string("README.md") },
      allow_writes=false,
      workspace=None,
    ),
  )
}

///|
test "mcp protocol: LoopbackServerUrl smart constructor accepts loopback origins and rejects non-loopback hosts and paths" {
  let v4 = @app.LoopbackServerUrl("http://127.0.0.1:3090")
  assert_eq(v4.to_string(), "http://127.0.0.1:3090")
  assert_eq(v4.port(), 3090)
  let v4_slash = @app.LoopbackServerUrl("http://127.0.0.1:65535/")
  assert_eq(v4_slash.to_string(), "http://127.0.0.1:65535")
  assert_eq(v4_slash.port(), 65535)
  let v6 = @app.LoopbackServerUrl("http://[::1]:3090")
  assert_eq(v6.to_string(), "http://[::1]:3090")
  assert_eq(v6.port(), 3090)
  let decoded : @app.LoopbackServerUrl = @json.from_json(v4.to_json())
  assert_eq(decoded, v4)
  let parse_loopback = fn(raw : String) -> @app.LoopbackServerUrl? {
    Some(@app.LoopbackServerUrl(raw)) catch {
      _ => None
    }
  }
  assert_true(parse_loopback("http://example.com:8080") is None)
  assert_true(parse_loopback("https://127.0.0.1:3090") is None)
  assert_true(parse_loopback("http://localhost:3090") is None)
  assert_true(parse_loopback("http://127.0.0.1:3090/extra") is None)
  assert_true(parse_loopback("http://127.0.0.1:0") is None)
  assert_true(parse_loopback("http://127.0.0.1:70000") is None)
}
