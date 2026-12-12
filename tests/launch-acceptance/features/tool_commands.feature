Feature: Non-MCP CLI tool mode
  A developer, script, or shell-capable AI agent discovers, describes, and invokes
  Mission Control tools through the real CLI binary and background server without MCP.

  Scenario: List, describe, and invoke read-only tools and refuse ungated writes
    Given the file "/code/demo/README.md" with the text "# Demo\n\nLaunch tool test.\n"
    When a user runs "mission-control project add /code/demo"
    Then the command exits with 0
    When a user runs "mission-control tool list --format jsonl"
    Then the command exits with 0
    And standard output has "\"tool.summary\""
    And standard output has "\"read_document_text\""
    When a user runs "mission-control tool describe read_scorecard --schema ts"
    Then the command exits with 0
    And standard output has "export function readScorecard("
    When a user runs "mission-control tool call read_document_text --stdin --format jsonl" in "/code/demo" with standard input:
      """
      {"path":"README.md"}
      """
    Then the command exits with 0
    And standard output has "\"tool.result\""
    And standard output has "Launch tool test."
    When a user runs "mission-control tool call add_dictionary_concept --stdin --format jsonl" in "/code/demo" with standard input:
      """
      {"pref_label":"Tool","definition":"Callable.","alt_labels":[]}
      """
    Then the command exits with 1
    And standard output has "PolicyDenied"
    When a user runs "mission-control tool call stop_app --format jsonl"
    Then the command exits with 1
    And standard output has "ToolNotExposed"

  @native_form
  Scenario: Stdio MCP adapter serves initialize, tools/list, tools/call, and progressive mode with no mission-control on PATH
    Given the file "/code/demo/README.md" with the text "# Demo\n\nLaunch MCP test.\n"
    When a user runs "mission-control project add /code/demo"
    Then the command exits with 0
    Given the environment variable "PATH" is ""
    When a user runs "mission-control mcp" in "/code/demo" with standard input:
      """
      {"jsonrpc":"2.0","id":1,"method":"server/discover"}
      {invalid json
      {"jsonrpc":"2.0","id":2,"method":"initialize","params":{"protocolVersion":"2025-11-25"}}
      {"jsonrpc":"2.0","method":"notifications/initialized"}
      {"jsonrpc":"2.0","id":3,"method":"ping"}
      {"jsonrpc":"2.0","id":4,"method":"tools/list"}
      {"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"read_document_text","arguments":{"path":"README.md"}}}
      {"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"add_dictionary_concept","arguments":{"pref_label":"Tool","definition":"Callable.","alt_labels":[]}}}
      """
    Then the command exits with 0
    And standard output has "-32601"
    And standard output has "-32700"
    And standard output has "\"protocolVersion\":\"2025-03-26\""
    And standard output has "Launch MCP test."
    And standard output has "PolicyDenied"
    When a user runs "mission-control mcp --progressive" in "/code/demo" with standard input:
      """
      {"jsonrpc":"2.0","id":1,"method":"tools/list"}
      {"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"mc_tool_call","arguments":{"tool":"read_document_text","arguments":{"path":"README.md"}}}}
      """
    Then the command exits with 0
    And standard output has "mc_tool_search"
    And standard output has "mc_tool_describe"
    And standard output has "mc_tool_call"
    And standard output has "Launch MCP test."
    When a user runs "mission-control mcp --hosted-token-env MC_TOKEN --server-url http://example.com:8080"
    Then the command exits with 1
    And standard error has "loopback"
