// Offline agent for the milestone workflow. The test writes its reply after
// the user creates a campaign, when its ledger identifier is known.
import fs from "node:fs";

const command = process.argv[2];
if (command === "--version") {
  console.log("claude 2.1.339-browser");
} else if (command === "--help") {
  console.log("Usage: claude --restricted --strict-mcp-config --disable-slash-commands --tools --output-format --include-partial-messages --worktree --permission-mode --effort");
} else {
  console.log(JSON.stringify({ type: "system", subtype: "init", session_id: "ext-roadmap-1", cwd: process.cwd() }));
  process.stdout.write(fs.readFileSync(process.execPath + ".reply", "utf8"));
}
