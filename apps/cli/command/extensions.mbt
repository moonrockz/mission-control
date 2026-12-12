///|
/// The module of a used extension, or the reason that the command read no byte of its file.
priv enum Found {
  Module(@extension.ExtensionModule)
  Refused(@extension.UnavailableReason)
}

///|
/// The extensions of a run of the command. A read of a file is asynchronous and the merge of
/// a rule plan is not, so the command reads the file of each used extension one time before
/// the merge. Each rule plan then asks the host again, and so each one has its own call ports.
pub struct RunExtensions {
  priv host : &@extension.ExtensionHost?
  priv found : Map[@extension.ExtensionName, Found]
  /// What the command tells the user about the permit `extensions.project`.
  warnings : ReadOnlyArray[@settings.SettingProblem]
}

///|
/// The extensions of a run that uses none. It asks no host and reads no file.
pub fn RunExtensions::none() -> RunExtensions {
  { host: None, found: Map([]), warnings: [], }
}

///|
/// The state of one extension for one new set of extensions. A name without a declaration
/// has no answer.
fn RunExtensions::state(
  self : RunExtensions,
  name : @extension.ExtensionName,
) -> @extension.ExtensionState? {
  match self.found.get(name) {
    None => None
    Some(Refused(reason)) => Some(Unavailable(reason))
    Some(Module(module_)) =>
      match self.host {
        Some(host) => Some(host.load(module_))
        None => Some(Unavailable(NoHost))
      }
  }
}

///|
/// The source that a rule plan asks. Each set that it opens loads a used extension again
/// from the bytes of the run.
pub fn RunExtensions::source(self : RunExtensions) -> @packs.ExtensionSource {
  @packs.ExtensionSource(() => @extension.ExtensionSet(name => self.state(name)))
}

///|
/// The reason of an extension of a project on a machine without the permit. It names the
/// project file in the form of the output of the run.
fn no_permit(
  paths : KbPaths,
  place : @settings.SearchPlace,
  project_file : String?,
) -> String {
  @core.extension_no_permit_reason(
    project_file.map(file => {
      match
        (Some(@core.FolderPath(file, paths.paths.platform())) catch {
          _ => None
        }) {
        Some(path) => paths.form(path)
        None => place.shown(file)
      }
    }),
  )
}

///|
/// The sentence of a refused file, from the check of a rule pack file.
fn refused_file(error : @packs.PolicyFileError) -> String {
  @core.extension_refused_file_reason(error)
}

///|
/// The largest file of an extension that the command reads.
let max_extension_bytes : Int64 = @core.max_extension_file_bytes

///|
/// The folder from which a relative path of a configuration file starts: the root of the
/// project of the file. `file` is the path of a configuration file, with `/` between names.
fn base_of_config_file(
  paths : @paths.RunPaths,
  file : String,
) -> @core.FolderPath? {
  let path = @core.FolderPath(file, paths.platform()) catch { _ => return None }
  guard path.parent() is Some(dir) else { return None }
  if dir.name() == "mission-control" &&
    dir.parent() is Some(config) &&
    config.name() == ".config" &&
    config.parent() is Some(project) {
    return Some(project)
  }
  // Only the folder with this exact name. A project folder `evil.mission-control` is its
  // own root, and not a folder of configuration in its parent.
  if dir.name() == ".mission-control" && dir.parent() is Some(project) {
    return Some(project)
  }
  Some(dir)
}

///|
/// True when the folder of the path lists the name of the path. It opens no file.
async fn is_listed(
  host : Host,
  paths : KbPaths,
  file : @core.FolderPath,
) -> Bool noraise {
  guard file.parent() is Some(parent) else { return false }
  let dir = paths.dir(parent) catch { _ => return false }
  let entries = host.store.list(dir) catch { _ => return false }
  entries.iter().any(entry => entry.name.to_string() == file.name())
}

///|
/// Checks the file of an extension before a read of its content: for a declaration of a
/// project, that its path and its real path are inside the root of the project, and for each
/// declaration that it is a regular file of at most 67108864 bytes. The check of the written
/// path comes first and looks at no file, so a path with `..` gets the same answer if its
/// target exists or not. The check of the real path comes before each other look, so the
/// command does not open the target of a link out of the project. Each reason names a path
/// in the form of the output of the run.
async fn check_extension_file(
  host : Host,
  paths : KbPaths,
  shown : String,
  file : @core.FolderPath,
  required_root : @core.FolderPath?,
) -> Result[Unit, String] noraise {
  let style = path_style(paths)
  let (real_path, real_root) : (@core.FolderPath, String?) = match
    required_root {
    None => (file, None)
    Some(root) => {
      guard root.contains(file) else {
        return Err(refused_file(OutsideRoot(path=shown, root=paths.form(root))))
      }
      guard (host.real_folder_strict)(root) is Some(resolved_root) else {
        return Err(
          "the command cannot resolve the real path of the project folder `\{paths.form(root)}` of the file `\{shown}`",
        )
      }
      let real_root = resolved_root.to_string()
      let outside = refused_file(OutsideRoot(path=shown, root=paths.form(root)))
      guard (host.real_folder_strict)(file) is Some(resolved_target) else {
        // A file that is absent has no real path. Its nearest folder that exists shows if
        // the path leaves the project through a link, and the command lists no folder
        // out of the project to learn if a file is there.
        let mut current = file.parent()
        let mut inside = false
        while true {
          guard current is Some(folder) && root.contains(folder) else { break }
          match (host.real_folder_strict)(folder) {
            Some(real_dir) => {
              inside = @packs.policy_path_contained_in(
                real_dir.to_string(),
                real_root,
                style=Some(style),
              )
              break
            }
            None => current = folder.parent()
          }
        }
        guard inside else { return Err(outside) }
        return Err(
          if is_listed(host, paths, file) {
            "the command cannot resolve the real path of the file `\{shown}`"
          } else {
            @core.extension_absent_file_reason(shown)
          },
        )
      }
      guard @packs.policy_path_contained_in(
        resolved_target.to_string(),
        real_root,
        style=Some(style),
      ) else {
        return Err(outside)
      }
      (resolved_target, Some(real_root))
    }
  }
  let probed = match tree_path(host, real_path) {
    Some(path) => host.config_files.probe(path)
    None => None
  }
  let (kind, size) : (@packs.PolicyFileKind, Int64) = match probed {
    Some(found) => found
    // No answer: the path is absent, or the files of this host give no kind and no size. The
    // read then finds an absent file, and it checks the size.
    None => {
      let is_folder = match (Some(paths.dir(file)) catch { _ => None }) {
        Some(dir) => (Some(host.store.list(dir)) catch { _ => None }) is Some(_)
        None => false
      }
      (if is_folder { Directory } else { Regular }, 0L)
    }
  }
  match
    @packs.check_policy_file(
      display_path=shown,
      real_path=real_path.to_string(),
      required_root=real_root,
      kind~,
      size~,
      limit=max_extension_bytes,
      style=Some(style),
    ) {
    Ok(_) => Ok(())
    Err(error) => Err(refused_file(error))
  }
}

///|
/// Finds the file of a declaration, checks it and reads its bytes. A path of a declaration
/// is relative to the root of the project of its file, with `/` or `\` between names.
async fn read_extension(
  host : Host,
  paths : KbPaths,
  extension : @settings.DeclaredExtension,
) -> Found noraise {
  let declaration = extension.declaration
  let text = declaration.file.as_str()
  let refused = (reason : String) => Found::Refused(FileRefused(reason))
  let of_project = extension.trust is OfProject
  if of_project && declaration.file.is_absolute() {
    return refused(@core.extension_absolute_file_reason(text))
  }
  let working = paths.working()
  let base = match extension.file_origin {
    Some(origin) => base_of_config_file(paths.paths, origin).unwrap_or(working)
    None => working
  }
  let file = paths.paths.resolve_in_file(text, base) catch {
    error => return refused(error.message())
  }
  let shown = paths.declared(file, text)
  let required_root = if of_project {
    guard extension.project_origin is Some(origin) &&
      base_of_config_file(paths.paths, origin) is Some(root) else {
      return refused(
        "the command cannot find the project of the declaration of the file `\{shown}`",
      )
    }
    Some(root)
  } else {
    None
  }
  if check_extension_file(host, paths, shown, file, required_root)
    is Err(reason) {
    return refused(reason)
  }
  let path = paths.file(file) catch {
    _ => return refused(@core.extension_absent_file_reason(shown))
  }
  let bytes = host.store.read_bytes(path) catch {
    _ => return refused(@core.extension_absent_file_reason(shown))
  }
  let size = bytes.length().to_int64()
  if size > max_extension_bytes {
    return refused(
      refused_file(TooLarge(path=shown, size~, limit=max_extension_bytes)),
    )
  }
  Module(
    @extension.ExtensionModule(
      declaration.name,
      bytes,
      digest?=declaration.digest,
      limits=declaration.limits,
    ),
  )
}

///|
/// The permit `extensions.project` of the machine, and what the command tells the user about
/// it. Only the own files of the machine and the environment give the permit. When they do
/// not load, or the value is wrong, the permit is `deny`.
async fn project_permit(
  host : Host,
) -> (@settings.ProjectExtensions, ReadOnlyArray[@settings.SettingProblem]) noraise {
  let app = @settings.AppConfig::load(host.config_files, host.search_place()) catch {
    _ => return (Deny, [])
  }
  let extensions = app.extensions()
  let permit = match extensions.settings {
    Ok(settings) => settings.project
    Err(_) => Deny
  }
  (permit, extensions.warnings)
}

///|
/// Prepares the extensions of a run, with the steps of the design in their order: a name
/// that nothing uses and a name without a declaration read nothing; then the host of the
/// program, the trust of the declaration and the permit of the machine, which read no file;
/// then the checks of the file and one read of its bytes.
async fn run_extensions(
  host : Host,
  paths : KbPaths,
  config : @config.Config,
  settings : @settings.KbSettings,
  uses : ArrayView[@extension.ExtensionName],
) -> RunExtensions noraise {
  let used = settings.extensions
    .iter()
    .filter(declaration => uses.contains(declaration.name))
    .collect()
  guard !used.is_empty() else { return RunExtensions::none() }
  let place = host.search_place()
  let found : Map[@extension.ExtensionName, Found] = Map([])
  // The own files of the machine give the permit and the trust of a declaration. When they
  // do not load, the command trusts no declaration and has no permit.
  let app = Some(@settings.AppConfig::load(host.config_files, place)) catch {
    _ => None
  }
  guard app is Some(app) else {
    for declaration in used {
      found[declaration.name] = Refused(NoPermit(no_permit(paths, place, None)))
    }
    return { host: host.extension_host, found, warnings: [], }
  }
  let extensions = app.extensions()
  let permit = match extensions.settings {
    Ok(settings) => settings.project
    Err(_) => Deny
  }
  for extension in app.declared_extensions(config, settings) {
    let name = extension.declaration.name
    guard uses.contains(name) else { continue }
    found[name] = if host.extension_host is None {
      Refused(NoHost)
    } else if extension.trust is OfProject && permit is Deny {
      Refused(NoPermit(no_permit(paths, place, extension.project_origin)))
    } else {
      read_extension(host, paths, extension)
    }
  }
  { host: host.extension_host, found, warnings: extensions.warnings, }
}

///|
/// The extensions of a run of the command in the working directory of the host, for the
/// names that the run uses. A caller with rule plans gives the source of the result to
/// `RulePlan::merge`. `format` gives the form of the paths in a reason: the text form of the
/// platform, or `/` for JSONL. When the `kb` commands refuse the working directory, such as
/// a network share on Windows, the run has no extension.
pub async fn load_extensions(
  host : Host,
  uses : ArrayView[@extension.ExtensionName],
  format~ : @request.OutputFormat = Text,
) -> RunExtensions raise @config.ConfigError {
  // A working folder that the kb commands refuse has no file of an extension.
  let paths = kb_paths(host, format) catch { _ => return RunExtensions::none() }
  run_extensions_in(host, paths, uses)
}

///|
/// The extensions of a run with the paths of the run.
async fn run_extensions_in(
  host : Host,
  paths : KbPaths,
  uses : ArrayView[@extension.ExtensionName],
) -> RunExtensions raise @config.ConfigError {
  let config = load_config(host)
  let (settings, _) = kb_settings(host, config)
  run_extensions(host, paths, config, settings, uses)
}

///|
/// The `kb` settings of the merged configuration of a run, with each problem. The key
/// `structure` of a declaration has an effect only from a project file, and the search for a
/// project file can find the file of the user again. A configuration with that key thus
/// needs the own files of the machine, and the command reads them only then.
async fn kb_settings(
  host : Host,
  config : @config.Config,
) -> (@settings.KbSettings, Array[@settings.SettingProblem]) noraise {
  guard @settings.has_structure_key(config) else {
    return @settings.kb_settings_of_config(config)
  }
  let app = Some(
    @settings.AppConfig::load(host.config_files, host.search_place()),
  ) catch {
    _ => None
  }
  match app {
    Some(app) => app.kb_settings(config)
    // Without the own files of the machine the command cannot tell a project file from
    // them, so it makes no structure provider.
    None => @settings.kb_settings_without_machine_files(config)
  }
}
