///|
test "assistance accepts only complete success records and classifies explicit service errors" {
  @expect.expect_all(s => {
    s
    .expect(
      assist_frame(
        "{\"type\":\"result\",\"is_error\":false,\"subtype\":\"success\",\"structured_output\":{\"picks\":[]}}",
      )
      is Success,
    )
    .to_be_true()
    s
    .expect(
      assist_frame("{\"type\":\"assistant\",\"error\":\"rate_limit\"}")
      is Issue(Quota),
    )
    .to_be_true()
    s
    .expect(
      assist_frame(
        "{\"type\":\"assistant\",\"error\":\"authentication_failed\"}",
      )
      is Issue(Authentication),
    )
    .to_be_true()
    s
    .expect(
      assist_frame("{\"type\":\"assistant\",\"error\":\"connection_error\"}")
      is Issue(Network),
    )
    .to_be_true()
    s
    .expect(
      assist_frame("{\"type\":\"assistant\",\"message\":\"billing_error\"}")
      is Other,
    )
    .to_be_true()
    for
      frame in [
        "{\"type\":\"system\",\"tools\":[\"Read\"]}", "{\"type\":\"system\",\"plugins\":[\"unknown\"]}",
        "{\"type\":\"system\",\"mcp_servers\":[{}]}", "{\"type\":\"result\",\"subtype\":\"success\"}",
        "{\"type\":\"result\",\"is_error\":true,\"is_error\":false,\"subtype\":\"success\",\"structured_output\":{}}",
      ] {
      s.expect(assist_frame(frame) is Issue(Unknown)).to_be_true()
    }
  })
}

///|
test "assistance requires declared options and ignores references in help prose" {
  let help =
    #|  -r, --restricted  No discovery
    #|  --tools <tools...>  See --bare and --system-prompt
    #|  --json-schema [schema]
    #|  --bare-snapshot  Replaces --bare in this mode
    #|                   --bare
    #|      --system-prompt <text>  Example use
    #| --strict-mcp-config
    #|  --no-session-persistence is unavailable
    #|  Run claude --strict-mcp-config to control MCP.
    #|  --system-prompt-snapshot --system-prompt
    #|  --disable-slash-commands
  let options = assist_options(help)
  @expect.expect_all(s => {
    for
      good in [
        "--restricted", "--tools", "--json-schema", "--disable-slash-commands",
      ] {
      s.expect(options.contains(good)).to_be_true()
    }
    for
      bad in [
        "--bare", "--system-prompt", "--no-session-persistence", "--strict-mcp-config",
      ] {
      s.expect(options.contains(bad)).to_be_false()
    }
  })
}

///|
test "assistance refuses unknown tools and unbound tool results" {
  let use_schema =
    #|{"type":"assistant","message":{"content":[{"type":"tool_use","name":"StructuredOutput","id":"schema"}]}}
  let result =
    #|{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"schema"}]}}
  let read_tool =
    #|{"type":"stream_event","event":{"type":"content_block_start","content_block":{"type":"tool_use","name":"Read","id":"read"}}}
  let server =
    #|{"type":"assistant","message":{"content":[{"type":"server_tool_use","name":"web_search","id":"search"}]}}
  let stream = AssistStream()
  @expect.expect_all(s => {
    for invalid in [read_tool, server, result] {
      s.expect(assist_frame(invalid, stream~) is Issue(Unknown)).to_be_true()
    }
    s.expect(assist_frame(use_schema, stream~) is Other).to_be_true()
    s.expect(assist_frame(result, stream~) is Other).to_be_true()
  })
}

///|
test "assistance accepts partial JSON only in the current schema block" {
  let start =
    #|{"type":"stream_event","event":{"type":"content_block_start","index":1,"content_block":{"type":"tool_use","name":"StructuredOutput","id":"schema"}}}
  let delta =
    #|{"type":"stream_event","event":{"type":"content_block_delta","index":1,"delta":{"type":"input_json_delta","partial_json":"{}"}}}
  let stop =
    #|{"type":"stream_event","event":{"type":"content_block_stop","index":1}}
  let restart =
    #|{"type":"stream_event","event":{"type":"message_start","message":{"id":"new"}}}
  let stream = AssistStream()
  @expect.expect_all(s => {
    s.expect(assist_frame(delta, stream~) is Issue(Unknown)).to_be_true()
    s.expect(assist_frame(start, stream~) is Other).to_be_true()
    s.expect(assist_frame(delta, stream~) is Other).to_be_true()
    for index in ["0", "1.5", "null", "-1"] {
      let wrong = delta.replace_all(old="\"index\":1", new="\"index\":" + index)
      s.expect(assist_frame(wrong, stream~) is Issue(Unknown)).to_be_true()
    }
    for boundary in [stop, restart] {
      s.expect(assist_frame(start, stream~) is Other).to_be_true()
      s.expect(assist_frame(boundary, stream~) is Other).to_be_true()
      s.expect(assist_frame(delta, stream~) is Issue(Unknown)).to_be_true()
    }
  })
}
