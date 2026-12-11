///|
pub suberror ExtensionError {
  InvalidPath(String)
  InvalidConfig(String)
  InvalidDigest(String)
  InvalidTool(String)
}

///|
/// An explicitly supplied repository location, with no NUL or line breaks.
pub struct RepositoryPath {
  priv value : String
}

///|
pub fn RepositoryPath::RepositoryPath(
  value : String,
) -> RepositoryPath raise ExtensionError {
  guard !value.is_empty() &&
    !value.contains("\u{0000}") &&
    !value.contains("\n") &&
    !value.contains("\r") else {
    raise InvalidPath(
      "Repository path must be nonempty and contain no NUL or line breaks",
    )
  }
  { value, }
}

///|
/// The path as the user gave it.
pub fn RepositoryPath::text(self : RepositoryPath) -> String {
  self.value
}

///|
/// The tool that writes and checks a lock: a module name `owner/name` and its version.
#derive(Eq)
pub struct Tool {
  priv inner : @bundle.Tool
}

///|
#deprecated
pub extend Tool with Eq::{equal, not_equal}

///|
/// `module_name` is `owner/name`, each part lower-case letters, digits and `-`, not empty.
pub fn Tool::Tool(
  module_name : String,
  version : @contracts.Version,
) -> Tool raise ExtensionError {
  let inner = @bundle.Tool(module_name, version) catch {
    _ =>
      raise InvalidTool(
        "Tool module must be owner/name with lower-case letters, digits and -: \{module_name}",
      )
  }
  { inner, }
}

///|
/// The module name, such as `moonrockz/mission-control-tools`.
pub fn Tool::module_name(self : Tool) -> String {
  self.inner.module_name()
}

///|
/// The last part of the module name, which is also the executable name.
pub fn Tool::name(self : Tool) -> String {
  self.inner.name()
}

///|
/// The version of the tool.
pub fn Tool::version(self : Tool) -> @contracts.Version {
  self.inner.version()
}

///|
/// A canonical lower-case SHA-256 digest, parsed once at the lock boundary.
#derive(Eq)
pub struct FileDigest {
  priv value : String
}

///|
#deprecated
pub extend FileDigest with Eq::{equal, not_equal}

///|
/// Parse 64 lower-case hexadecimal characters.
pub fn FileDigest::FileDigest(
  value : String,
) -> FileDigest raise ExtensionError {
  guard value.length() == 64 &&
    value.iter().all(c => (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f')) else {
    raise InvalidDigest("Expected 64 lower-case hexadecimal SHA-256 characters")
  }
  { value, }
}

///|
/// The 64 hexadecimal characters.
pub fn FileDigest::text(self : FileDigest) -> String {
  self.value
}

///|
/// The SHA-256 of the UTF-8 bytes of `text`.
pub fn digest(text : String) -> FileDigest {
  { value: @crypto.bytes_to_hex_string(@crypto.sha256(@utf8.encode(text))), }
}

///|
/// A file that an earlier bundle managed and the current bundle does not. Install deletes it
/// when it still has the digest of the previous lock. Only these fixed paths are ever deleted,
/// whatever other paths a lock names.
#derive(Eq)
pub(all) enum RetiredFile {
  Script
  ScriptFeature
}

///|
#deprecated
pub extend RetiredFile with Eq::{equal, not_equal}

///|
/// Every retired file, in a fixed order.
pub fn retired_files() -> Array[RetiredFile] {
  [Script, ScriptFeature]
}

///|
/// The fixed repository-relative path of the retired file.
pub fn RetiredFile::path(self : RetiredFile) -> String {
  match self {
    Script => "scripts/openspec-ext.mbtx"
    ScriptFeature => "scripts/features/openspec_ext.feature"
  }
}

///|
/// The digests that a lock records, by repository-relative path. The map is private, so a
/// lock cannot change after the parse.
pub struct LockedFiles {
  priv digests : Map[String, FileDigest]
}

///|
/// The digest that the lock records for `path`, if any.
pub fn LockedFiles::get(self : LockedFiles, path : String) -> FileDigest? {
  self.digests.get(path)
}

///|
/// The number of recorded digests.
pub fn LockedFiles::length(self : LockedFiles) -> Int32 {
  self.digests.length()
}

///|
/// A parsed ownership lock.
pub enum Lock {
  /// Format 1, written by `moonrockz/openspec-ext` with the bundled script.
  Legacy(LockedFiles)
  /// Format 2, written by a tool that it names.
  Current(Tool, LockedFiles)
}

///|
/// The digests of either format.
pub fn Lock::files(self : Lock) -> LockedFiles {
  match self {
    Legacy(files) | Current(_, files) => files
  }
}

///|
/// The repository-relative path of the ownership lock.
pub let lock_path : String = "openspec/extensions.lock.json"

///|
/// The repository-relative path of the OpenSpec project config.
pub let config_path : String = "openspec/config.yaml"

///|
/// Why lock text is not a supported lock. Each case names the rule that the text breaks.
pub suberror LockError {
  /// The text is not JSON.
  Syntax
  /// The JSON is not an object, or a required field is missing or has another type.
  MissingField(String)
  /// The `format` is not 1 or 2.
  UnknownFormat(String)
  /// The `extension` is not `html-design`.
  WrongExtension(String)
  /// A format 1 lock names another module than `moonrockz/openspec-ext`.
  WrongModule(String)
  /// A format 2 lock names a tool that is not `owner/name`.
  InvalidToolName(String)
  /// The `version` is not `X.Y.Z`.
  InvalidVersion(String)
  /// The digest of this path is not a lower-case SHA-256.
  InvalidDigest(String)
}

///|
/// A message that names the rule.
pub fn LockError::message(self : LockError) -> String {
  match self {
    Syntax => "the lock is not JSON"
    MissingField(name) => "the lock has no valid field `\{name}`"
    UnknownFormat(text) => "the lock format \{text} is not 1 or 2"
    WrongExtension(text) => "the lock extension \{text} is not html-design"
    WrongModule(text) =>
      "the format 1 lock module \{text} is not moonrockz/openspec-ext"
    InvalidToolName(text) => "the lock tool \{text} is not owner/name"
    InvalidVersion(text) => "the lock version \{text} is not X.Y.Z"
    InvalidDigest(path) => "the lock digest of \{path} is not a SHA-256"
  }
}

///|
pub impl Show for LockError with fn output(self, logger) {
  logger.write_string(self.message())
}

///|
#deprecated
pub extend LockError with Show::{output, to_string}

///|
/// The lock error of the public API for a lock error of the install engine. A key of `files` that
/// is not a managed path makes the `files` field not valid.
fn lock_error(error : @bundle.LockError) -> LockError {
  match error {
    Syntax => Syntax
    MissingField(name) => MissingField(name)
    UnknownFormat(text) => UnknownFormat(text)
    WrongName(text) => WrongExtension(text)
    WrongModule(text) => WrongModule(text)
    InvalidToolName(text) => InvalidToolName(text)
    InvalidVersion(text) => InvalidVersion(text)
    InvalidDigest(path) => InvalidDigest(path)
    InvalidPath(_) => MissingField("files")
    InvalidSelection => MissingField("selection")
    UnknownTopLevelField(name) => MissingField(Json::string(name).stringify())
  }
}

///|
fn locked_files_of(lock : @bundle.BundleLock) -> LockedFiles {
  let digests = Map([])
  for entry in lock.files() {
    digests.set(entry.0.text(), FileDigest::{ value: entry.1.text(), })
  }
  { digests, }
}

///|
/// Parse lock text at the boundary into a format 1 or a format 2 html-design lock. Each key of
/// `files` must be a managed path.
pub fn parse_lock(text : String) -> Lock raise LockError {
  let lock = @bundle.parse_lock(@bundle.openspec_layout(), text) catch {
    error => raise lock_error(error)
  }
  guard lock.name() == HtmlDesign else {
    raise WrongExtension(lock.name().text())
  }
  match lock.writer() {
    Script => Legacy(locked_files_of(lock))
    WrittenBy(tool) => Current({ inner: tool, }, locked_files_of(lock))
  }
}

///|
/// The format 2 lock that `tool` writes for this bundle.
pub fn lock_text(tool : Tool) -> String {
  let target = @bundle.LockTarget(
    @bundle.openspec_layout(),
    html_design_bundle(),
    @bundle.Selection::empty(),
  ) catch {
    error => abort("html-design lock target: \{error}")
  }
  @bundle.lock_text(target, tool.inner)
}

///|
/// Select html-design while preserving the original config's comments and other values.
/// Unsupported YAML layouts are refused before any file is written.
pub fn configure(source : String) -> String raise ExtensionError {
  configure_schema(source, HtmlDesign)
}

///|
/// Select `schema` while preserving the original config's comments and other values.
/// Unsupported YAML layouts are refused before any file is written.
pub fn configure_schema(
  source : String,
  schema : SchemaName,
) -> String raise ExtensionError {
  let name = schema.text()
  let documents = @yaml.Yaml::load_from_string(source) catch {
    _ => raise InvalidConfig("Invalid OpenSpec YAML")
  }
  let values = match documents {
    [Map(values)] => values.copy()
    _ => raise InvalidConfig("OpenSpec config must be one YAML mapping")
  }
  if values.get("schema") == Some(@yaml.Yaml::String(name)) {
    return source
  }
  let lines = source.split("\n").map(l => l.to_owned()).collect()
  let mut found = false
  for i, line in lines {
    if line.has_prefix("schema:") {
      guard !found else { raise InvalidConfig("Duplicate schema keys") }
      lines[i] = "schema: \{name}" +
        (if line.has_suffix("\r") { "\r" } else { "" })
      found = true
    }
  }
  let result = if found {
    lines.join("\n")
  } else {
    guard values.get("schema") is None else {
      raise InvalidConfig(
        "Put the schema key on its own unquoted line before installing",
      )
    }
    if source.has_prefix("---\n") {
      "---\nschema: \{name}\n" + source[4:].to_owned()
    } else {
      "schema: \{name}\n" + source
    }
  }
  values.set("schema", @yaml.Yaml::String(name))
  let parsed = @yaml.Yaml::load_from_string(result) catch {
    _ => raise InvalidConfig("Cannot safely select schema")
  }
  guard parsed == [@yaml.Yaml::Map(values)] else {
    raise InvalidConfig(
      "Cannot change schema without changing project configuration",
    )
  }
  result
}

///|
/// The config that install writes into a repository that has none.
pub fn initial_config() -> String {
  schema_config(HtmlDesign)
}

///|
/// The config that an install of `schema` writes into a repository that has none.
pub fn schema_config(schema : SchemaName) -> String {
  "schema: \{schema.text()}\ngithubCopilot:\n  cloudAgent: false\ncontext: |\n  Follow AGENTS.md and README.md for repository conventions and local tracking.\n"
}

///|
/// Refuse to replace a pre-existing unowned file or a locally edited managed file.
pub fn can_replace(
  file : BundleFile,
  current : String?,
  previous_digest : FileDigest?,
) -> Bool {
  match current {
    None => true
    Some(text) =>
      text == file.content() || previous_digest == Some(digest(text))
  }
}

///|
/// What a retired file needs at install time.
pub enum Retirement {
  /// The file is absent: nothing to do.
  Absent
  /// The file still has the digest of the previous lock: delete it.
  Delete
  /// The file differs from the digest of the previous lock: keep it and stop before any write.
  Edited
  /// No previous lock records the file, so the bundle never owned it: leave it alone.
  Unmanaged
}

///|
/// Decide what install does with `file`, from its current text and the previous lock.
pub fn retirement(
  file : RetiredFile,
  current : String?,
  previous : Lock?,
) -> Retirement {
  match current {
    None => Absent
    Some(text) =>
      match previous.bind(lock => lock.files().get(file.path())) {
        None => Unmanaged
        Some(recorded) => if recorded == digest(text) { Delete } else { Edited }
      }
  }
}

///|
/// An input of a check: the lock, the project config, or a managed file.
#derive(Eq)
pub enum Input {
  LockFile
  Config
  Managed(BundleFile)
}

///|
#deprecated
pub extend Input with Eq::{equal, not_equal}

///|
/// The repository-relative path of the input.
pub fn Input::path(self : Input) -> String {
  match self {
    LockFile => lock_path
    Config => config_path
    Managed(file) => file.path()
  }
}

///|
/// What a check compares the repository with.
pub(all) enum CheckLevel {
  /// The lock digests only, as the bundled script did. Independent of the tool version.
  Snapshot
  /// The lock digests, then the tool and the bundle of this tool.
  Bundle(Tool)
}

///|
/// One problem that a check found.
pub enum Problem {
  MissingFile(Input)
  UnsupportedLock
  LegacyLock
  FileSet
  MissingDigest(BundleFile)
  Drift(BundleFile)
  Schema
  ToolVersion(recorded~ : Tool, expected~ : Tool)
  BundleDrift(BundleFile, Tool)
  /// The file differs from its recorded digest only by CRLF in place of LF.
  LineEndings(BundleFile)
}

///|
/// A stable code for JSON reports.
pub fn Problem::code(self : Problem) -> String {
  match self {
    MissingFile(_) => "missing-file"
    UnsupportedLock => "unsupported-lock"
    LegacyLock => "legacy-lock"
    FileSet => "file-set"
    MissingDigest(_) => "missing-digest"
    Drift(_) => "drift"
    Schema => "schema"
    ToolVersion(..) => "tool-version"
    BundleDrift(_, _) => "bundle-drift"
    LineEndings(_) => "line-endings"
  }
}

///|
/// The repository-relative path that the problem is about, if there is one.
pub fn Problem::path(self : Problem) -> String? {
  match self {
    MissingFile(input) => Some(input.path())
    UnsupportedLock | LegacyLock | FileSet | ToolVersion(..) => Some(lock_path)
    MissingDigest(file)
    | Drift(file)
    | BundleDrift(file, _)
    | LineEndings(file) => Some(file.path())
    Schema => Some(config_path)
  }
}

///|
/// The message. The texts of the bundled script are kept without its source location.
pub fn Problem::message(self : Problem) -> String {
  match self {
    MissingFile(input) => "Missing file: \{input.path()}"
    UnsupportedLock => "Unsupported extension lock"
    LegacyLock =>
      "Extension lock format 1 is from the bundled script. Run mission-control-tools openspec install."
    FileSet => "Unexpected extension file set"
    MissingDigest(file) => "Missing digest: \{file.path()}"
    Drift(file) => "Extension drift: \{file.path()}"
    Schema => "Default schema must be html-design"
    ToolVersion(recorded~, expected~) =>
      "Extension lock records \{recorded.name()} \{recorded.version()}; this is \{expected.name()} \{expected.version()}. Run \{expected.name()} openspec install."
    BundleDrift(file, tool) =>
      "Bundle drift: \{file.path()} differs from \{tool.name()} \{tool.version()}"
    LineEndings(file) => line_endings_message(bundle_file_managed_path(file))
  }
}

///|
fn bundle_file_managed_path(file : BundleFile) -> @bundle.ManagedPath {
  @bundle.ManagedPath(file.path()) catch {
    error => abort("bundle file path \{file.path()}: \{error}")
  }
}

///|
fn schema_is_html_design(config : String) -> Bool {
  config_schema(config) == Some(HtmlDesign)
}

///|
/// The text of a line-ending problem of `path`: the same text for each bundle.
pub fn line_endings_message(path : @bundle.ManagedPath) -> String {
  "Line endings: \{path} has CRLF in place of LF. Add \"\{path} text eol=lf\" to .gitattributes and check the file out again."
}

///|
/// The html-design file at a managed path, if any.
fn bundle_file_at(path : @bundle.ManagedPath) -> BundleFile? {
  files().iter().find_first(file => file.path() == path.text())
}

///|
/// The problem of the public API for a problem of the install engine of html-design. The engine
/// reports a file problem only for a file of the bundle.
fn html_design_problem(problem : @bundle.Problem) -> Problem {
  let file = (path : @bundle.ManagedPath) => {
    match bundle_file_at(path) {
      Some(file) => file
      None =>
        abort("the engine reported \{path}, which html-design does not manage")
    }
  }
  match problem {
    MissingFile(path) if path.text() == lock_path => MissingFile(LockFile)
    MissingFile(path) => MissingFile(Managed(file(path)))
    UnsupportedLock => UnsupportedLock
    LegacyLock => LegacyLock
    FileSet => FileSet
    MissingDigest(path) => MissingDigest(file(path))
    Drift(path) => Drift(file(path))
    LineEndings(path) => LineEndings(file(path))
    ToolVersion(recorded~, expected~) =>
      ToolVersion(recorded={ inner: recorded, }, expected={ inner: expected, })
    BundleDrift(path, tool) => BundleDrift(file(path), { inner: tool, })
  }
}

///|
/// The check level of the install engine.
fn CheckLevel::engine(self : CheckLevel) -> @bundle.CheckLevel {
  match self {
    Snapshot => SnapshotLevel
    Bundle(tool) => BundleLevel(tool.inner)
  }
}

///|
/// Check a snapshot from the texts that the host read. `None` is a missing file. The problems
/// come in a fixed order: lock, managed files in bundle order, config. A missing managed file is
/// reported even when the lock is missing or cannot be read. The function reads no files.
pub fn check_snapshot(
  lock~ : String?,
  config~ : String?,
  file~ : (BundleFile) -> String?,
  level~ : CheckLevel,
) -> Array[Problem] {
  let bundle = html_design_bundle()
  let problems = @bundle.check(
    layout=@bundle.openspec_layout(),
    bundle=_ => bundle,
    expected=HtmlDesign,
    lock~,
    file=path => bundle_file_at(path).bind(file).map(text => @utf8.encode(text)),
    level=level.engine(),
  ).map(html_design_problem)
  match config {
    None => problems.push(MissingFile(Config))
    Some(text) => if !schema_is_html_design(text) { problems.push(Schema) }
  }
  problems
}

///|
pub impl Show for ExtensionError with fn output(self, logger) {
  match self {
    InvalidPath(message)
    | InvalidConfig(message)
    | InvalidDigest(message)
    | InvalidTool(message) => logger.write_string(message)
  }
}

///|
#deprecated
pub extend ExtensionError with Show::{output, to_string}
