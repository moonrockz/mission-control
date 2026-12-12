///|
/// The paths of a run of a `kb` command, with the form that its output gives a
/// path: the text form of the platform, or the JSONL form with `/` (OUT-1).
priv struct KbPaths {
  paths : @paths.RunPaths
  format : @request.OutputFormat
}

///|
/// The paths of a run of a `kb` command in the working folder of the host. A
/// working folder on a network share, or one that is no path, stops the command
/// with exit code 1: the user gave no wrong argument.
fn kb_paths(host : Host, format : @request.OutputFormat) -> KbPaths raise Stop {
  let paths = @paths.RunPaths(host.working_dir, host_core_platform(host)) catch {
    refused => raise Failure(refused.message())
  }
  { paths, format, }
}

///|
/// The working folder.
fn KbPaths::working(self : KbPaths) -> @core.FolderPath {
  self.paths.working()
}

///|
/// A path in the form of a person: the text form.
fn KbPaths::shown(self : KbPaths, path : @core.FolderPath) -> String {
  self.paths.shown(path)
}

///|
/// A path in the form of the output of the run: the text form for the text
/// output, and the JSONL form for the records.
fn KbPaths::form(self : KbPaths, path : @core.FolderPath) -> String {
  match self.format {
    Text => self.paths.shown(path)
    Jsonl => self.paths.written(path)
  }
}

///|
/// The path of a committed file, such as the file of an extension, which a
/// project file names with `text`. In a JSONL record a path outside the working
/// folder keeps the text of the project with `/`, so the record names no folder
/// of the host (OUT-1).
fn KbPaths::declared(
  self : KbPaths,
  path : @core.FolderPath,
  text : String,
) -> String {
  match self.format {
    Jsonl if !self.paths.working().contains(path) =>
      text.replace_all(old="\\", new="/")
    _ => self.form(path)
  }
}

///|
/// The origin of a setting, in the form `form`: the file of the configuration
/// that sets it, or the name of a variable, which is not a path and stays as it
/// is (OUT-1).
fn KbPaths::origin(
  self : KbPaths,
  origin : String,
  form : (@core.FolderPath) -> String,
) -> String {
  let file = @core.FolderPath(origin, self.paths.platform()) catch {
    _ => return origin
  }
  form(file)
}

///|
/// Tells a person about the settings that a `kb` command ignores, with the file
/// of each setting in the text form (OUT-1).
fn Writer::warn_in(
  self : Writer,
  paths : KbPaths,
  problems : ReadOnlyArray[@settings.SettingProblem],
) -> Unit {
  for problem in problems {
    match problem.origin {
      Some(origin) =>
        self.message(
          "Warning: \{problem.message} (\{paths.origin(origin, path => paths.shown(path))})",
        )
      None => self.message("Warning: \{problem.message}")
    }
  }
}

///|
/// A path in the form of the output of the run, relative to `base` when it is
/// at or below it, such as the folder of a fixture relative to its pack.
fn KbPaths::form_in(
  self : KbPaths,
  base : @core.FolderPath,
  path : @core.FolderPath,
) -> String {
  guard base.contains(path) else { return self.form(path) }
  let names = path.names().iter().drop(base.names().length()).collect()
  guard !names.is_empty() else { return "." }
  match self.format {
    Text => names.join(path.separator())
    Jsonl => names.join("/")
  }
}

///|
/// A path of the command line, relative to the working folder. A refused path
/// is a usage error.
fn KbPaths::resolve(
  self : KbPaths,
  text : String,
) -> @core.FolderPath raise Stop {
  self.paths.resolve(text) catch {
    refused => raise Stop(refused.message())
  }
}

///|
/// A path of a committed file, relative to the folder `base` of the file.
fn KbPaths::in_file(
  self : KbPaths,
  text : String,
  base : @core.FolderPath,
) -> @core.FolderPath raise Stop {
  self.paths.resolve_in_file(text, base) catch {
    refused => raise Stop(refused.message())
  }
}

///|
/// The store directory of a path in the store of the machine.
fn KbPaths::dir(
  self : KbPaths,
  path : @core.FolderPath,
) -> @okf.StoreDir raise Stop {
  self.paths.store_dir(path) catch {
    refused => raise Stop(refused.message())
  }
}

///|
/// The store path of a file in the store of the machine.
fn KbPaths::file(
  self : KbPaths,
  path : @core.FolderPath,
) -> @okf.StorePath raise Stop {
  let dir = self.dir(path)
  @okf.StorePath(dir.to_string()) catch {
    _ => raise Stop(@paths.PathRefused::NotAPath(self.shown(path)).message())
  }
}

///|
/// The path of a store directory of the store of the machine.
fn KbPaths::of_dir(self : KbPaths, dir : @okf.StoreDir) -> @core.FolderPath {
  self.paths.folder_of(dir)
}

///|
/// The path of a file of the store of the machine.
fn KbPaths::of_file(self : KbPaths, path : @okf.StorePath) -> @core.FolderPath {
  // The names of a store path are names of a store directory.
  let dir = @okf.StoreDir(path.to_string()) catch {
    _ => return self.paths.folder_of(path.parent())
  }
  self.paths.folder_of(dir)
}

///|
/// The message of a store error (STORE-3): the path that the command read, in
/// the form `form`, and the reason of the system.
fn KbPaths::store_message(
  self : KbPaths,
  error : @provider.StoreError,
  form : (@core.FolderPath) -> String,
) -> String {
  let (location, reason) = match error {
    NotFound(at) => (at, "it does not exist")
    PermissionDenied(at) => (at, "the permission is denied")
    Failed(at, reason) => (at, reason)
    InvalidPath(text) => return "cannot read '\{text}': it is not a path"
  }
  let path = match location {
    FileAt(file) => self.of_file(file)
    DirectoryAt(dir) => self.of_dir(dir)
  }
  // Windows cannot find a path that is too long. A failure with a reason of the system,
  // such as `Access is denied.`, keeps its reason.
  if error is NotFound(_) && self.paths.over_limit(path) {
    self.paths.limit_message(path)
  } else {
    "cannot read '\{form(path)}': \{reason}"
  }
}

///|
/// The message of a store error in the form of the output of the run.
fn KbPaths::read_failure(
  self : KbPaths,
  error : @provider.StoreError,
) -> String {
  self.store_message(error, path => self.form(path))
}

///|
/// The stop of a command that cannot read what it needs: the message in the
/// text form, and in the JSONL form for the `error` record.
fn KbPaths::unreadable(self : KbPaths, error : @provider.StoreError) -> Stop {
  FailureAt(
    self.store_message(error, path => self.paths.shown(path)),
    self.store_message(error, path => self.paths.written(path)),
  )
}

///|
/// The store path of the file `name` in a store directory.
fn store_file(dir : @okf.StoreDir, name : String) -> @okf.StorePath? {
  Some(dir.file(@okf.EntryName(name))) catch {
    _ => None
  }
}

///|
/// The store directory `name` in a store directory.
fn store_child(dir : @okf.StoreDir, name : String) -> @okf.StoreDir? {
  Some(dir.child(@okf.EntryName(name))) catch {
    _ => None
  }
}

///|
/// What is at a store path.
priv enum Entry {
  Dir
  File
}

///|
/// What is at a store directory: a folder when the store lists it, a file when
/// the store reads it.
async fn entry_in(
  store : &@provider.DocumentStore,
  dir : @okf.StoreDir,
) -> Entry? noraise {
  let is_dir = try {
    store.list(dir) |> ignore
    true
  } catch {
    _ => false
  }
  if is_dir {
    return Some(Dir)
  }
  let file = @okf.StorePath(dir.to_string()) catch { _ => return None }
  try {
    store.read_text(file) |> ignore
    Some(File)
  } catch {
    _ => None
  }
}

///|
/// What is at a path of the machine.
async fn entry_at(
  store : &@provider.DocumentStore,
  paths : KbPaths,
  path : @core.FolderPath,
) -> Entry? noraise {
  let dir = paths.dir(path) catch { _ => return None }
  entry_in(store, dir)
}

///|
/// True when the directory holds the root `index.md` of an OKF bundle. The dot
/// rule of `discover` applies below the directory only (DOT-1).
async fn is_bundle_root(
  store : &@provider.DocumentStore,
  dir : @okf.StoreDir,
) -> Bool noraise {
  guard store_file(dir, "index.md") is Some(index) else { return false }
  let text = store.read_text(index) catch { _ => return false }
  let set = @okf.DocumentSet::of_texts([(index.to_string(), text)]) catch {
    _ => return false
  }
  @okf.discover(set, under=dir).bundles().length() > 0
}

///|
/// True when the folder holds the root `index.md` of an OKF bundle.
async fn is_bundle_folder(
  store : &@provider.DocumentStore,
  paths : KbPaths,
  folder : @core.FolderPath,
) -> Bool noraise {
  let dir = paths.dir(folder) catch { _ => return false }
  is_bundle_root(store, dir)
}

///|
/// The root of the outermost bundle that holds the folder, walking up to the
/// root of its drive. `discover` treats a bundle inside a bundle as part of the
/// outer one, so the command does the same.
async fn enclosing_root(
  store : &@provider.DocumentStore,
  paths : KbPaths,
  folder : @core.FolderPath,
) -> @core.FolderPath? noraise {
  let mut found = None
  let mut current = folder
  while true {
    if is_bundle_folder(store, paths, current) {
      found = Some(current)
    }
    match current.parent() {
      Some(parent) => current = parent
      None => break
    }
  }
  found
}

///|
/// True when the folder is the root of an OpenSpec tree: it is named
/// `openspec` and contains a `specs` directory, a `changes` directory, or a
/// `config.yaml` file (matching server discovery in `pkgs/server/scorecards.mbt`).
async fn is_openspec_root(
  store : &@provider.DocumentStore,
  paths : KbPaths,
  folder : @core.FolderPath,
) -> Bool noraise {
  guard folder.name().to_lower() == "openspec" else { return false }
  let dir = paths.dir(folder) catch { _ => return false }
  let at = async fn(name : String) -> Entry? noraise {
    match store_child(dir, name) {
      Some(child) => entry_in(store, child)
      None => None
    }
  }
  at("specs") is Some(Dir) ||
  at("changes") is Some(Dir) ||
  at("config.yaml") is Some(File)
}

///|
/// The nearest OpenSpec tree root at or above the folder.
async fn enclosing_openspec_root(
  store : &@provider.DocumentStore,
  paths : KbPaths,
  folder : @core.FolderPath,
) -> @core.FolderPath? noraise {
  let mut current = folder
  while true {
    if is_openspec_root(store, paths, current) {
      return Some(current)
    }
    match current.parent() {
      Some(parent) => current = parent
      None => return None
    }
  }
  None
}
