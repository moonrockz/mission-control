///|
/// The paths that an OpenSpec install guards and does not manage: the config and the folders of
/// the specs and the archived changes.
fn openspec_dirs() -> Array[@bundle.ManagedPath] {
  [fixed("openspec/specs"), fixed("openspec/changes/archive")]
}

///|
/// Install a schema with its lock and config. The schema is `option`, else the schema that the
/// previous lock names, else the schema that the config selects when it is a bundled schema, else
/// `html-design`. A refusal of the install engine (`@bundle.Refusal`) stops the install before any
/// write; `@extension.schema_refusal_message` gives its text. Gives the installed schema.
pub async fn install_schema(
  repository : @extension.RepositoryPath,
  tool : @extension.Tool,
  option : @extension.SchemaName?,
  policy~ : @bundle.InstallPolicy = Strict,
) -> @extension.SchemaName {
  install_schema_with(
    @async.platform,
    repository,
    tool,
    option,
    inspect_path,
    policy~,
  )
}

///|
async fn install_schema_with(
  platform : @types.Platform,
  repository : @extension.RepositoryPath,
  tool : @extension.Tool,
  option : @extension.SchemaName?,
  inspect : async (String) -> PathKind,
  policy~ : @bundle.InstallPolicy = Strict,
) -> @extension.SchemaName {
  let config_path = fixed(@extension.config_path)
  let eng_tool = engine_tool(tool)
  let mut installed = @extension.SchemaName::HtmlDesign
  let _ = install_bundle_with(
    platform,
    repository,
    @bundle.openspec_layout(),
    eng_tool,
    reads=[config_path],
    dirs=openspec_dirs(),
    policy~,
    choose=async fn(previous, read) {
      let mut cached_source : String? = None
      let mut read_done = false
      let read_config = async fn() -> String? {
        if !read_done {
          cached_source = read(config_path).map(bytes => {
            @utf8.decode_lossy(bytes)
          })
          read_done = true
        }
        cached_source
      }
      let schema = match (option, previous) {
        (Some(schema), _) => schema
        (None, Locked(_)) =>
          @extension.installed_schema(option=None, previous~, config=None)
        (None, _) =>
          @extension.installed_schema(
            option=None,
            previous~,
            config=read_config(),
          )
      }
      let bundle = @extension.schema_bundle(schema)
      // Check lock refusals before reading or parsing YAML config so an unreadable or malformed
      // config never masks an unsupported lock, unknown locked path, or schema change.
      if @bundle.lock_refusal(bundle, previous) is Some(refusal) {
        raise Refused(refusal, eng_tool)
      }
      let source = read_config()
      let config = match source {
        Some(text) => @extension.configure_schema(text, schema)
        None => @extension.schema_config(schema)
      }
      installed = schema
      Choice(bundle, selection=@bundle.Selection::empty(), writes=[
        @bundle.ManagedFile(config_path, @utf8.encode(config)),
      ])
    },
    inspect,
  )
  installed
}

///|
/// The tool of the install engine for a tool of the public API. Both have the same rules.
fn engine_tool(tool : @extension.Tool) -> @bundle.Tool {
  @bundle.Tool(tool.module_name(), tool.version()) catch {
    error => abort("tool \{tool.module_name()}: \{error}")
  }
}

///|
/// The check level of the install engine for a check level of the public API.
fn engine_level(level : @extension.CheckLevel) -> @bundle.CheckLevel {
  match level {
    Snapshot => SnapshotLevel
    Bundle(tool) => BundleLevel(engine_tool(tool))
  }
}

///|
/// The result of a check of a schema: the resolved repository root, the schema and the problems,
/// in report order.
pub struct SchemaReport {
  priv root : String
  priv schema : @extension.SchemaName
  priv problems : Array[@extension.SchemaProblem]
}

///|
/// The absolute repository root that the check resolved.
pub fn SchemaReport::root(self : SchemaReport) -> String {
  self.root
}

///|
/// The schema that the check selected.
pub fn SchemaReport::schema(self : SchemaReport) -> @extension.SchemaName {
  self.schema
}

///|
/// A copy of the problems, in report order.
pub fn SchemaReport::problems(
  self : SchemaReport,
) -> Array[@extension.SchemaProblem] {
  self.problems.copy()
}

///|
/// Check the schema that the lock names, else the schema that the config selects when it is a
/// bundled schema, else `html-design`. This never writes files.
pub async fn check_schema(
  repository : @extension.RepositoryPath,
  level : @extension.CheckLevel,
) -> SchemaReport {
  check_schema_with(repository, level, inspect_path)
}

///|
async fn check_schema_with(
  repository : @extension.RepositoryPath,
  level : @extension.CheckLevel,
  inspect : async (String) -> PathKind,
) -> SchemaReport {
  let platform = @async.platform
  let root = @fs.realpath(repository.text())
  let layout = @bundle.openspec_layout()
  let config_path = fixed(@extension.config_path)
  let lock = read_guarded(platform, root, layout.path(), inspect).map(bytes => {
    @utf8.decode_lossy(bytes)
  })
  let config = read_guarded(platform, root, config_path, inspect).map(bytes => {
    @utf8.decode_lossy(bytes)
  })
  let schema = @extension.checked_schema(lock~, config~)
  let bundle = @extension.schema_bundle(schema)
  let files : Map[@bundle.ManagedPath, Bytes?] = Map([])
  for file in bundle.files() {
    files.set(file.path(), read_guarded(platform, root, file.path(), inspect))
  }
  let problems = @extension.check_schema(
    schema,
    lock~,
    config~,
    file=path => files.get(path).unwrap_or(None),
    level=engine_level(level),
  )
  { root, schema, problems, }
}

///|
/// Check the snapshot of the schema that the lock names, require a supported OpenSpec CLI, and
/// generate the core skills in the repository with isolated preferences. Gives the schema.
pub async fn setup_schema(
  repository : @extension.RepositoryPath,
) -> @extension.SchemaName {
  let (version_in, run_init) = openspec_setup_runners()
  setup_schema_with(repository, version_in, run_init)
}

///|
/// `setup_schema` with its two processes passed in, as `setup_with`.
pub async fn setup_schema_with(
  repository : @extension.RepositoryPath,
  version_in : async (String) -> String?,
  run_init : async (String, String, Map[String, String], Array[String]) -> Int32,
) -> @extension.SchemaName {
  let report = check_schema(repository, Snapshot)
  guard report.problems.is_empty() else {
    raise SchemaCheckFailed(report.problems)
  }
  run_setup(report.root, version_in, run_init)
  report.schema
}
