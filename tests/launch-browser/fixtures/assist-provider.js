// A local, compiled Claude Code double. It only reads the synthetic test's
// control files and stdin. Never save credential values, even from a test.
import fs from "node:fs";
const exe = process.execPath;
const args = process.argv.slice(2);
const marker = suffix => fs.existsSync(exe + suffix);
// Windows on ARM64 supplies this marker even to a compiled Bun process
// launched with an empty environment. Keep every other key in the assertion.
const implicitArm64 = process.platform === "win32" && process.arch === "arm64" &&
  process.env.PROCESSOR_ARCHITECTURE === "ARM64";
const names = Object.keys(process.env).map(key => key.toUpperCase())
  .filter(key => !(implicitArm64 && key === "PROCESSOR_ARCHITECTURE"));
if (["--help", "--version"].includes(args[0])) {
  if (names.some(key => /^(ANTHROPIC_|CLAUDE_CODE_|AWS_)/.test(key))) process.exit(2);
  fs.writeFileSync(exe + "." + args[0].slice(2) + "-keys", JSON.stringify(names));
  const flags = "--restricted --strict-mcp-config --disable-slash-commands --tools --output-format --include-partial-messages --json-schema --bare --no-session-persistence --system-prompt";
  const missing = marker(".missing") ? fs.readFileSync(exe + ".missing", "utf8") : "";
  const help = flags.split(" ").map(flag => flag === missing
    ? "  " + flag + "-snapshot  Replaces " + flag + " on this release.\n                          " + flag
    : "  " + flag + "  Test option.").join("\n");
  console.log(args[0] === "--version" ? "2.1.345-test" : help);
  process.exit(0);
}
if (process.env.CLAUDE_CODE_USE_BEDROCK === "1") {
  const expected = {
    AWS_ACCESS_KEY_ID: "fixture-id",
    AWS_SECRET_ACCESS_KEY: "fixture-secret",
    AWS_SESSION_TOKEN: "fixture-session",
    AWS_REGION: "us-east-1",
    AWS_EC2_METADATA_DISABLED: "true",
    ANTHROPIC_MODEL: "us.anthropic.claude-sonnet-4-6",
  };
  if (names.includes("ANTHROPIC_API_KEY") ||
      Object.entries(expected).some(([key, value]) => process.env[key] !== value)) process.exit(3);
} else if (process.env.ANTHROPIC_API_KEY !== "synthetic-for-offline-test") process.exit(3);
fs.writeFileSync(exe + ".turn-keys", JSON.stringify(names));
fs.writeFileSync(exe + ".args", args.join("\n") + "\n");
const safe = ["PATH", "HOME", "TMPDIR", "USERPROFILE", "APPDATA", "LOCALAPPDATA"];
fs.writeFileSync(exe + ".env", Object.entries(process.env)
  .map(([k, v]) => safe.includes(k) ? k + "=" + v + "\n" : k + "\n").join(""));
fs.writeFileSync(exe + ".cwd", process.cwd());
const input = fs.readFileSync(0, "utf8");
fs.appendFileSync(exe + ".stdin", input);
const issue = Array.isArray(JSON.parse(input).sources);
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
  result: "Discard this reply",
  structured_output: issue
    ? { suggestions: [{ field: "why", text: "People miss reminders.", evidence: marker(".foreign") ? "s999" : "s1" }] }
    : marker(".associations")
      ? { picks: ["product-0", "product-1", "product-2", "foreign"] }
      : { picks: ["product-0", "owner-0", "owner-0", "foreign", "repository"] },
}));
if (marker(".exit")) process.exit(1);
