///|
/// The usage text of a row: its words after the level, its options and its arguments.
fn synopsis(row : CommandRow, skip : Int32) -> String {
  let parts = [..row.path[skip:]]
  for option in row.options {
    parts.push(option.synopsis())
  }
  for argument in row.arguments {
    parts.push(argument)
  }
  parts.iter().join(" ")
}

///|
/// Lines of `synopsis  summary`, with the summaries in one column.
fn columns(entries : Array[(String, String)]) -> Array[String] {
  let mut width = 0
  for entry in entries {
    if entry.0.length() > width {
      width = entry.0.length()
    }
  }
  entries.map(entry => {
    let padding = " ".repeat(width - entry.0.length() + 2)
    "  \{entry.0}\{padding}\{entry.1}"
  })
}

///|
fn is_help(row : CommandRow) -> Bool {
  row.path[row.path.length() - 1] == "help"
}

///|
/// The help text of the tools CLI.
pub fn usage() -> String {
  let entries = []
  for row in table() {
    if row.section
      is (Main | OpenSpec | Standards | FactoryBundle | FactoryCheck | Port) &&
      !is_help(row) {
      entries.push((synopsis(row, 0), row.summary))
    }
  }
  entries.push(
    (
      "factory <subcommand> [OPTIONS] [CHANGE]", "Manage the factory situation and verification ledger",
    ),
  )
  entries.push(("help", "Print this help"))
  [
    "Usage: mission-control-tools <command>",
    "",
    "Commands:",
    ..columns(entries),
    "",
    "REPOSITORY is the repository root. The default is the current directory.",
    "--bundle also compares the lock tool version and the files with this binary.",
    "Run mission-control-tools factory help for the factory subcommands.",
    "Run mission-control-tools port help for the port subcommands.",
  ].join("\n")
}

///|
/// The help text of `port help`: `port status` and `port check` with their options.
pub fn port_help() -> String {
  let entries = []
  for row in table() {
    if row.section is Port && !is_help(row) {
      entries.push((synopsis(row, 1), row.summary))
    }
  }
  [
    "Usage: mission-control-tools port <subcommand> [OPTIONS]",
    "",
    "Port commands:",
    ..columns(entries),
    "",
    "--source PATH is required for port check and must point to the root of a local source Git clone.",
    "--compare REV compares source specs between the pinned commit and REV (for example origin/main).",
    "--repo PATH defaults to the current directory; --manifest PATH defaults to openspec/port.yaml.",
  ].join("\n")
}

///|
/// The help text of `factory help`: the bundle verbs, the ledger subcommands, and the factory
/// checks in separate sections.
pub fn factory_help() -> String {
  let bundle = []
  let checks = []
  let ledger = []
  let common = ledger_options([]).map(option => option.name)
  for row in table() {
    match row.section {
      FactoryBundle if !is_help(row) =>
        bundle.push((synopsis(row, 1), row.summary))
      FactoryCheck => checks.push((synopsis(row, 1), row.summary))
      FactoryLedger => {
        let parts = [row.path[1], ..row.arguments]
        for option in row.options {
          if !common.contains(option.name) {
            parts.push(option.synopsis())
          }
        }
        ledger.push((parts.iter().join(" "), row.summary))
      }
      _ => ()
    }
  }
  let common_synopsis = ledger_options([])
    .map(option => option.synopsis())
    .iter()
    .join(" ")
  [
    "Usage: mission-control-tools factory <subcommand> [OPTIONS]",
    "",
    "Factory bundle:",
    ..columns(bundle),
    "",
    "LIST is all, or agent ids joined with commas: claude, codex, cursor, github-copilot, gemini,",
    "grok, opencode, antigravity, muse. The first install needs --agents; a later install keeps",
    "the selection of .config/factory.lock.json.",
    "",
    "Factory ledger:",
    ..columns(ledger),
    "",
    "Each ledger subcommand also takes \{common_synopsis}.",
    "KIND of --storage is branch, journal, local or in-tree. CHANGE comes after the subcommand.",
    "",
    "Factory checks:",
    ..columns(checks),
  ].join("\n")
}
