// Property-based laws for the pure MCP JSON-RPC 2.0 protocol codec,
// error recovery, loopback URL validation, and progressive discovery (MCP-1).

///|
#derive(Debug)
priv struct McpMethodCase {
  id_num : Int32
  method_idx : UInt32
  progressive : Bool
  allow_writes : Bool
}

///|
impl @quickcheck.Arbitrary for McpMethodCase with fn arbitrary(size, state) {
  let (id_num, method_idx, progressive, allow_writes) : (
    Int32,
    UInt32,
    Bool,
    Bool,
  ) = @quickcheck.Arbitrary::arbitrary(size, state)
  { id_num, method_idx, progressive, allow_writes, }
}

///|
impl @shrink.Shrink for McpMethodCase with fn shrink(_) {
  Iter::empty()
}

///|
let unknown_mcp_methods : ReadOnlyArray[String] = [
  "server/discover", "resources/list", "prompts/list", "sampling/createMessage",
  "custom/unknown", "tools/unknown", "logging/setLevel",
]

///|
test "law: MCP protocol returns -32601 for arbitrary unknown methods and recovers after malformed JSON" {
  @expect.for_all(
    (c : McpMethodCase) => {
      let opts : @command.McpServerOptions = {
        allow_writes: c.allow_writes,
        progressive: c.progressive,
        hosted_mode: false,
        workspace: None,
        server_version: "0.15.0",
      }
      let method_name = unknown_mcp_methods[(c.method_idx %
        unknown_mcp_methods.length().reinterpret_as_uint()).reinterpret_as_int()]
      let req_json : Json = {
        "jsonrpc": Json::string("2.0"),
        "id": Json::number(c.id_num.to_double()),
        "method": Json::string(method_name),
      }
      let unknown_res = @command.mcp_parse_and_route_line(
        req_json.stringify(),
        opts,
      )
      let unknown_ok = match unknown_res {
        Reply(Object(obj)) =>
          obj.get("jsonrpc") == Some(Json::string("2.0")) &&
          obj.get("id") == Some(Json::number(c.id_num.to_double())) &&
          (match obj.get("error") {
            Some(Object(err)) => err.get("code") == Some(Json::number(-32601.0))
            _ => false
          })
        _ => false
      }
      // Malformed JSON always returns -32700 without panicking.
      let malformed_res = @command.mcp_parse_and_route_line(
        "{\"jsonrpc\":\"2.0\",\"id\":\{c.id_num}, broken",
        opts,
      )
      let malformed_ok = match malformed_res {
        Reply(Object(obj)) =>
          match obj.get("error") {
            Some(Object(err)) => err.get("code") == Some(Json::number(-32700.0))
            _ => false
          }
        _ => false
      }
      // Subsequent ping still succeeds.
      let ping_res = @command.mcp_parse_and_route_line(
        "{\"jsonrpc\":\"2.0\",\"id\":\{c.id_num},\"method\":\"ping\"}",
        opts,
      )
      let ping_ok = match ping_res {
        Reply(Object(obj)) =>
          obj.get("result") == Some(Json::object({})) &&
          obj.get("id") == Some(Json::number(c.id_num.to_double()))
        _ => false
      }
      @expect.expect_all(s => {
        s.expect(unknown_ok, label="unknown method yields -32601").to_be_true()
        s
        .expect(malformed_ok, label="malformed JSON yields -32700")
        .to_be_true()
        s.expect(ping_ok, label="ping recovers cleanly").to_be_true()
      })
    },
    count=80,
    max_size=8,
    seed=2026121201UL,
  )
}

///|
#derive(Debug)
priv struct LoopbackUrlCase {
  port : Int32
  use_ipv6 : Bool
  trailing_slash : Bool
  host_idx : UInt32
}

///|
impl @quickcheck.Arbitrary for LoopbackUrlCase with fn arbitrary(size, state) {
  let (port, use_ipv6, trailing_slash, host_idx) : (Int32, Bool, Bool, UInt32) = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  { port, use_ipv6, trailing_slash, host_idx, }
}

///|
impl @shrink.Shrink for LoopbackUrlCase with fn shrink(_) {
  Iter::empty()
}

///|
let non_loopback_hosts : ReadOnlyArray[String] = [
  "example.com", "localhost", "0.0.0.0", "127.0.0.2", "192.168.1.1", "10.0.0.1",
  "127.0.0.1.evil.test",
]

///|
test "law: loopback URL validator accepts valid loopback ports and rejects non-loopback or invalid ports" {
  @expect.for_all(
    (c : LoopbackUrlCase) => {
      let valid_port = c.port.abs() % 65535 + 1
      let slash = if c.trailing_slash { "/" } else { "" }
      let good_url = if c.use_ipv6 {
        "http://[::1]:\{valid_port}\{slash}"
      } else {
        "http://127.0.0.1:\{valid_port}\{slash}"
      }
      let bad_host = non_loopback_hosts[(c.host_idx %
        non_loopback_hosts.length().reinterpret_as_uint()).reinterpret_as_int()]
      let bad_host_url = "http://\{bad_host}:\{valid_port}"
      let https_url = "https://127.0.0.1:\{valid_port}"
      let path_url = "http://127.0.0.1:\{valid_port}/api/tools/call"
      let zero_port_url = "http://127.0.0.1:0"
      let high_port_url = "http://127.0.0.1:65536"
      let parse_loopback = fn(raw : String) -> @app.LoopbackServerUrl? {
        Some(@app.LoopbackServerUrl(raw)) catch {
          _ => None
        }
      }
      @expect.expect_all(s => {
        s
        .expect(
          parse_loopback(good_url) is Some(u) && u.port() == valid_port,
          label="valid loopback accepted: \{good_url}",
        )
        .to_be_true()
        s
        .expect(
          parse_loopback(bad_host_url) is None,
          label="non-loopback host rejected: \{bad_host_url}",
        )
        .to_be_true()
        s
        .expect(
          parse_loopback(https_url) is None,
          label="https scheme rejected",
        )
        .to_be_true()
        s
        .expect(parse_loopback(path_url) is None, label="extra path rejected")
        .to_be_true()
        s
        .expect(parse_loopback(zero_port_url) is None, label="port 0 rejected")
        .to_be_true()
        s
        .expect(
          parse_loopback(high_port_url) is None,
          label="port 65536 rejected",
        )
        .to_be_true()
      })
    },
    count=80,
    max_size=8,
    seed=2026121202UL,
  )
}

///|
test "law: progressive MCP mode always advertises exact 3 discovery tools with object root inputSchema" {
  for allow_writes in [false, true] {
    for hosted_mode in [false, true] {
      let opts : @command.McpServerOptions = {
        allow_writes,
        progressive: true,
        hosted_mode,
        workspace: None,
        server_version: "0.15.0",
      }
      let res = @command.mcp_parse_and_route_line(
        "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/list\"}", opts,
      )
      guard res is Reply(Object(obj)) &&
        obj.get("result") is Some(Object(r)) &&
        r.get("tools") is Some(Array(tools)) else {
        fail("expected tools array")
      }
      let names : Array[String] = []
      for item in tools {
        guard item is Object(tobj) &&
          tobj.get("name") is Some(String(n)) &&
          tobj.get("inputSchema") is Some(Object(sobj)) &&
          sobj.get("type") == Some(Json::string("object")) else {
          fail("invalid progressive tool descriptor")
        }
        names.push(n)
      }
      assert_eq(names, ["mc_tool_search", "mc_tool_describe", "mc_tool_call"])
    }
  }
}
