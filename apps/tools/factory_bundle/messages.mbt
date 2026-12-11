///|
/// The text of a problem of a factory check, after `mission-control-tools factory: `.
pub fn problem_message(problem : @bundle.Problem) -> String {
  match problem {
    MissingFile(path) => "Missing file: \{path}"
    // The factory lock has no legacy format, so the engine does not report `LegacyLock` for it.
    UnsupportedLock | LegacyLock => "Unsupported factory lock"
    FileSet => "Unexpected factory file set"
    MissingDigest(path) => "Missing digest: \{path}"
    Drift(path) => "Drift: \{path}"
    LineEndings(path) => @extension.line_endings_message(path)
    ToolVersion(recorded~, expected~) =>
      "Factory lock records \{recorded.name()} \{recorded.version()}; this is \{expected.name()} \{expected.version()}. Run mission-control-tools factory install."
    BundleDrift(path, tool) =>
      "Bundle drift: \{path} differs from \{tool.name()} \{tool.version()}"
  }
}

///|
/// The text of a refusal of a factory install, after `mission-control-tools factory: `.
pub fn refusal_message(
  refusal : @bundle.Refusal,
  tool : @bundle.Tool,
) -> String {
  let release = "\{tool.name()} \{tool.version()}"
  match refusal {
    LocalEdit(path) =>
      "Local or unmanaged file: \{path}. Review and move it aside before installing."
    LineEndings(path) => @extension.line_endings_message(path)
    EditedRetired(path) =>
      "Edited retired file: \{path}. Review it and remove it before installing."
    UnknownLockedPath(path) =>
      "Lock records \{path}, which \{release} does not manage. Restore the lock from version control or use the tool version that the lock records."
    UnsupportedLock(reason) =>
      "Unsupported factory lock (\{reason.message()}); restore it from version control"
    UnknownSelection(Value(key="agents", value~)) =>
      "Factory lock selects agent \{value}, which \{release} does not know. Use the tool version that the lock records."
    UnknownSelection(Value(key="profile", value~)) =>
      "Factory lock selects profile \{value}, which \{release} does not know. Use the tool version that the lock records."
    UnknownSelection(Key(key)) | UnknownSelection(Value(key~, ..)) =>
      "Factory lock selects \{key}, which \{release} does not know. Use the tool version that the lock records."
    // The factory lock names one bundle, so a schema change cannot happen.
    SchemaChange(locked~, ..) =>
      "Unsupported factory lock (the lock names \{locked.text()}); restore it from version control"
    FirstInstallNeedsAgents =>
      "The first factory install needs --agents, for example --agents claude,codex or --agents all."
  }
}

///|
/// The refusal text when `factory install` has no `--profile` and the lock records no profile.
pub fn missing_profile_message() -> String {
  "Factory install needs --profile, for example --profile moonbit, --profile scala3-sbt-kyo or --profile custom."
}
