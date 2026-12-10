///|
/// A schema that the tools CLI installs and checks as a managed bundle.
#derive(Eq, Debug)
pub(all) enum SchemaName {
  /// The schema with an HTML design.
  HtmlDesign
  /// The schema with a narrative Markdown design.
  MoonrockzDesign
}

///|
/// Each schema, in a fixed order.
fn SchemaName::all() -> Array[SchemaName] {
  [HtmlDesign, MoonrockzDesign]
}

///|
/// The schema name as it is in `openspec/config.yaml`, in the lock and on the command line.
pub fn SchemaName::text(self : SchemaName) -> String {
  self.bundle_name().text()
}

///|
/// The bundle name of the install engine.
fn SchemaName::bundle_name(self : SchemaName) -> @bundle.BundleName {
  match self {
    HtmlDesign => HtmlDesign
    MoonrockzDesign => MoonrockzDesign
  }
}

///|
/// The schema with this name, or `None` for a name of no bundled schema.
pub fn SchemaName::parse(text : String) -> SchemaName? {
  SchemaName::all().iter().find_first(schema => schema.text() == text)
}

///|
/// The schema of a bundle name, or `None` for a bundle that is not a schema.
fn schema_of_bundle(name : @bundle.BundleName) -> SchemaName? {
  match name {
    HtmlDesign => Some(HtmlDesign)
    MoonrockzDesign => Some(MoonrockzDesign)
    Factory => None
  }
}

///|
/// The moonrockz-design bundle: the seven files of `openspec/schemas/moonrockz-design/` of the
/// commit that built the binary, sorted by path.
fn moonrockz_design_bundle() -> @bundle.Bundle {
  let files = @moonrockz_design.embedded_files().map(entry => {
    let text = "openspec/schemas/moonrockz-design/\{entry.0}"
    let path = @bundle.ManagedPath(text) catch {
      error => abort("moonrockz-design path \{text}: \{error}")
    }
    @bundle.ManagedFile(path, @utf8.encode(entry.1))
  })
  files.sort_by((a, b) => Compare::compare(a.path(), b.path()))
  @bundle.Bundle(MoonrockzDesign, files~, known=[]) catch {
    error => abort("moonrockz-design bundle: \{error}")
  }
}

///|
/// The bundle of the install engine for `schema`.
pub fn schema_bundle(schema : SchemaName) -> @bundle.Bundle {
  match schema {
    HtmlDesign => html_design_bundle()
    MoonrockzDesign => moonrockz_design_bundle()
  }
}

///|
/// The bundled schema that `openspec/config.yaml` selects, or `None` for a config that does not
/// parse or selects another schema.
fn config_schema(config : String) -> SchemaName? {
  let documents = @yaml.Yaml::load_from_string(config) catch {
    _ => return None
  }
  guard documents is [Map(values)] && values.get("schema") is Some(String(name)) else {
    return None
  }
  SchemaName::parse(name)
}

///|
/// The schema of a check or of setup: the schema that a supported lock names, else the schema that
/// the config selects when it is a bundled schema, else `html-design`.
pub fn checked_schema(lock~ : String?, config~ : String?) -> SchemaName {
  match @bundle.read_lock(@bundle.openspec_layout(), lock) {
    Locked(parsed) if schema_of_bundle(parsed.name()) is Some(schema) => schema
    _ => config.bind(config_schema).unwrap_or(HtmlDesign)
  }
}

///|
/// The schema of an install: the option, else the schema that the previous lock names, else the
/// schema that the config selects when it is a bundled schema, else `html-design`.
pub fn installed_schema(
  option~ : SchemaName?,
  previous~ : @bundle.PreviousLock,
  config~ : String?,
) -> SchemaName {
  match (option, previous) {
    (Some(schema), _) => schema
    (None, Locked(lock)) if schema_of_bundle(lock.name()) is Some(schema) =>
      schema
    _ => config.bind(config_schema).unwrap_or(HtmlDesign)
  }
}

///|
/// One problem of a check of a schema: a problem of the install engine, or a problem of the
/// config.
pub enum SchemaProblem {
  /// A problem of the lock or of a managed file.
  Found(@bundle.Problem)
  /// The repository has no `openspec/config.yaml`.
  MissingConfig
  /// The config does not select the schema of the check.
  WrongSchema(SchemaName)
}

///|
/// A stable code for JSON reports.
pub fn SchemaProblem::code(self : SchemaProblem) -> String {
  match self {
    Found(problem) => problem.code()
    MissingConfig => "missing-file"
    WrongSchema(_) => "schema"
  }
}

///|
/// The repository-relative path that the problem is about.
pub fn SchemaProblem::path(self : SchemaProblem) -> String {
  match self {
    Found(problem) =>
      match problem.file_path() {
        Some(path) => path.text()
        None => lock_path
      }
    MissingConfig | WrongSchema(_) => config_path
  }
}

///|
/// The message, with the texts of the bundled script and of tools 0.2.0.
pub fn SchemaProblem::message(self : SchemaProblem) -> String {
  match self {
    Found(MissingFile(path)) => "Missing file: \{path}"
    Found(UnsupportedLock) => "Unsupported extension lock"
    Found(LegacyLock) =>
      "Extension lock format 1 is from the bundled script. Run mission-control-tools openspec install."
    Found(FileSet) => "Unexpected extension file set"
    Found(MissingDigest(path)) => "Missing digest: \{path}"
    Found(Drift(path)) => "Extension drift: \{path}"
    Found(LineEndings(path)) => line_endings_message(path)
    Found(ToolVersion(recorded~, expected~)) =>
      "Extension lock records \{recorded.name()} \{recorded.version()}; this is \{expected.name()} \{expected.version()}. Run \{expected.name()} openspec install."
    Found(BundleDrift(path, tool)) =>
      "Bundle drift: \{path} differs from \{tool.name()} \{tool.version()}"
    MissingConfig => "Missing file: \{config_path}"
    WrongSchema(schema) => "Default schema must be \{schema.text()}"
  }
}

///|
/// Check a snapshot of `schema` from the bytes that the host read. `None` is a missing file. The
/// problems come in a fixed order: lock, managed files in bundle order, config. The function reads
/// no files.
pub fn check_schema(
  schema : SchemaName,
  lock~ : String?,
  config~ : String?,
  file~ : (@bundle.ManagedPath) -> Bytes?,
  level~ : @bundle.CheckLevel,
) -> Array[SchemaProblem] {
  let bundle = schema_bundle(schema)
  let problems = @bundle.check(
    layout=@bundle.openspec_layout(),
    bundle=_ => bundle,
    expected=schema.bundle_name(),
    lock~,
    file~,
    level~,
  ).map(problem => Found(problem))
  match config {
    None => problems.push(MissingConfig)
    Some(text) =>
      if config_schema(text) != Some(schema) {
        problems.push(WrongSchema(schema))
      }
  }
  problems
}

///|
/// The message of an install refusal of a schema, after `openspec-ext: `. The texts of html-design
/// are the texts of tools 0.2.0.
pub fn schema_refusal_message(
  refusal : @bundle.Refusal,
  tool : @bundle.Tool,
) -> String {
  match refusal {
    LocalEdit(path) =>
      "Local or unmanaged file: \{path}. Review and move it aside before installing."
    LineEndings(path) => line_endings_message(path)
    EditedRetired(path) =>
      "Edited retired file: \{path}. Review it and remove it before installing."
    UnknownLockedPath(path) =>
      "Lock records \{path}, which \{tool.name()} \{tool.version()} does not manage. Restore the lock from version control or use the tool version that the lock records."
    // Tools 0.2.0 had no text for a lock key or a selection that the engine refuses, so these
    // texts come from the engine. The key is escaped and cannot add a line to the output.
    UnsupportedLock(
      InvalidPath(_)
      | InvalidSelection
      | UnknownTopLevelField(_) as reason,
    ) =>
      "Unsupported extension lock (\{reason.message()}); restore it from version control"
    UnsupportedLock(reason) =>
      "Unsupported extension lock (\{lock_error(reason).message()}); restore it from version control"
    SchemaChange(locked~, selected~) =>
      "Lock records \{locked}; this install selects \{selected}. Remove \{lock_path} and the files of \{locked} first to change the schema."
    UnknownSelection(_) | FirstInstallNeedsAgents =>
      "Unsupported extension lock; restore it from version control"
  }
}

///|
/// The lock error of the public API for a lock error of the install engine.
pub fn lock_error_of(error : @bundle.LockError) -> LockError {
  lock_error(error)
}
