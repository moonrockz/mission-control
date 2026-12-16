// Compiled separately in each test. Record comparisons only, never raw argv,
// stdin, environment values, MCP configuration or the hosted tool token.
import fs from "node:fs";
import path from "node:path";

const bin = path.dirname(process.execPath);
const file = name => path.join(bin, name);
const fixture = JSON.parse(fs.readFileSync(file("expected.json"), "utf8"));
const args = process.argv.slice(2);
const option = name => args.includes(name) ? args[args.indexOf(name) + 1] : undefined;
const record = data => fs.appendFileSync(file("calls.jsonl"), JSON.stringify(data) + "\n");
const command = path.basename(process.execPath, ".exe");
const changed = Object.keys(fixture.env).filter(key => process.env[key] !== fixture.env[key]);
const hasKey = "ANTHROPIC_API_KEY" in process.env;
const probe = args.length === 1 && ["--version", "--help"].includes(args[0]);
const call = { command, changed, hasKey };
if (command !== "managed-claude" || (!probe && args[0] !== "-p")) {
  record({ ...call, kind: "unexpected" });
  process.exit(1);
}
if (probe) {
  record({ ...call, kind: args[0], setupProbe: path.basename(process.cwd()).startsWith("probe-") });
  // The December CLI contract deliberately lacks setup-only options like --bare.
  console.log(args[0] === "--version" ? "2.1.339-managed" :
    "--restricted --strict-mcp-config --disable-slash-commands --tools --output-format --include-partial-messages --mcp-config --allowedTools --effort");
  process.exit(0);
}

const handle = "managed-conversation";
const resumed = args.includes("--resume");
const prompt = resumed ? "Continue the review" : "Review this workspace";
const studio = !args.includes("--") && args.includes("--json-schema");
const mcp = option("--mcp-config");
const server = mcp && JSON.parse(fs.readFileSync(mcp, "utf8")).mcpServers["mission-control"];
record({
  ...call, kind: "turn",
  workspace: process.cwd() === fixture.repo,
  model: option("--model") === fixture.model,
  tools: option("--tools") === "Read,Glob,Grep",
  readOnlyMcp: !!server && server.args.includes("--read-only") && !server.args.includes("--allow-writes") &&
    option("--allowedTools")?.startsWith("mcp__mission-control__"),
  stream: option("--output-format") === "stream-json" && args.includes("--include-partial-messages"),
  restricted: ["--restricted", "--disable-slash-commands", "--strict-mcp-config"].every(flag => args.includes(flag)),
  setupFlags: ["--bare", "--no-session-persistence", "--system-prompt"].filter(flag =>
    args.some(arg => arg === flag || arg.startsWith(flag + "="))),
  resume: !resumed ? "new" : option("--resume") === handle ? "same" : "wrong",
  prompt: studio ? fs.readFileSync(0, "utf8").includes("Mode: create") : option("--") === prompt,
  studioScratch: path.basename(path.dirname(process.env.TMPDIR)) === "assist-scratch",
});
const emit = frame => console.log(JSON.stringify(frame));
emit({ type: "system", subtype: "init", session_id: handle, cwd: process.cwd(),
  mcp_servers: [{ name: "mission-control", status: "connected" }] });
if (studio) {
  emit({ type: "result", subtype: "success", is_error: false, session_id: handle, result: "Suggestions ready.",
    structured_output: { suggestions: [{
      field: "Description", value: { TextValue: "Workspace under review." },
      rationale: "From README.md.", source_ids: ["src-1"],
    }, {
      field: "CharterPreamble", value: { TextValue: "Review the workspace." },
      rationale: "From README.md.", source_ids: ["src-1"],
    }] } });
  process.exit(0);
}
const partial = resumed ? "Continuing review" : "Reading workspace";
emit({ type: "stream_event", event: { type: "content_block_delta", delta: { type: "text_delta", text: partial } } });
if (!resumed) {
  // The browser must see the delta before the CLI is allowed to finish.
  for (let i = 0; !fs.existsSync(file("finish")); i++) {
    if (i === 600) process.exit(2);
    await Bun.sleep(50);
  }
}
emit({ type: "result", subtype: "success", is_error: false, session_id: handle, result: partial + " complete" });
