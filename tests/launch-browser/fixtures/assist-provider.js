// A local, compiled Claude Code double. It only reads the synthetic test's
// control files and stdin. Never save credential values, even from a test.
import fs from "node:fs";
const exe = process.execPath;
const args = process.argv.slice(2);
const marker = suffix => fs.existsSync(exe + suffix);
if (["--help", "--version"].includes(args[0])) {
  if (process.env.ANTHROPIC_API_KEY) process.exit(2);
  const flags = "--restricted --strict-mcp-config --disable-slash-commands --tools --output-format --include-partial-messages --json-schema --bare --no-session-persistence --system-prompt";
  const missing = marker(".missing") ? fs.readFileSync(exe + ".missing", "utf8") : "";
  const help = flags.split(" ").map(flag => flag === missing
    ? "  " + flag + "-snapshot  Replaces " + flag + " on this release.\n                          " + flag
    : "  " + flag + "  Test option.").join("\n");
  console.log(args[0] === "--version" ? "2.1.345-test" : help);
  process.exit(0);
}
if (process.env.ANTHROPIC_API_KEY !== "synthetic-for-offline-test") process.exit(3);
fs.writeFileSync(exe + ".args", args.join("\n") + "\n");
const safe = ["PATH", "HOME", "TMPDIR", "USERPROFILE", "APPDATA", "LOCALAPPDATA"];
fs.writeFileSync(exe + ".env", Object.entries(process.env)
  .map(([k, v]) => safe.includes(k) ? k + "=" + v + "\n" : k + "\n").join(""));
fs.writeFileSync(exe + ".cwd", process.cwd());
fs.appendFileSync(exe + ".stdin", fs.readFileSync(0, "utf8"));
if (marker(".wait")) {
  fs.writeFileSync(exe + ".started", "active");
  await Bun.sleep(90000);
}
if (marker(".tool")) {
  const name = fs.readFileSync(exe + ".tool", "utf8");
  if (name === "orphan-delta") {
    console.log(JSON.stringify({ type: "stream_event", event: {
      type: "content_block_delta", index: 0, delta: { type: "input_json_delta", partial_json: "{}" },
    } }));
  } else {
    console.log(JSON.stringify({ type: "assistant", message: { content: [{ type: "tool_use", name, id: "offline-tool", input: {} }] } }));
  }
}
if (marker(".failure")) {
  console.error("Private provider diagnostic");
  console.log(JSON.stringify({ type: "assistant", error: fs.readFileSync(exe + ".failure", "utf8") }));
}
console.log(JSON.stringify({
  type: "result", subtype: "success", is_error: false, session_id: "offline",
  result: "Discard this reply", structured_output: { picks: ["product-0", "owner-0", "owner-0", "foreign", "repository"] },
}));
if (marker(".exit")) process.exit(1);
