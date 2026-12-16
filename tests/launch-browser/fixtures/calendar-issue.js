// Isolated read-only GitHub CLI for issue planning. Refuse all other commands.
const args = process.argv.slice(2);
if (args.length !== 8 ||
    args.slice(0, 7).join(" ") !== "api --hostname github.com --method GET repos/example/calendar/issues/42 --jq") {
  process.exit(1);
}
process.stdout.write(JSON.stringify({
  url: "https://github.com/example/calendar/issues/42",
  node_id: "I_PRIVATE_42",
  title: "Keep reminders when events move",
  state: "open",
  repository_url: "https://api.github.com/repos/example/calendar",
  number: "42",
  pull_request: false,
}));
