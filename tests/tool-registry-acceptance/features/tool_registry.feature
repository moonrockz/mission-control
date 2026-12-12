Feature: Non-MCP Tool Registry discovery, schema inspection, and policy-gated invocation
  Developers and shell-capable AI agents can discover, inspect, and invoke
  Mission Control tools over authenticated loopback HTTP JSON bodies without MCP.

  Scenario: List read-only tools as versioned JSONL
    Given a running server with a registered demo workspace
    When I run CLI tool command "tool list --format jsonl"
    Then the CLI exits with status 0
    And stdout emits 30 valid "tool.summary" records at version "0.1.0" with only ReadOnly exposed tools

  Scenario: Describe a tool as JSON Schema and as TypeScript
    Given a running server with a registered demo workspace
    When I run CLI tool command "tool describe read_scorecard --schema json --format jsonl"
    Then the CLI exits with status 0
    And stdout emits one "tool.description" record for "read_scorecard" with a JSON Schema
    When I run CLI tool command "tool describe read_scorecard --schema ts"
    Then the CLI exits with status 0
    And stdout contains "export function readScorecard("

  Scenario: Call a workspace-scoped read-only tool via stdin with cwd workspace resolution
    Given a running server with a registered demo workspace
    When I run CLI tool command "tool call read_document_text --stdin --format jsonl" with stdin '{"path":"README.md"}'
    Then the CLI exits with status 0
    And stdout emits one "tool.result" record for "read_document_text" containing "Hello Tool Registry"

  Scenario: Call a tool with a 64 KiB JSON body via stdin
    Given a running server with a registered demo workspace
    When I run a 64 KiB preview_product_draft tool call via stdin
    Then the CLI exits with status 0
    And stdout emits one "tool.result" record for "preview_product_draft" containing "Available"

  Scenario: Mutation tool without --allow-writes is refused with PolicyDenied
    Given a running server with a registered demo workspace
    When I run CLI tool command "tool call add_dictionary_concept --stdin --format jsonl" with stdin '{"pref_label":"Tool","definition":"A callable operation.","alt_labels":[]}'
    Then the CLI exits with status 1
    And stdout emits an "error" record mentioning "PolicyDenied"

  Scenario: InternalRpcOnly tool cannot be invoked via tool call
    Given a running server with a registered demo workspace
    When I run CLI tool command "tool call stop_app --format jsonl"
    Then the CLI exits with status 1
    And stdout emits an "error" record mentioning "ToolNotExposed"

  Scenario: Older running server returning plain HTTP 404 explains how to restart
    Given a running server with a registered demo workspace
    When I run CLI tool list against an older server returning plain HTTP 404
    Then the CLI exits with status 1
    And stderr mentions "0.14.0" and "mission-control stop"

  Scenario: MCP initialize, unknown method recovery, ReadOnly default, and mutation refusal
    Given a running server with a registered demo workspace
    When I run CLI tool command "mcp" with stdin lines:
      """
      {"jsonrpc":"2.0","id":1,"method":"server/discover"}
      {not valid json
      {"jsonrpc":"2.0","id":2,"method":"initialize","params":{"protocolVersion":"2025-11-25"}}
      {"jsonrpc":"2.0","method":"notifications/initialized"}
      {"jsonrpc":"2.0","id":3,"method":"ping"}
      {"jsonrpc":"2.0","id":4,"method":"tools/list"}
      {"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"read_document_text","arguments":{"path":"README.md"}}}
      {"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"add_dictionary_concept","arguments":{"pref_label":"Tool","definition":"Callable.","alt_labels":[]}}}
      """
    Then the CLI exits with status 0
    And stdout emits valid MCP JSON-RPC responses with -32601, -32700, tools capability, ReadOnly tools, read_document_text success, and PolicyDenied for mutation

  Scenario: MCP --progressive advertises exactly 3 discovery tools and calls through mc_tool_call
    Given a running server with a registered demo workspace
    When I run CLI tool command "mcp --progressive" with stdin lines:
      """
      {"jsonrpc":"2.0","id":1,"method":"tools/list"}
      {"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"mc_tool_search","arguments":{"query":"scorecard"}}}
      {"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"mc_tool_call","arguments":{"tool":"read_document_text","arguments":{"path":"README.md"}}}}
      """
    Then the CLI exits with status 0
    And stdout emits 3 progressive MCP tools and returns README content via mc_tool_call

  Scenario: MCP rejects non-loopback --server-url without making any network request
    Given a running server with a registered demo workspace
    When I run CLI tool command "mcp --hosted-token-env MC_TOKEN --server-url http://example.com:8080"
    Then the CLI exits with status 1
    And stderr mentions "loopback" and "example.com"
