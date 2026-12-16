///|
/// How an option takes its value.
pub(all) enum Arity {
  /// The option takes no value, for example `--json`.
  Flag
  /// The option takes one value, for example `--repo PATH`.
  Value(String)
  /// The option takes one value and can come more than one time, for example
  /// `--require-check NAME`.
  Repeated(String)
}

///|
/// One option of a command.
pub struct CommandOption {
  priv name : String
  priv arity : Arity
  priv required : Bool
}

///|
/// The option name, such as `--json` or `--repo`.
pub fn CommandOption::name(self : CommandOption) -> String {
  self.name
}

///|
/// Whether the option is a flag, takes one value, or can be repeated.
pub fn CommandOption::arity(self : CommandOption) -> Arity {
  self.arity
}

///|
/// Whether the option takes a value after its name.
pub fn CommandOption::takes_value(self : CommandOption) -> Bool {
  !(self.arity is Flag)
}

///|
/// The text of the option in a usage line.
pub fn CommandOption::synopsis(self : CommandOption) -> String {
  match self.arity {
    Flag => "[\{self.name}]"
    Value(value) if self.required => "\{self.name} \{value}"
    Value(value) => "[\{self.name} \{value}]"
    Repeated(value) => "[\{self.name} \{value}]..."
  }
}

///|
/// The section of the help that lists a command.
#derive(Eq)
pub(all) enum Section {
  Main
  OpenSpec
  Standards
  FactoryBundle
  FactoryCheck
  FactoryLedger
  Port
}

///|
/// One command path of the tools CLI with its arguments and options.
pub struct CommandRow {
  priv path : Array[String]
  priv arguments : Array[String]
  priv options : Array[CommandOption]
  priv section : Section
  priv summary : String
}

///|
/// A copy of the command words after the program name.
pub fn CommandRow::path(self : CommandRow) -> Array[String] {
  self.path.copy()
}

///|
/// The names of the positional arguments. A name in brackets is optional.
pub fn CommandRow::arguments(self : CommandRow) -> Array[String] {
  self.arguments.copy()
}

///|
/// A copy of the options accepted by this command.
pub fn CommandRow::options(self : CommandRow) -> Array[CommandOption] {
  self.options.copy()
}

///|
/// The help section that lists this command.
pub fn CommandRow::section(self : CommandRow) -> Section {
  self.section
}

///|
/// The one-line summary shown in help output.
pub fn CommandRow::summary(self : CommandRow) -> String {
  self.summary
}

///|
/// The words of the command after the program name.
pub fn CommandRow::name(self : CommandRow) -> String {
  self.path.iter().join(" ")
}

///|
/// The option of the row with this name.
pub fn CommandRow::option(self : CommandRow, name : String) -> CommandOption? {
  for option in self.options {
    if option.name == name {
      return Some(option)
    }
  }
  None
}

///|
fn flag(name : String) -> CommandOption {
  { name, arity: Flag, required: false, }
}

///|
fn value(
  name : String,
  placeholder : String,
  required~ : Bool = false,
) -> CommandOption {
  { name, arity: Value(placeholder), required, }
}

///|
fn repeated(name : String, placeholder : String) -> CommandOption {
  { name, arity: Repeated(placeholder), required: false, }
}

///|
fn row(
  path : Array[String],
  section : Section,
  summary : String,
  arguments~ : Array[String] = [],
  options~ : Array[CommandOption] = [],
) -> CommandRow {
  { path, arguments, options, section, summary, }
}

///|
/// The options of each ledger subcommand: the repository and the storage of the ledger.
fn ledger_options(extra : Array[CommandOption]) -> Array[CommandOption] {
  [
    value("--repo", "PATH"),
    value("--storage", "KIND"),
    value("--branch", "NAME"),
    value("--store-path", "PATH"),
    ..extra,
  ]
}

///|
fn ledger(
  name : String,
  summary : String,
  options : Array[CommandOption],
  arguments~ : Array[String] = ["CHANGE"],
) -> CommandRow {
  row(
    ["factory", name],
    FactoryLedger,
    summary,
    arguments~,
    options=ledger_options(options),
  )
}

///|
/// The other names of the `help` rows. `--help` and `-h` parse as `help` at each level.
pub let help_aliases : ReadOnlyArray[String] = ["--help", "-h"]

///|
/// Each command path of the tools CLI, in the order of the help.
pub fn table() -> Array[CommandRow] {
  [
    row(["help"], Main, "Print this help"),
    row(["version"], Main, "Print the tools version", options=[flag("--json")]),
    row(["openspec", "help"], OpenSpec, "Print this help"),
    row(
      ["openspec", "check"],
      OpenSpec,
      "Check the installed schema without writing",
      arguments=["[REPOSITORY]"],
      options=[flag("--bundle"), flag("--json")],
    ),
    row(
      ["openspec", "install"],
      OpenSpec,
      "Install or update a schema (html-design or moonrockz-design) and its lock",
      arguments=["[REPOSITORY]"],
      options=[value("--schema", "SCHEMA")],
    ),
    row(
      ["openspec", "setup"],
      OpenSpec,
      "Check the snapshot and regenerate the core agent skills",
      arguments=["[REPOSITORY]"],
    ),
    row(
      ["factory", "help"],
      FactoryBundle,
      "Print the help of the factory commands",
    ),
    row(
      ["factory", "install"],
      FactoryBundle,
      "Install or update the factory skills, language profile, template, and agent wrappers",
      options=[
        value("--agents", "LIST"),
        value("--profile", "PROFILE"),
        value("--repo", "PATH"),
      ],
    ),
    row(
      ["factory", "check"],
      FactoryBundle,
      "Check the installed factory files without writing",
      options=[flag("--bundle"), flag("--json"), value("--repo", "PATH")],
    ),
    row(
      ["factory", "converge"],
      FactoryCheck,
      "Report the delivery convergence facts of the current branch",
      options=[
        value("--base", "<ref>"),
        value("--max-lines", "<n>"),
        value("--max-commits", "<n>"),
        flag("--json"),
      ],
    ),
    ledger("open", "Open the ledger of a change", [
      value("--base-branch", "BRANCH"),
      value("--openspec-change", "CHANGE"),
      value("--loop-threshold", "N"),
      repeated("--require-check", "CHECK"),
    ]),
    ledger("close", "Close the ledger of a change as merged or abandoned", [
      value("--merged", "REVISION"),
      value("--pr-url", "URL"),
      value("--abandoned", "REASON"),
    ]),
    ledger("record-review", "Record a review and its findings", [
      value("--review-id", "ID"),
      value("--kind", "KIND"),
      value("--scope", "SCOPE"),
      value("--revision", "REVISION"),
      value("--reviewer", "NAME"),
      repeated("--finding", "JSON"),
    ]),
    ledger(
      "authorize-review",
      "Record the authorization of the owner for one more review of a scope",
      [
        value("--kind", "KIND"),
        value("--scope", "SCOPE"),
        value("--authorized-by", "NAME"),
        value("--reason", "TEXT"),
      ],
    ),
    ledger("close-finding", "Close a finding with passing, fresh evidence", [
      value("--finding-id", "ID"),
      value("--evidence-id", "ID"),
      value("--note", "TEXT"),
      repeated("--input-digest", "DIGEST"),
    ]),
    ledger("record-evidence", "Record the evidence of a check", [
      value("--evidence-id", "ID"),
      value("--check", "CHECK"),
      value("--kind", "KIND"),
      value("--reproduced-by", "TEXT"),
      value("--obligation", "TEXT"),
      value("--revision", "REVISION"),
      value("--input-digest", "DIGEST"),
      value("--target-env", "TEXT"),
      value("--command", "TEXT"),
      value("--outcome", "OUTCOME"),
      value("--detail", "TEXT"),
      repeated("--addresses-finding", "ID"),
      repeated("--addresses-situation", "ID"),
    ]),
    ledger("open-situation", "Open a situation", [
      value("--situation-id", "ID"),
      value("--kind", "KIND"),
      value("--summary", "TEXT"),
      value("--input-digest", "DIGEST"),
      value("--check", "CHECK"),
    ]),
    ledger("record-attempt", "Record an attempt on a situation", [
      value("--situation-id", "ID"),
      value("--input-digest", "DIGEST"),
      value("--outcome", "OUTCOME"),
      value("--detail", "TEXT"),
      value("--evidence-id", "ID"),
    ]),
    ledger("escalate-situation", "Escalate a situation", [
      value("--situation-id", "ID"),
      value("--reason-kind", "KIND"),
      value("--detail", "TEXT"),
    ]),
    ledger("resolve-situation", "Resolve a situation", [
      value("--situation-id", "ID"),
      value("--evidence-id", "ID"),
      value("--mitigated", "TEXT"),
      value("--waived-by", "NAME"),
      value("--reason", "TEXT"),
      repeated("--input-digest", "DIGEST"),
    ]),
    ledger(
      "record-exception",
      "Record an independently approved scope-bound exception for a finding",
      [
        value("--exception-id", "ID"),
        value("--finding-id", "ID"),
        value("--scope", "TEXT"),
        value("--rationale", "TEXT"),
        value("--evidence", "REF"),
        value("--authorized-by", "OWNER"),
        value("--author", "ACTOR"),
        value("--check", "CHECK"),
        value("--input-digest", "DIGEST"),
        value("--recorded-at", "MS"),
        value("--expires-at", "MS"),
      ],
    ),
    ledger(
      "invalidate-exception",
      "Permanently invalidate a recorded finding exception",
      [
        value("--exception-id", "ID"),
        value("--reason", "KIND"),
        value("--new-digest", "DIGEST"),
        value("--by", "OWNER"),
        value("--note", "TEXT"),
        value("--at", "MS"),
      ],
    ),
    ledger(
      "can-attempt",
      "Tell whether one more attempt on a situation is allowed",
      [
        value("--situation-id", "ID"),
        value("--input-digest", "DIGEST"),
        flag("--json"),
      ],
    ),
    ledger("brief", "Print the compact resume brief of a change", [
      value("--now", "MS"),
      repeated("--require-check", "CHECK"),
      repeated("--input-digest", "DIGEST"),
      flag("--json"),
    ]),
    ledger(
      "summary",
      "Print a Markdown summary of a change for a pull request",
      [
        value("--now", "MS"),
        repeated("--require-check", "CHECK"),
        repeated("--input-digest", "DIGEST"),
        flag("--json"),
      ],
    ),
    ledger(
      "health",
      "Print the metrics of all recorded changes",
      [flag("--json")],
      arguments=[],
    ),
    ledger(
      "sync",
      "Synchronize the orphan factory-ledger or consolidated journal branch with a remote",
      [value("--remote", "NAME"), flag("--json")],
      arguments=[],
    ),
    row(
      ["factory", "migrate"],
      FactoryLedger,
      "Verify and migrate legacy factory-ledger streams into __mission-control__ quarterly streams",
      options=[
        value("--repo", "DIR"),
        value("--from-branch", "BRANCH"),
        value("--to-branch", "BRANCH"),
        flag("--json"),
      ],
    ),
    row(["standards", "help"], Standards, "Print this help"),
    row(
      ["standards", "inspect"],
      Standards,
      "Read a live directory and print its manifest and SHA-256",
      arguments=["DIR"],
    ),
    row(
      ["standards", "install"],
      Standards,
      "Install an approved selection or verify the installed copy offline",
      options=[value("--selection", "DIR")],
      arguments=["[REPOSITORY]"],
    ),
    row(
      ["standards", "update"],
      Standards,
      "Replace the graph using a new --selection directory",
      options=[value("--selection", "DIR", required=true)],
      arguments=["[REPOSITORY]"],
    ),
    row(
      ["standards", "check"],
      Standards,
      "Verify the locked graph offline without writing",
      arguments=["[REPOSITORY]"],
    ),
    row(["port", "help"], Port, "Print the help of the port commands"),
    row(
      ["port", "status"],
      Port,
      "Check openspec/port.yaml and target specs without a source checkout",
      options=[
        value("--repo", "PATH"),
        value("--manifest", "PATH"),
        flag("--json"),
      ],
    ),
    row(
      ["port", "check"],
      Port,
      "Check source capability coverage and optional spec drift against a local source clone",
      options=[
        value("--source", "PATH"),
        value("--compare", "REV"),
        value("--repo", "PATH"),
        value("--manifest", "PATH"),
        flag("--json"),
      ],
    ),
  ]
}

///|
/// The row whose path is the longest start of `words`. A help alias as the last word of a path
/// gives the `help` row of that level. Gives `None` when no path starts the words.
pub fn longest_path(words : ArrayView[String]) -> CommandRow? {
  let mut found : CommandRow? = None
  for candidate in table() {
    let path = candidate.path
    guard path.length() <= words.length() else { continue }
    let mut matches = true
    for i, word in path {
      let given = words[i]
      let same = given == word ||
        (word == "help" && help_aliases.contains(given))
      if !same {
        matches = false
        break
      }
    }
    if matches &&
      (found is None || found.unwrap().path.length() < path.length()) {
      found = Some(candidate)
    }
  }
  found
}
