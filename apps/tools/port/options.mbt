///|
/// CLI option parsing for `mission-control-tools port status` and `port check`.
/// All option validation runs purely before any filesystem or Git I/O.

///|
/// Why the arguments of a `port` subcommand are not valid (exit code 2).
#derive(Eq, Debug)
pub suberror PortUsageError {
  UnknownOption(String)
  UnexpectedArgument(String)
  MissingValue(String)
  RepeatedOption(String)
  MissingRequiredOption(String)
  InvalidCompareRef(String)
  InvalidManifestPath(String)
  InvalidRepository(String)
}

///|
/// Human-readable message for a `port` usage error.
pub fn PortUsageError::message(self : PortUsageError) -> String {
  match self {
    UnknownOption(name) => "unknown option '\{name}'"
    UnexpectedArgument(text) => "unexpected argument '\{text}'"
    MissingValue(name) => "option '\{name}' requires a value"
    RepeatedOption(name) => "option '\{name}' is given more than one time"
    MissingRequiredOption(name) => "missing required option '\{name}'"
    InvalidCompareRef(text) => "not a compare revision: \{text}"
    InvalidManifestPath(text) =>
      "invalid manifest path '\{text}': must be a safe repository-relative path"
    InvalidRepository(text) => text
  }
}

///|
/// Validated `--compare` revision argument. Cannot be empty, start with `-`,
/// or contain whitespace or control characters.
#derive(Eq, Debug)
pub struct CompareRef {
  priv text : String
}

///|
/// Parse a `--compare` revision string.
pub fn CompareRef::CompareRef(text : String) -> CompareRef raise PortUsageError {
  guard !text.is_empty() &&
    !text.has_prefix("-") &&
    text.iter().all(c => c > ' ' && c != '\u{7f}') else {
    raise InvalidCompareRef(text)
  }
  { text, }
}

///|
/// The raw revision string.
pub fn CompareRef::text(self : CompareRef) -> String {
  self.text
}

///|
/// Output format for `port status` and `port check`.
#derive(Eq, Debug)
pub(all) enum PortForm {
  TextForm
  JsonForm
}

///|
/// Parsed options for `mission-control-tools port status`.
pub struct PortStatusOptions {
  priv repo : @extension.RepositoryPath
  priv manifest : ManifestPath
  priv form : PortForm
}

///|
/// Target repository path (`--repo`, default `.`).
pub fn PortStatusOptions::repo(
  self : PortStatusOptions,
) -> @extension.RepositoryPath {
  self.repo
}

///|
/// Repository-relative manifest path (`--manifest`, default `openspec/port.yaml`).
pub fn PortStatusOptions::manifest(self : PortStatusOptions) -> ManifestPath {
  self.manifest
}

///|
/// Output format (`TextForm` or `JsonForm`).
pub fn PortStatusOptions::form(self : PortStatusOptions) -> PortForm {
  self.form
}

///|
/// Parsed options for `mission-control-tools port check`.
pub struct PortCheckOptions {
  priv source : @extension.RepositoryPath
  priv compare : CompareRef?
  priv repo : @extension.RepositoryPath
  priv manifest : ManifestPath
  priv form : PortForm
}

///|
/// Local source repository path (`--source`, required).
pub fn PortCheckOptions::source(
  self : PortCheckOptions,
) -> @extension.RepositoryPath {
  self.source
}

///|
/// Optional comparison revision (`--compare`).
pub fn PortCheckOptions::compare(self : PortCheckOptions) -> CompareRef? {
  self.compare
}

///|
/// Target repository path (`--repo`, default `.`).
pub fn PortCheckOptions::repo(
  self : PortCheckOptions,
) -> @extension.RepositoryPath {
  self.repo
}

///|
/// Repository-relative manifest path (`--manifest`, default `openspec/port.yaml`).
pub fn PortCheckOptions::manifest(self : PortCheckOptions) -> ManifestPath {
  self.manifest
}

///|
/// Output format (`TextForm` or `JsonForm`).
pub fn PortCheckOptions::form(self : PortCheckOptions) -> PortForm {
  self.form
}

///|
/// Parsed `port` subcommand (`status` or `check`).
pub(all) enum PortCommand {
  PortStatus(PortStatusOptions)
  PortCheck(PortCheckOptions)
}

///|
fn parse_repo_path(
  raw : String,
) -> @extension.RepositoryPath raise PortUsageError {
  @extension.RepositoryPath::RepositoryPath(raw) catch {
    err => raise InvalidRepository("\{err}")
  }
}

///|
fn parse_manifest_opt(raw : String) -> ManifestPath raise PortUsageError {
  ManifestPath(raw) catch {
    _ => raise InvalidManifestPath(raw)
  }
}

///|
/// Parse arguments after `port status`: `[--repo PATH] [--manifest PATH] [--json]`.
pub fn PortStatusOptions::parse(
  args : ArrayView[String],
) -> PortStatusOptions raise PortUsageError {
  let mut repo : @extension.RepositoryPath? = None
  let mut manifest : ManifestPath? = None
  let mut form : PortForm? = None
  let mut rest = args
  while rest is [name, .. tail] {
    match name {
      "--json" => {
        guard form is None else { raise RepeatedOption(name) }
        form = Some(JsonForm)
        rest = tail
      }
      "--repo" => {
        guard repo is None else { raise RepeatedOption(name) }
        guard tail is [value, .. after] else { raise MissingValue(name) }
        repo = Some(parse_repo_path(value))
        rest = after
      }
      "--manifest" => {
        guard manifest is None else { raise RepeatedOption(name) }
        guard tail is [value, .. after] else { raise MissingValue(name) }
        manifest = Some(parse_manifest_opt(value))
        rest = after
      }
      _ =>
        if name.has_prefix("-") {
          raise UnknownOption(name)
        } else {
          raise UnexpectedArgument(name)
        }
    }
  }
  {
    repo: repo.unwrap_or(parse_repo_path(".")),
    manifest: manifest.unwrap_or(ManifestPath::default()),
    form: form.unwrap_or(TextForm),
  }
}

///|
/// Parse arguments after `port check`:
/// `--source PATH [--compare REV] [--repo PATH] [--manifest PATH] [--json]`.
pub fn PortCheckOptions::parse(
  args : ArrayView[String],
) -> PortCheckOptions raise PortUsageError {
  let mut source : @extension.RepositoryPath? = None
  let mut compare : CompareRef? = None
  let mut repo : @extension.RepositoryPath? = None
  let mut manifest : ManifestPath? = None
  let mut form : PortForm? = None
  let mut rest = args
  while rest is [name, .. tail] {
    match name {
      "--json" => {
        guard form is None else { raise RepeatedOption(name) }
        form = Some(JsonForm)
        rest = tail
      }
      "--source" => {
        guard source is None else { raise RepeatedOption(name) }
        guard tail is [value, .. after] else { raise MissingValue(name) }
        source = Some(parse_repo_path(value))
        rest = after
      }
      "--compare" => {
        guard compare is None else { raise RepeatedOption(name) }
        guard tail is [value, .. after] else { raise MissingValue(name) }
        compare = Some(CompareRef(value))
        rest = after
      }
      "--repo" => {
        guard repo is None else { raise RepeatedOption(name) }
        guard tail is [value, .. after] else { raise MissingValue(name) }
        repo = Some(parse_repo_path(value))
        rest = after
      }
      "--manifest" => {
        guard manifest is None else { raise RepeatedOption(name) }
        guard tail is [value, .. after] else { raise MissingValue(name) }
        manifest = Some(parse_manifest_opt(value))
        rest = after
      }
      _ =>
        if name.has_prefix("-") {
          raise UnknownOption(name)
        } else {
          raise UnexpectedArgument(name)
        }
    }
  }
  guard source is Some(src) else { raise MissingRequiredOption("--source") }
  {
    source: src,
    compare,
    repo: repo.unwrap_or(parse_repo_path(".")),
    manifest: manifest.unwrap_or(ManifestPath::default()),
    form: form.unwrap_or(TextForm),
  }
}
