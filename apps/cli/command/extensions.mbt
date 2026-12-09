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
/// The reason of an extension of a project on a machine without the permit.
fn no_permit(place : @settings.SearchPlace, project_file : String?) -> String {
  let declared = match project_file {
    Some(file) => "the file `\{place.shown(file)}` of a project declares it"
    None => "a file of a project declares it"
  }
  "\{declared}, and the user configuration does not have the permit `extensions.project = \"allow\"`"
}

///|
/// The sentence of a refused file, from the check of a rule pack file.
fn refused_file(error : @packs.PolicyFileError) -> String {
  match error {
    OutsideRoot(path~, root~) =>
      "the file `\{path}` is outside the project folder `\{root}`"
    NotRegularFile(path~, kind=Directory) =>
      "the path `\{path}` is a folder, not a regular file"
    NotRegularFile(path~, kind=SymLink) =>
      "the path `\{path}` is a symbolic link, not a regular file"
    NotRegularFile(path~, ..) => "the path `\{path}` is not a regular file"
    TooLarge(path~, size~, limit~) =>
      "the file `\{path}` has \{size} bytes, and the limit is \{limit} bytes"
  }
}

///|
/// The largest file of an extension that the command reads.
let max_extension_bytes : Int64 = @extension.MAX_MODULE_BYTES.to_int64()

///|
/// True when the text is an absolute path on one of the systems. A declaration of a project
/// has no such path, whatever the system of the run is.
fn is_absolute_file(text : String) -> Bool {
  let slash = text.replace_all(old="\\", new="/")
  slash.has_prefix("/") || is_windows_drive_path(slash)
}

///|
/// The folder from which a relative path of a configuration file starts: the root of the
/// project of the file.
fn base_of_config_file(file : String) -> String {
  let dir = parent_text(store_text("/", file))
  if dir.has_suffix("/.config/mission-control") {
    parent_text(parent_text(dir))
  } else if dir.has_suffix(".mission-control") {
    parent_text(dir)
  } else {
    dir
  }
}

///|
/// True when the folder of the path lists the name of the path. It opens no file.
async fn is_listed(host : Host, store_path : String) -> Bool noraise {
  let dir = store_dir(parent_text(store_path)) catch { _ => return false }
  let entries = host.store.list(dir) catch { _ => return false }
  let name = match store_path.rev_find("/") {
    Some(at) => store_path[at + 1:].to_owned()
    None => store_path
  }
  entries.iter().any(entry => entry.name.to_string() == name)
}

///|
/// Checks the file of an extension before a read of its content: for a declaration of a
/// project, that its real path is inside the root of the project, and for each declaration
/// that it is a regular file of at most 67108864 bytes. The check of the real path comes
/// first, so the command does not open the target of a link out of the project.
async fn check_extension_file(
  host : Host,
  shown : String,
  store_path : String,
  required_root : String?,
) -> Result[Unit, String] noraise {
  let platform = host_core_platform(host)
  let style : @packs.PolicyPathStyle = match platform {
    Windows => Windows
    Linux | MacOs => Posix
  }
  let os_path = to_os_path_str(store_path, platform)
  let (real_path, real_root) : (String, String?) = match required_root {
    None => (os_path, None)
    Some(root) => {
      let root_folder = @core.FolderPath(
        to_os_path_str(root, platform),
        platform,
      ) catch {
        _ =>
          return Err(
            "the project folder `\{root}` of the file `\{shown}` is not a path",
          )
      }
      guard (host.real_folder_strict)(root_folder) is Some(resolved_root) else {
        return Err(
          "the command cannot resolve the real path of the project folder `\{root}` of the file `\{shown}`",
        )
      }
      let real_root = resolved_root.to_string()
      let target = @core.FolderPath(os_path, platform) catch {
        _ => return Err(refused_file(OutsideRoot(path=shown, root=real_root)))
      }
      guard (host.real_folder_strict)(target) is Some(resolved_target) else {
        // A file that is absent has no real path.
        return Err(
          if is_listed(host, store_path) {
            "the command cannot resolve the real path of the file `\{shown}`"
          } else {
            "the file `\{shown}` is absent"
          },
        )
      }
      let real_target = resolved_target.to_string()
      guard @packs.policy_path_contained_in(
        real_target,
        real_root,
        style=Some(style),
      ) else {
        return Err(refused_file(OutsideRoot(path=shown, root=real_root)))
      }
      (real_target, Some(real_root))
    }
  }
  let probed = match to_file_tree_path(real_path, host.platform) {
    Some(path) => host.config_files.probe(path)
    None => None
  }
  let (kind, size) : (@packs.PolicyFileKind, Int64) = match probed {
    Some(found) => found
    // No answer: the path is absent, or the files of this host give no kind and no size. The
    // read then finds an absent file, and it checks the size.
    None => {
      let is_folder = match
        (Some(@okf.StoreDir::StoreDir(store_path)) catch { _ => None }) {
        Some(dir) => (Some(host.store.list(dir)) catch { _ => None }) is Some(_)
        None => false
      }
      (if is_folder { Directory } else { Regular }, 0L)
    }
  }
  match
    @packs.check_policy_file(
      display_path=shown,
      real_path~,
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
/// Finds the file of a declaration, checks it and reads its bytes.
async fn read_extension(
  host : Host,
  extension : @settings.DeclaredExtension,
) -> Found noraise {
  let declaration = extension.declaration
  let text = declaration.file.as_str()
  let refused = (reason : String) => Found::Refused(FileRefused(reason))
  let of_project = extension.trust is OfProject
  if of_project && is_absolute_file(text) {
    return refused(
      "the file `\{text}` has an absolute path, and the file of an extension that a project declares must be inside the project",
    )
  }
  let cwd = store_text("/", host.working_dir)
  let base = match extension.file_origin {
    Some(file) => base_of_config_file(file)
    None => cwd
  }
  let slash = text.replace_all(old="\\", new="/")
  let store_path = if is_windows_drive_path(slash) {
    store_text("/", slash)
  } else {
    store_text("/" + base, slash)
  }
  let shown = display_path(host.working_dir, store_path)
  let required_root = if of_project {
    guard extension.project_origin is Some(file) else {
      return refused(
        "the command cannot find the project of the declaration of the file `\{shown}`",
      )
    }
    Some(base_of_config_file(file))
  } else {
    None
  }
  if check_extension_file(host, shown, store_path, required_root) is Err(reason) {
    return refused(reason)
  }
  let path = @okf.StorePath::StorePath(store_path) catch {
    _ => return refused("the file `\{shown}` is absent")
  }
  let bytes = host.store.read_bytes(path) catch {
    _ => return refused("the file `\{shown}` is absent")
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
/// Prepares the extensions of a run, with the steps of the design in their order: a name
/// that nothing uses and a name without a declaration read nothing; then the host of the
/// program, the trust of the declaration and the permit of the machine, which read no file;
/// then the checks of the file and one read of its bytes.
async fn run_extensions(
  host : Host,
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
      found[declaration.name] = Refused(NoPermit(no_permit(place, None)))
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
      Refused(NoPermit(no_permit(place, extension.project_origin)))
    } else {
      read_extension(host, extension)
    }
  }
  { host: host.extension_host, found, warnings: extensions.warnings, }
}

///|
/// The extensions of a run of the command in the working directory of the host, for the
/// names that the run uses. A caller with rule plans gives the source of the result to
/// `RulePlan::merge`.
pub async fn load_extensions(
  host : Host,
  uses : ArrayView[@extension.ExtensionName],
) -> RunExtensions raise @config.ConfigError {
  let config = load_config(host)
  let (settings, _) = @settings.kb_settings_of_config(config)
  run_extensions(host, config, settings, uses)
}
