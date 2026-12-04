///|
/// The app of one instance on this machine, and the folders that an installation needs.
///
/// An installation makes the new app in its own folder, and only then replaces the old one.
/// When a step fails, the old app stays. It changes nothing outside these paths:
///
/// - `desktop/<instance>`: the app.
/// - `desktop/<instance>.new-<number>`: the new app before it replaces the old one. Each run
///   has another number, because a program of a run that was killed can continue. The next
///   run removes what is left.
/// - `desktop/<instance>.old`: the old app until the new one is in its place.
/// - `desktop/<instance>.lock`: an empty file that a run locks, so a second run for the same
///   instance stops. The file stays.
/// - The entry of the app (`AppEntry`). On macOS the bundle itself is in `~/Applications`,
///   and `desktop/<instance>` has a link to it.
/// - On Linux, `desktop/_engine.<id>` has an engine that the apps share, and a run locks
///   `desktop/_engine.lock` while it changes an engine or moves an app.
///
/// The name of an instance has no period and no underscore, so only `desktop/<instance>` is
/// the app of an instance.
priv struct Site {
  place : @desktop.InstallPlace
  entry : @desktop.AppEntry
  platform : @core.Platform
  folder : String
}

///|
fn Site::Site(
  place : @desktop.InstallPlace,
  entry : @desktop.AppEntry,
  platform : @core.Platform,
) -> Site {
  { place, entry, platform, folder: place.folder().to_string(), }
}

///|
/// The folder with the apps of all instances.
fn Site::desktop_folder(self : Site) -> String {
  parent(self.folder)
}

///|
/// The start of the name of each folder with a new app.
fn Site::new_prefix(self : Site) -> String {
  "\{self.place.instance().to_string()}.new-"
}

///|
fn Site::new_folder(self : Site, run : Int64) -> String {
  join(self.desktop_folder(), "\{self.new_prefix()}\{run}")
}

///|
fn Site::old_folder(self : Site) -> String {
  "\{self.folder}.old"
}

///|
fn Site::lock_file(self : Site) -> String {
  "\{self.folder}.lock"
}

///|
/// The path that a file of the app has when the app is in the folder `other`.
fn Site::in_folder(
  self : Site,
  other : String,
  path : @core.FolderPath,
) -> String {
  other + path.to_string()[self.folder.length():].to_owned()
}

///|
/// The bundle in the folder `Applications`, when the app is there.
fn Site::bundle(self : Site) -> String? {
  match self.entry {
    Applications(bundle~) => Some(bundle.to_string())
    NoEntry | StartMenu(..) | ApplicationMenu(_) => None
  }
}

///|
/// The old bundle of the folder `Applications` in the folder of the old app.
fn Site::old_bundle(self : Site) -> String {
  join(self.old_folder(), "previous.app")
}

///|
/// How long a run waits for the lock, in milliseconds. A command that puts an old app back has
/// it for a moment. A process that starts now also has a copy of a closed lock file until it
/// runs its program.
let lock_limit : Int64 = 500

///|
/// Makes the folder of the apps, and takes the right to change the app of this instance.
async fn Site::lock(self : Site) -> @fs.File {
  make_folder(self.desktop_folder())
  check_kind(self.desktop_folder(), Directory, "folder")
  let file = open_lock(self.lock_file())
  errdefer file.close()
  let end = @async.now() + lock_limit
  while !file.try_lock(Exclusive) {
    guard @async.now() < end else {
      raise @desktop.ProviderError::OtherRun(self.place.instance())
    }
    @async.sleep(20)
  }
  file
}

///|
/// True when the folder has an app. On macOS the folder can have a link to a bundle that is
/// not there, which is an exchange that did not end.
async fn Site::has_app(self : Site) -> Bool {
  guard kind_of(self.folder) is Some(_) else { return false }
  self.bundle() is None || self.has_program()
}

///|
/// True when the program that the command starts is there. On macOS it is in the bundle.
async fn Site::has_program(self : Site) -> Bool noraise {
  (@fs.kind(self.place.program().to_string()) is Regular) catch {
    _ => false
  }
}

///|
/// Puts the old app back after an exchange that did not end. An installation does this too,
/// but a command needs the old app before it looks for a release.
async fn Site::put_back(self : Site) -> Unit {
  guard !self.has_program() && kind_of(self.old_folder()) is Some(Directory) else {
    return
  }
  let lock = self.lock()
  defer lock.close()
  self.move_app(() => self.restore())
}

///|
/// Puts the old app back when an exchange did not end. It does nothing when the new app is
/// in its place.
async fn Site::restore(self : Site) -> Unit {
  guard kind_of(self.old_folder()) is Some(Directory) && !self.has_app() else {
    return
  }
  remove(self.folder)
  if self.bundle() is Some(bundle) &&
    kind_of(self.old_bundle()) is Some(_) &&
    kind_of(bundle) is None {
    move_path(self.old_bundle(), bundle)
  }
  move_path(self.old_folder(), self.folder)
}

///|
/// Clears what an installation left that did not end, and makes the folder of this run. No
/// earlier run used its name.
async fn Site::prepare(self : Site, report : Report) -> String {
  for path in [self.folder, self.old_folder()] {
    check_kind(path, Directory, "folder")
  }
  self.move_app(() => self.restore())
  remove(self.old_folder())
  let left = @fs.readdir(self.desktop_folder())
    .filter(name => name.has_prefix(self.new_prefix()))
    .map(name => join(self.desktop_folder(), name))
  for path in left {
    remove_or_report(path, report)
  }
  let folder = for run = @env.now().reinterpret_as_int64() {
    let folder = self.new_folder(run)
    if !left.contains(folder) && kind_of(folder) is None {
      break folder
    }
    continue run + 1L
  }
  make_folder(folder)
  folder
}

///|
/// True when the bundle in the folder `Applications` is the app of this instance. The link
/// alone does not say it: the user can have removed our app and put another one there.
async fn Site::owns(self : Site, bundle : String) -> Bool {
  let link = self.place.app().to_string()
  guard kind_of(link) is Some(SymLink) && self.has_program() else {
    return false
  }
  (@fs.realpath(link) == @fs.realpath(bundle)) catch {
    _ => false
  }
}

///|
/// Raises an error when the folder `Applications` has another app with the name of this
/// one.
async fn Site::check_bundle(self : Site) -> Unit {
  guard self.bundle() is Some(bundle) &&
    kind_of(bundle) is Some(_) &&
    !self.owns(bundle) else {
    return
  }
  raise StepError(
    "\{bundle} is another app. Move it or give it another name, and run the command again.",
  )
}

///|
/// Says where the old app is after it did not come back. There is no text when it is not in
/// its folder.
async fn Site::old_app_text(self : Site) -> String {
  guard kind_of(self.old_folder()) is Some(Directory) else { return "" }
  " The old app is in \{self.old_folder()}. Run the command again to put it back."
}

///|
/// Puts the new app in the place of the old one. When this fails, the old app comes back.
///
/// The folder of the instance comes before the bundle. So after a crash, a link without a
/// bundle says that the new app is not complete, and `restore` can use the old one.
async fn Site::swap(self : Site, app : String, bundle : String?) -> Unit {
  let has_old = kind_of(self.folder) is Some(_)
  let old_bundle = match self.bundle() {
    Some(target) if self.owns(target) => Some(target)
    _ => None
  }
  // Nothing may end the installation between the moves.
  @async.protect_from_cancel(() => {
    if has_old {
      move_path(self.folder, self.old_folder())
    }
    let failed = try self.put(app, bundle, old_bundle) catch {
      error => Some(error_text(error))
    } noraise {
      _ => None
    }
    guard failed is Some(text) else { return }
    self.undo(has_old) catch {
      other =>
        raise StepError("\{text} \{error_text(other)}\{self.old_app_text()}")
    }
    raise StepError(text)
  })
}

///|
/// Moves the old bundle away and the new app to its place.
async fn Site::put(
  self : Site,
  app : String,
  bundle : String?,
  old_bundle : String?,
) -> Unit {
  if old_bundle is Some(target) {
    move_path(target, self.old_bundle())
  }
  move_path(app, self.folder)
  if (bundle, self.bundle()) is (Some(from), Some(to)) {
    move_path(from, to)
  }
}

///|
/// Puts the old app back after a failure, or removes the parts of the new one.
async fn Site::undo(self : Site, has_old : Bool) -> Unit {
  if has_old {
    self.restore()
  } else {
    remove(self.folder)
  }
}

///|
/// The text of an error for people.
fn error_text(error : Error) -> String {
  match error {
    StepError(text) => text
    @desktop.ProviderError::Failed(text) => text
    error => "\{error}"
  }
}

///|
/// Where an installation writes its steps.
type Report = async (@desktop.InstallEvent) -> Unit noraise

///|
/// Removes a folder that does no damage when it stays.
async fn remove_or_report(path : String, report : Report) -> Unit {
  remove(path) catch {
    StepError(text) =>
      report(Incomplete("\{text} The next run tries it again."))
    error => raise error
  }
}
