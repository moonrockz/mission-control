///|
/// Lines of `name    description`, with the descriptions lined up and at
/// least four spaces between the columns.
fn table(rows : Array[(String, String)]) -> Array[String] {
  let width = rows.fold(init=7, (w, row) => {
    let n = row.0.length()
    if n > w {
      n
    } else {
      w
    }
  })
  rows.map(row => {
    let pad = " ".repeat(width + 4 - row.0.length())
    "  \{row.0}\{pad}\{row.1}"
  })
}

///|
/// The help text: the nouns and the single commands.
pub fn usage() -> String {
  let rows = @contracts.nouns
    .iter()
    .map(n => (n.path_text(), n.description()))
    .collect()
  for command in @contracts.commands {
    if command.noun() is None {
      rows.push((command.path_text(), command.description()))
    }
  }
  (["Usage: mission-control <command>", "", "Commands:"] + table(rows)).join(
    "\n",
  )
}

///|
/// The help text of one noun: its commands.
pub fn noun_usage(noun : @contracts.Noun) -> String {
  let path = noun.path_text()
  let rows = noun.commands().map(c => (c.path_text(), c.description()))
  ([
    "Usage: mission-control \{path} <command>",
    "",
    noun.description(),
    "",
    "Commands:",
  ] +
  table(rows)).join("\n")
}

///|
/// The options of a command, for its usage text.
fn options_of(
  command : @contracts.Command,
) -> (String, Array[(String, String)]) {
  let format = (
    "--format text|jsonl", "Write text (the default) or JSONL records",
  )
  let validate = [
    (
      "--select KEY=VALUE", "Keep the documents that match (type, status, tag, bundle or a field)",
    ),
    (
      "--related[=DEPTH]", "Add the documents linked to the targets (depth 1 by default)",
    ),
    (
      "--direction both|out|in", "The link direction of --related (both by default)",
    ),
    ("--stdin", "Read targets from standard input: JSONL records or paths"),
    ("--use NAME|PATH", "Turn on a built-in profile or a rule pack"),
    ("--severity RULE=LEVEL", "Set the severity of a rule: error, warn or info"),
    ("--skip RULE", "Turn off an overridable rule"),
    ("--strict", "Fail for warnings too"),
    format,
  ]
  let instance = (
    "--instance NAME", "Use this instance, not the one of MISSION_CONTROL_INSTANCE",
  )
  let root = (
    "--root FOLDER", "The workspace root (the working directory by default)",
  )
  let port = ("--port PORT", "Start the server on this port (0 is a free port)")
  let verbose = (
    "--verbose", "Also write the steps of the log to standard error",
  )
  match command {
    Kb(Validate) => ("[TARGET...]", validate)
    Kb(Rules(List)) => ("[TARGET...]", validate)
    Kb(Rules(Show)) => ("RULE [TARGET...]", validate)
    Kb(Rules(Check)) | Kb(Rules(Test)) => ("[PACK...]", [format])
    Kb(Profiles(Show)) => ("NAME", [format])
    Kb(Profiles(List)) | Config(Show) => ("", [format])
    Project(Add) =>
      (
        "FOLDER",
        [
          ("--title TITLE", "Set the display title of the project"),
          ("--caption TEXT", "Set a short description of the project"),
          instance,
          format,
        ],
      )
    Project(Remove) => ("PROJECT", [instance, format])
    Project(List) => ("", [instance, format])
    Project(Show) => ("[PROJECT]", [instance, format])
    Workspace(List) => ("[PROJECT]", [instance, format])
    Workspace(Show) => ("[WORKSPACE]", [instance, format])
    Workspace(Sources) => ("[WORKSPACE]", [instance, format])
    Workspace(Create) =>
      (
        "PATH --branch BRANCH",
        [
          ("--branch BRANCH", "Branch name for the new Git worktree"),
          ("--project PROJECT", "Target project (defaults to current folder)"),
          ("--from REF", "Starting commit or branch when creating a new branch"),
          instance,
          format,
        ],
      )
    Workspace(Rename) => ("BRANCH [WORKSPACE]", [instance, format])
    Workspace(Reset) =>
      (
        "[WORKSPACE]",
        [
          ("--to REF", "Target commit or branch to reset to (default HEAD)"),
          ("--hard", "Discard uncommitted changes before resetting"),
          instance,
          format,
        ],
      )
    Workspace(Delete) =>
      (
        "WORKSPACE",
        [
          ("--force", "Force removal even with uncommitted changes"),
          instance,
          format,
        ],
      )
    Run(List) => ("[PROJECT]", [instance, format])
    Product(List) =>
      (
        "[PROJECT]",
        [
          (
            "--include-archived", "Include archived products, suites, and components",
          ),
          instance,
          format,
        ],
      )
    Product(Create) =>
      (
        "[PROJECT] --kind KIND --title TITLE",
        [
          ("--kind KIND", "Resource kind: product, suite, or component"),
          ("--title TITLE", "Display title"),
          ("--bundle DIR", "Target OKF bundle directory (default kb/<slug>)"),
          ("--path PATH", "Document path inside bundle (default /product.md)"),
          (
            "--no-bootstrap", "Do not scaffold index.md when target bundle does not exist",
          ),
          ("--description TEXT", "Short description"),
          ("--version VER", "Version label"),
          (
            "--versioning-strategy STRAT", "Versioning strategy (semver, calver, date, or custom)",
          ),
          (
            "--lifecycle STAGE", "Lifecycle stage (experimental, active, deprecated, or custom)",
          ),
          ("--owner OWNER", "Owning team or person"),
          ("--charter TEXT", "Inline charter preamble text"),
          ("--charter-path PATH", "Linked charter document path"),
          ("--attr KEY=VALUE", "Custom frontmatter attribute (repeatable)"),
          instance,
          format,
        ],
      )
    Product(Update) =>
      (
        "[PROJECT] --bundle BUNDLE --path PATH",
        [
          ("--bundle BUNDLE", "Target bundle label"),
          ("--path PATH", "Target document path inside bundle"),
          ("--title TITLE", "Update display title"),
          ("--description TEXT", "Update description"),
          ("--version VER", "Update version label"),
          ("--versioning-strategy STRAT", "Update versioning strategy"),
          ("--lifecycle STAGE", "Update lifecycle stage"),
          ("--owner OWNER", "Update owner"),
          ("--charter TEXT", "Update inline charter preamble"),
          ("--charter-path PATH", "Switch to linked charter document"),
          ("--attr KEY=VALUE", "Upsert custom attribute (repeatable)"),
          ("--remove-attr KEY", "Remove custom attribute (repeatable)"),
          instance,
          format,
        ],
      )
    Product(Archive) =>
      (
        "[PROJECT] --bundle BUNDLE --path PATH",
        [
          ("--bundle BUNDLE", "Target bundle label"),
          ("--path PATH", "Target document path inside bundle"),
          ("--note TEXT", "Optional archive note"),
          (
            "--children MODE", "Active children policy: refuse (default), cascade, or detach",
          ),
          instance,
          format,
        ],
      )
    Product(Restore) =>
      (
        "[PROJECT] (--bundle BUNDLE --path PATH | --trash-id ID)",
        [
          ("--bundle BUNDLE", "Archived resource bundle label"),
          ("--path PATH", "Archived resource document path"),
          ("--trash-id ID", "Recycle bin entry ULID to restore"),
          instance,
          format,
        ],
      )
    Product(Bin) =>
      (
        "[PROJECT] --bundle BUNDLE --path PATH",
        [
          ("--bundle BUNDLE", "Target bundle label"),
          ("--path PATH", "Target document path inside bundle"),
          (
            "--children MODE", "Active children policy: refuse (default), cascade, or detach",
          ),
          instance,
          format,
        ],
      )
    Product(Trash) => ("[PROJECT]", [instance, format])
    Product(Purge) =>
      (
        "[PROJECT] (--trash-id ID | --all) --yes",
        [
          ("--trash-id ID", "Permanently delete one recycle bin entry"),
          ("--all", "Permanently delete every recycle bin entry"),
          ("--yes", "Required confirmation for permanent deletion"),
          instance,
          format,
        ],
      )
    Dictionary(Show) =>
      (
        "[TERM]",
        [
          ("--intrinsic", "Also show the terms of the intrinsic vocabulary"),
          root,
          format,
        ],
      )
    Dictionary(Add) =>
      (
        "LABEL --definition TEXT",
        [
          ("--definition TEXT", "The definition of the concept, in English"),
          ("--alt LABEL", "A non-preferred label (use the option for each one)"),
          (
            "--file PATH", "The Turtle file in .mission-control/dictionary (local.ttl by default)",
          ),
          ("--iri IRI", "The IRI of the concept, not one from the label"),
          root,
          format,
        ],
      )
    Dictionary(Alias) => ("TERM LABEL", [root, format])
    Dictionary(Deprecate) =>
      (
        "TERM",
        [
          ("--replaced-by OTHER", "The term to use in place of this term"),
          root,
          format,
        ],
      )
    Dictionary(Audit) => ("PATH...", [root, format])
    Dictionary(Format) =>
      (
        "[FILE...]",
        [
          (
            "--check", "Write no file, and exit with 1 when a file is not canonical",
          ),
          root,
          format,
        ],
      )
    Web =>
      (
        "[FOLDER]",
        [
          instance,
          port,
          ("--no-open", "Print the link and do not open the browser"),
          format,
        ],
      )
    Token =>
      (
        "",
        [
          instance,
          ("--no-copy", "Do not copy the access code to the clipboard"),
          format,
        ],
      )
    Desktop(Open) => ("[FOLDER]", [instance, format])
    Desktop(Install) =>
      (
        "",
        [
          ("--instance NAME", "Install the app for this instance only"),
          ("--version X.Y.Z", "Install this version, not the newest one"),
          (
            "--from FOLDER", "Use the files of a release in this folder, and no network",
          ),
          verbose,
          format,
        ],
      )
    Desktop(Update) =>
      (
        "",
        [
          ("--instance NAME", "Update the app of this instance only"),
          verbose,
          format,
        ],
      )
    Status => ("", [("--instance NAME", "Show this instance only"), format])
    Stop => ("", [instance, format])
    Serve => ("", [instance, port, format])
    Mcp =>
      (
        "",
        [
          instance,
          ("--workspace WORKSPACE", "Default workspace ID or folder path"),
          ("--read-only", "Expose only ReadOnly tools (default)"),
          ("--allow-writes", "Permit WorkspaceMutation tools"),
          (
            "--progressive", "Expose 3 compact discovery tools (mc_tool_search, mc_tool_describe, mc_tool_call)",
          ),
          (
            "--hosted-token-env VAR", "Read hosted turn-scoped tool token from environment variable VAR",
          ),
          (
            "--server-url URL", "Loopback Mission Control server URL for hosted token mode",
          ),
        ],
      )
    Doctor =>
      ("", [("--fix", "Run safe non-destructive setup repairs"), format])
    Agent(Providers) =>
      (
        "",
        [
          (
            "--workspace WORKSPACE", "Resolve advisory provider preferences for this workspace",
          ),
          instance,
          format,
        ],
      )
    Agent(Actions) =>
      (
        "",
        [
          ("--workspace WORKSPACE", "Resolve actions for this workspace"),
          instance,
          format,
        ],
      )
    Agent(Start) =>
      (
        "PROMPT",
        [
          ("--provider NAME", "Use this CLI agent provider (claude or codex)"),
          (
            "--workspace WORKSPACE", "Workspace ID or folder path (defaults to current folder)",
          ),
          (
            "--mutation-policy MODE", "Mutation policy: read-only (default), isolated-worktree, or workspace-write",
          ),
          ("--model NAME", "Override the provider model for this session"),
          (
            "--action ACTION", "Authoring action (general, author-document, author-data-dictionary, author-rego-rule, resolve-findings)",
          ),
          (
            "--target TARGET", "Target path, prefixed target (doc:, dict:, rule:, part:, resource:), or JSON target",
          ),
          instance,
          format,
        ],
      )
    Agent(Send) => ("SESSION_ID PROMPT", [instance, format])
    Agent(Sessions) =>
      (
        "",
        [
          ("--workspace WORKSPACE", "Filter sessions to this workspace"),
          instance,
          format,
        ],
      )
    Agent(Show) => ("SESSION_ID", [instance, format])
    Agent(Cancel) => ("SESSION_ID", [instance, format])
    Agent(Apply) =>
      (
        "SESSION_ID TURN_ID PROPOSAL_ID",
        [
          (
            "--expected-fingerprint FP", "Require the target file to match this pre-turn raw-byte fingerprint",
          ),
          instance,
          format,
        ],
      )
    Tool(List) =>
      (
        "",
        [
          ("--tag TAG", "Filter tools by tag"),
          ("--namespace NAME", "Filter tools by namespace"),
          (
            "--allow-writes", "Include WorkspaceMutation tools (default lists ReadOnly tools only)",
          ),
          instance,
          format,
        ],
      )
    Tool(Describe) =>
      (
        "TOOL_ID",
        [
          ("--schema FORMAT", "Schema format: json (default) or ts"),
          instance,
          format,
        ],
      )
    Tool(Call) =>
      (
        "TOOL_ID",
        [
          ("--json-arg JSON", "Tool arguments as a JSON object string"),
          ("--stdin", "Read tool arguments JSON object from standard input"),
          (
            "--workspace WORKSPACE", "Workspace ID, name, or folder path (defaults to current folder)",
          ),
          (
            "--allow-writes", "Permit invoking WorkspaceMutation tools (default is ReadOnly)",
          ),
          instance,
          format,
        ],
      )
    Help | Version => ("", [])
  }
}

///|
/// The help text of one command: its arguments and options.
pub fn command_usage(command : @contracts.Command) -> String {
  let (arguments, options) = options_of(command)
  let line = ["Usage: mission-control", command.path_text(), arguments]
    .filter(p => p.length() > 0)
    .join(" ")
  let lines = [line, "", command.description()]
  if options.length() > 0 {
    lines.push("")
    lines.push("Options:")
    lines.append(table(options))
  }
  lines.join("\n")
}
