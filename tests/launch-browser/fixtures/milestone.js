// Offline responses for the read-only GitHub milestone query. The test changes
// the next answer beside its private copy of this executable.
const fs = require("node:fs");
const path = require("node:path");
const mode = fs.readFileSync(path.join(path.dirname(process.execPath), "answer"), "utf8");
if (mode === "offline" || !process.argv.some(arg => arg.startsWith("query=query Counterpart("))) {
  process.exit(1);
}
const page = nodes => ({ nodes, totalCount: nodes.length, pageInfo: { hasNextPage: false, endCursor: null } });
const milestone = {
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
