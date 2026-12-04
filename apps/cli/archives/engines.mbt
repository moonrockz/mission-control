// Linux. The folder of an app has the launcher `mission-control-desktop`, the programs in
// `bin`, and a link `engine` to the engine, which is in `desktop/_engine.<id>`.

///|
/// The start of the name of each folder with an engine, and of their lock file. The name of
/// an instance has no underscore, so also the files of the instance `engine` have other
/// names.
let engine_prefix : String = "_engine."

///|
/// The name of the folder of the new app in the folder of a run.
let app_name : String = "app"

///|
fn Site::engine_folder(self : Site, id : @desktop.EngineId) -> String {
  join(self.desktop_folder(), "\{engine_prefix}\{id.to_string()}")
}

///|
/// Takes the right to change the engines. Another run needs it for a moment only, so this
/// run waits for it.
async fn Site::lock_engines(self : Site) -> @fs.File {
  let file = open_lock(join(self.desktop_folder(), "\{engine_prefix}lock"))
  errdefer file.close()
  file.lock(Exclusive)
  file
}

///|
/// Moves an app while no other run looks for the engines that apps use. Without this, the
/// other run could miss the link of the app in the old place and in the new one, and remove
/// its engine. Only Linux has shared engines.
async fn Site::move_app(self : Site, move_it : async () -> Unit) -> Unit {
  guard self.platform is Linux else { return move_it() }
  let lock = self.lock_engines()
  defer lock.close()
  move_it()
}

///|
/// Gives the new app in the folder `app` a link to its engine, when the engine is there or
/// in the folder `unpacked`. The link is there before another run can look for engines that
/// no app uses.
async fn Site::link_engine(
  self : Site,
  id : @desktop.EngineId,
  app : String,
  unpacked? : String,
) -> Bool {
  let lock = self.lock_engines()
  defer lock.close()
  let folder = self.engine_folder(id)
  check_kind(folder, Directory, "folder")
  match (kind_of(folder), unpacked) {
    (Some(_), _) => ()
    // An engine with this name is always complete.
    (None, Some(unpacked)) => move_path(unpacked, folder)
    (None, None) => return false
  }
  make_folder(app)
  @fs.symlink(target=folder, join(app, "engine"))
  true
}

///|
/// Removes each engine that no app uses. A new app that another run makes also counts.
async fn Site::remove_unused_engines(self : Site, report : Report) -> Unit {
  guard self.platform is Linux else { return }
  let lock = self.lock_engines()
  defer lock.close()
  let desktop = self.desktop_folder()
  let names = @fs.readdir(desktop)
  let used = []
  for name in names {
    if name.has_prefix(engine_prefix) {
      continue
    }
    let folder = join(desktop, name)
    for app in [folder, join(folder, app_name)] {
      used.push(@fs.realpath(join(app, "engine")) catch { _ => continue })
    }
  }
  for name in names {
    let path = join(desktop, name)
    guard name.has_prefix(engine_prefix) && kind_of(path) is Some(Directory) else {
      continue
    }
    if !used.contains(@fs.realpath(path)) {
      remove_or_report(path, report)
    }
  }
}
