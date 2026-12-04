///|
/// The sizes of the icons in the app for Linux, in pixels. The file is `icons/<size>.png`.
let icon_sizes : ReadOnlyArray[Int32] = [16, 32, 48, 64, 192, 512]

///|
/// Writes the entry with which a user opens the app without a terminal. The app also works
/// without it, so a failure is a report. On macOS the app itself is the entry.
async fn Site::write_entry(
  self : Site,
  env_vars : Map[String, String],
  report : Report,
) -> Unit {
  let what = match self.entry {
    NoEntry | Applications(..) => return
    StartMenu(..) => "Start menu"
    ApplicationMenu(_) => "application menu"
  }
  try {
    match self.entry {
      StartMenu(name~) =>
        write_shortcut(name, self.place.program().to_string(), env_vars)
      ApplicationMenu(menu) => self.write_menu_entry(menu)
      NoEntry | Applications(..) => ()
    }
  } catch {
    error if @async.is_being_cancelled() => raise error
    error =>
      report(
        Incomplete(
          "The entry in the \{what} is not complete. \{error_text(error)}",
        ),
      )
  }
}

///|
/// Makes a shortcut. The paths are in variables, so no text of a path is a part of the
/// script. An empty folder is the one of the Start menu.
let shortcut_script : String =
  #|$ErrorActionPreference = 'Stop'
  #|$folder = $env:MC_LINK_FOLDER
  #|if (-not $folder) { $folder = [Environment]::GetFolderPath('Programs') }
  #|$link = (New-Object -ComObject WScript.Shell).CreateShortcut([IO.Path]::Combine($folder, $env:MC_LINK_NAME + '.lnk'))
  #|$link.TargetPath = $env:MC_LINK_TARGET
  #|$link.IconLocation = $env:MC_LINK_TARGET + ',0'
  #|$link.WorkingDirectory = [Environment]::GetFolderPath('UserProfile')
  #|$link.Description = 'List and open the projects on this machine'
  #|$link.Save()

///|
/// Writes a shortcut to a program on Windows, and replaces the old one.
async fn write_shortcut(
  name : String,
  target : String,
  env_vars : Map[String, String],
  folder~ : String = "",
) -> Unit {
  run_tool(
    "\{system_root(env_vars)}\\System32\\WindowsPowerShell\\v1.0\\powershell.exe",
    ["-NoProfile", "-NonInteractive", "-Command", shortcut_script],
    env=Map([
      ("MC_LINK_NAME", name),
      ("MC_LINK_TARGET", target),
      ("MC_LINK_FOLDER", folder),
    ]),
  )
}

///|
/// Writes a file that other programs read. They see the old file or the new one, and a link
/// does not lead the installation to another file.
async fn publish(path : String, data : BytesView) -> Unit {
  @fs.mkdir(parent(path), permission=0o755, recursive=true, allow_exist=true)
  let new_file = "\{path}.new"
  @fs.remove(new_file, allow_missing=true)
  @fs.write_file(new_file, data, create_mode=CreateNew, permission=0o644)
  @fs.rename(new_file, path, replace=true)
}

///|
/// Writes the entry in the application menu of Linux and its icons.
async fn Site::write_menu_entry(self : Site, menu : @desktop.MenuEntry) -> Unit {
  let theme = menu.icon_theme().to_string()
  for size in icon_sizes {
    publish(
      join(theme, "\{size}x\{size}/apps/\{menu.icon_file()}"),
      @fs.read_file(join(self.folder, "icons/\{size}.png")).binary(),
    )
  }
  // A desktop looks for new icons when the time of this folder is new.
  let mark = join(theme, ".mission-control")
  publish(mark, b"")
  @fs.remove(mark)
  publish(menu.file().to_string(), @utf8.encode(menu.text()))
}
