// Offline responses for milestone creation and reads. The test changes
// the next answer beside its private copy of this executable.
const fs = require("node:fs");
const path = require("node:path");
const root = path.dirname(process.execPath);
const mode = fs.readFileSync(path.join(root, "answer"), "utf8");
const endpoint = process.argv.at(-1);
const repo = "https://api.github.com/repos/acme/billing";
if (endpoint === "https://api.github.com/user") {
  console.log(JSON.stringify({ id: 42, login: "billing-fixture" }));
  process.exit(0);
}
if (endpoint === repo) {
  console.log(JSON.stringify({ node_id: "R_42", full_name: "acme/billing" }));
  process.exit(0);
}
if (endpoint === repo + "/milestones") {
  if (!process.argv.includes("POST") || !process.argv.includes("--input")) process.exit(1);
  const data = JSON.parse(fs.readFileSync(0, "utf8"));
  const number = mode === "cli" ? 9 : 8;
  const receipt = mode === "cli" ? "cli-created.json" : "created.json";
  fs.writeFileSync(path.join(root, receipt), JSON.stringify(data), { flag: "wx" });
  console.log(JSON.stringify({ ...data, number, url: repo + "/milestones/" + number }));
  process.exit(0);
}
if (mode === "offline" || !process.argv.some(arg => arg.startsWith("query=query Counterpart("))) {
  process.exit(1);
}
const page = nodes => ({ nodes, totalCount: nodes.length, pageInfo: { hasNextPage: false, endCursor: null } });
const milestone = process.argv.includes("number=8") ? {
  number: 8, title: "Invoice corrections", state: "OPEN",
  closedItems: { totalCount: 0 }, items: page([]),
  mergedPulls: { totalCount: 0 }, pulls: page([]),
} : {
  number: 7, title: "Billing fixes", state: "CLOSED",
  closedItems: { totalCount: 1 },
  items: page([
    { id: "I_42", number: 42, state: "OPEN", title: mode === "updated" ? "Edit the postal code" : "Edit the address" },
    { id: "I_43", number: 43, state: "CLOSED", title: "Keep the original invoice" },
  ]),
  mergedPulls: { totalCount: 1 },
  pulls: page([{ number: 8, merged: true, title: "Add a correction form", state: "MERGED" }]),
};
console.log(JSON.stringify({ data: { repository: { nameWithOwner: "acme/billing", milestone } } }));
