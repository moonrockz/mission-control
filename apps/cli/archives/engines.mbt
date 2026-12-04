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
/// The file in the folder of an engine with the number of bytes of all other files.
let engine_size_file : String = "mission-control-engine-size.txt"

///|
/// Writes the size into a new engine, before it comes to its place.
async fn write_engine_size(folder : String) -> Unit {
  let size = tree_size(folder)
  @fs.write_file(
    join(folder, engine_size_file),
    size.to_string(),
    create_mode=CreateNew,
  )
}

///|
/// False for an engine with a file that is missing or not complete. No app starts with it.
async fn is_complete_engine(folder : String) -> Bool {
  let file = join(folder, engine_size_file)
  let text = @fs.read_file(file).text() catch {
    error if @async.is_being_cancelled() => raise error
    _ => return false
  }
  (tree_size(folder) - tree_size(file)).to_string() == text
}

///|
/// Gives the new app in the folder `app` a link to its engine, when the engine is there or
/// in the folder `unpacked`. The link is there before another run can look for engines that
/// no app uses. A damaged engine counts as no engine, and the one in `unpacked` replaces it
/// for all apps.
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
  if !is_complete_engine(folder) {
    guard unpacked is Some(unpacked) else { return false }
    write_engine_size(unpacked)
    if kind_of(folder) is Some(_) {
      // No app uses this name, so a later step removes the folder.
      let damaged = "\{folder}.damaged"
      remove_tree(damaged)
      move_path(folder, damaged)
    }
    move_path(unpacked, folder)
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
