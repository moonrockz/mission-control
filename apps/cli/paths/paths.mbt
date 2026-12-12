///|
/// A path text that the `kb` commands refuse.
#derive(Eq, Debug)
pub(all) suberror PathRefused {
  /// Windows: a drive with no separator after it, such as `C:x`.
  DriveRelative(String)
  /// Windows: a network path, such as `\\server\share\x` or
  /// `\\?\UNC\server\share\x`, also as the working folder.
  NetworkPath(String)
  /// A device path such as `\\.\x`, a malformed root, or an empty text.
  NotAPath(String)
  /// Linux and macOS: a path of the command line with a name that has `\`,
  /// which a store path cannot name.
  BackslashInName(String)
}

///|
/// The longest path that Windows lets this program open: 260 characters with
/// the end character, because the program does not declare `longPathAware`.
let windows_path_limit : Int32 = 260

///|
/// The paths of one run of a `kb` command: the working folder, with the
/// platform of the host. It reads each path text of the run, maps a path to a
/// store path of the store of the machine and back, and gives each path in the
/// form of an output.
pub struct RunPaths {
  working : @core.FolderPath
}

///|
/// The paths of a run in the working folder `working`, an absolute path of
/// the platform. A working folder on a network share is refused.
pub fn RunPaths::RunPaths(
  working : String,
  platform : @core.Platform,
) -> RunPaths raise PathRefused {
  let folder = @core.FolderPath(working, platform) catch {
    _ => raise NotAPath(working)
  }
  guard !(folder.volume() is Share(..)) else { raise NetworkPath(working) }
  { working: folder, }
}

///|
/// The working folder.
pub fn RunPaths::working(self : RunPaths) -> @core.FolderPath {
  self.working
}

///|
/// The platform of the run.
pub fn RunPaths::platform(self : RunPaths) -> @core.Platform {
  self.working.platform()
}

///|
/// The layout of the store paths of the store of the machine.
pub fn RunPaths::layout(self : RunPaths) -> @provider.MachineLayout {
  machine_layout(self.platform())
}

///|
/// The layout of the store of the whole machine of a platform: each drive on
/// Windows, and `/` on Linux and macOS.
pub fn machine_layout(platform : @core.Platform) -> @provider.MachineLayout {
  match platform {
    Windows => WindowsDrives
    Linux | MacOs => RootSlash
  }
}

///|
/// The refusal of a path that `FolderPath` cannot read.
fn refusal(text : String, error : @core.FolderPathError) -> PathRefused {
  match error {
    DriveRelative(inner) => DriveRelative(inner)
    EmptyPath => NotAPath(text)
    // A network path without a share, such as `\\server`, and a device path.
    RelativePath(_) => NotAPath(text)
  }
}

///|
/// A name as Win32 opens it: without the dots and spaces at its end. A name of
/// only dots and spaces stays as it is.
fn win32_name(name : String) -> String {
  let trimmed = name.trim_end(chars=". ").to_owned()
  if trimmed == "" {
    name
  } else {
    trimmed
  }
}

///|
/// The path that Win32 opens for `path` on Windows, and `path` on the other
/// platforms.
fn opened(path : @core.FolderPath) -> @core.FolderPath {
  guard path.platform() is Windows else { return path }
  let names = path.names()
  guard names.iter().any(name => win32_name(name) != name) else { return path }
  let root = match path.volume() {
    Drive(letter) => "\{letter}:\\"
    Share(server~, share~) => "\\\\\{server}\\\{share}\\"
    Slash => "\\"
  }
  @core.FolderPath(
    root + names.iter().map(win32_name).collect().join("\\"),
    Windows,
  ) catch {
    _ => path
  }
}

///|
/// True when Win32 opens the name as a device, such as `NUL`, `con.md` or
/// `aux .txt`, and not as a file: the part before the first dot, without the
/// spaces at its end, is a reserved name in any case of letters.
fn is_device_name(name : String) -> Bool {
  let base = match name.find(".") {
    Some(index) => name[:index].to_owned()
    None => name
  }
  let upper = base.trim_end(chars=" ").to_owned().to_upper()
  match upper {
    "CON" | "PRN" | "AUX" | "NUL" => true
    _ =>
      upper.length() == 4 &&
      (upper.has_prefix("COM") || upper.has_prefix("LPT")) &&
      upper[3] is ('1'..<='9')
  }
}

///|
/// True when Win32 cannot open the name as a file or a folder of its own: a
/// name of only dots and spaces, a device name, or a name with `:`, which names
/// a stream of a file.
fn is_windows_non_name(name : String) -> Bool {
  name.trim_end(chars=". ").is_empty() ||
  name.contains(":") ||
  is_device_name(name)
}

///|
/// Refuses a path on a network share and, on Windows, a path with a name that
/// Win32 does not open as a file or a folder.
fn on_local_volume(
  text : String,
  path : @core.FolderPath,
) -> @core.FolderPath raise PathRefused {
  guard !(path.volume() is Share(..)) else { raise NetworkPath(text) }
  if path.platform() is Windows && path.names().iter().any(is_windows_non_name) {
    raise NotAPath(text)
  }
  opened(path)
}

///|
/// Reads a path of the command line, relative to the working folder. On
/// Windows it reads drive paths, a path in double quotes, `\\?\` paths, a path
/// with a root and no drive (on the drive of the working folder), and `\` or
/// `/` between names. On Linux and macOS a name with `\` is refused.
pub fn RunPaths::resolve(
  self : RunPaths,
  text : String,
) -> @core.FolderPath raise PathRefused {
  if self.platform() is (Linux | MacOs) && text.contains("\\") {
    raise BackslashInName(text)
  }
  let path = @core.FolderPath::resolve(text, self.working) catch {
    e => raise refusal(text, e)
  }
  on_local_volume(text, path)
}

///|
/// The parts of a text between `/` and `\`. Empty parts are left out.
fn split_both(text : String) -> Array[String] {
  let names = []
  let current = StringBuilder()
  for c in text {
    if c == '/' || c == '\\' {
      if !current.is_empty() {
        names.push(current.to_string())
        current.reset()
      }
    } else {
      current.write_char(c)
    }
  }
  if !current.is_empty() {
    names.push(current.to_string())
  }
  names
}

///|
/// Reads a path of a committed file, such as `kb.use`, a fixture of a pack or
/// the file of an extension declaration, relative to the folder `base` of the
/// file. `/` and `\` are both separators on each system, as in a store path,
/// so a project file works on each system.
pub fn RunPaths::resolve_in_file(
  self : RunPaths,
  text : String,
  base : @core.FolderPath,
) -> @core.FolderPath raise PathRefused {
  let path = match self.platform() {
    Windows =>
      @core.FolderPath::resolve(text, base) catch {
        e => raise refusal(text, e)
      }
    Linux | MacOs => {
      let rooted = text.has_prefix("/") || text.has_prefix("\\")
      let names = split_both(text)
      guard rooted || !names.is_empty() else { raise NotAPath(text) }
      let relative = (if rooted { "/" } else { "" }) + names.join("/")
      @core.FolderPath::resolve(
        if relative == "" {
          "/"
        } else {
          relative
        },
        base,
      ) catch {
        e => raise refusal(text, e)
      }
    }
  }
  on_local_volume(text, path)
}

///|
/// The store directory of a path in the store of the machine: the names below
/// `/` on Linux and macOS, and the drive and the names on Windows.
pub fn RunPaths::store_dir(
  self : RunPaths,
  path : @core.FolderPath,
) -> @okf.StoreDir raise PathRefused {
  ignore(self)
  let names = path.names().iter().collect()
  let segments = match path.volume() {
    Slash => {
      guard !names.iter().any(name => name.contains("\\")) else {
        raise BackslashInName(path.to_string())
      }
      names
    }
    Drive(letter) =>
      [@provider.MachineVolume::Drive(letter).segment().unwrap_or("")] + names
    Share(..) => raise NetworkPath(path.to_string())
  }
  if segments.is_empty() {
    @okf.StoreDir::root()
  } else {
    @okf.StoreDir(segments.join("/")) catch {
      _ => raise NotAPath(path.to_string())
    }
  }
}

///|
/// The path of a store directory of the store of the machine. On Windows, a
/// store path whose first name is not a drive is read on the drive of the
/// working folder.
pub fn RunPaths::folder_of(
  self : RunPaths,
  dir : @okf.StoreDir,
) -> @core.FolderPath {
  let segments = dir.segments()
  let (root, names) = match self.layout().split(segments[:]) {
    Some((Root, names)) => ("/", names)
    Some((Drive(letter), names)) => ("\{letter}:\\", names)
    None =>
      match self.working.volume() {
        Drive(letter) => ("\{letter}:\\", segments[:])
        Slash | Share(..) => ("/", segments[:])
      }
  }
  let separator = self.working.separator()
  @core.FolderPath(
    root + names.iter().collect().join(separator),
    self.platform(),
  ) catch {
    _ => self.working
  }
}

///|
/// The names of `path` below the working folder, or `None` when it is not
/// strictly below it.
fn RunPaths::below(self : RunPaths, path : @core.FolderPath) -> Array[String]? {
  guard self.working.contains(path) else { return None }
  let names = path.names()
  let start = self.working.names().length()
  guard names.length() > start else { return None }
  Some(names[start:].iter().collect())
}

///|
/// The absolute path with `/` between names: `/a/b`, `C:/a/b` or
/// `//server/share/a`.
fn slashed(path : @core.FolderPath) -> String {
  let names = path.names().iter().collect().join("/")
  let root = match path.volume() {
    Slash => "/"
    Drive(letter) => "\{letter}:/"
    Share(server~, share~) => "//\{server}/\{share}/"
  }
  root + names
}

///|
/// The text form of a path (OUT-1): relative to the working folder with the
/// separator of the platform when it is below it, else absolute.
pub fn RunPaths::shown(self : RunPaths, path : @core.FolderPath) -> String {
  match self.below(path) {
    Some(names) => names.join(path.separator())
    None => path.to_string()
  }
}

///|
/// The JSONL form of a path (OUT-1): `/` between names, relative to the
/// working folder when it is below it, `.` for the working folder, so that a
/// record names no folder of the host, and else absolute, such as `D:/kb/a.md`.
pub fn RunPaths::written(self : RunPaths, path : @core.FolderPath) -> String {
  if self.working.same_folder(path) {
    return "."
  }
  match self.below(path) {
    Some(names) => names.join("/")
    None => slashed(path)
  }
}

///|
/// The label of the bundle at `root` (OUT-2): `.` for the working folder, the
/// names below the working folder, and else the label of `absolute_label`.
pub fn RunPaths::label(self : RunPaths, root : @core.FolderPath) -> String {
  if self.working.same_folder(root) {
    "."
  } else {
    match self.below(root) {
      Some(names) => names.join("/")
      None => self.absolute_label(root)
    }
  }
}

///|
/// The label of the bundle at `root` from the root of the machine. A label
/// cannot have `:`, so on Windows it is the drive letter and the names, such as
/// `D/kb` for `D:\kb`. On Linux and macOS it is the names below `/`.
pub fn RunPaths::absolute_label(
  self : RunPaths,
  root : @core.FolderPath,
) -> String {
  ignore(self)
  let names = root.names().iter().collect()
  match root.volume() {
    Drive(letter) => ([letter.to_string()] + names).join("/")
    Slash | Share(..) => names.join("/")
  }
}

///|
/// The folders that a label can name: first the folder relative to the working
/// folder, and then, for a label of a bundle outside the working folder, the
/// folder that the label names from the root, or on Windows from the drive of
/// its first name.
pub fn RunPaths::label_folders(
  self : RunPaths,
  label : String,
) -> (@core.FolderPath, @core.FolderPath?) {
  let names = split_both(label)
  let near = @core.FolderPath::resolve(
    if names.is_empty() {
      "."
    } else {
      names.join(self.working.separator())
    },
    self.working,
  ) catch {
    _ => self.working
  }
  let far = match self.platform() {
    Windows =>
      match names {
        [drive, .. rest] if drive.length() == 1 &&
          drive.iter().all(c => c is ('a'..<='z' | 'A'..<='Z')) =>
          Some(
            @core.FolderPath(
              "\{drive}:\\" + rest.iter().collect().join("\\"),
              Windows,
            ),
          ) catch {
            _ => None
          }
        _ => None
      }
    Linux | MacOs =>
      Some(@core.FolderPath("/" + names.join("/"), self.platform())) catch {
        _ => None
      }
  }
  (near, far)
}

///|
/// True when the path is too long for this program to open on Windows: 260
/// characters or more.
pub fn RunPaths::over_limit(self : RunPaths, path : @core.FolderPath) -> Bool {
  self.platform() is Windows && path.to_string().length() >= windows_path_limit
}

///|
/// The message for a path of `over_limit`, with the text form of the path.
pub fn RunPaths::limit_message(
  self : RunPaths,
  path : @core.FolderPath,
) -> String {
  "cannot read '\{self.shown(path)}': the path has \{path.to_string().length()} characters, and this command can open only a path of less than \{windows_path_limit} characters on Windows"
}

///|
/// The message of a refused path.
pub fn PathRefused::message(self : PathRefused) -> String {
  match self {
    DriveRelative(text) => {
      let drive = text.iter().take(2).collect() |> String::from_array
      let rest = text.iter().drop(2).collect() |> String::from_array
      "the path '\{text}' has a drive and no '\\' after it. Windows reads it from the current folder of drive \{drive}, which the command cannot know. Give '\{drive}\\<folder>\\\{rest}', or a path without a drive."
    }
    NetworkPath(text) =>
      "the kb commands do not read a network path yet: '\{text}'. Map the share to a drive letter, or copy the files to a local folder."
    NotAPath(text) => "'\{text}' is not a path of a file or a folder."
    BackslashInName(text) =>
      "the path '\{text}' has a name with '\\', which the kb commands cannot read."
  }
}

///|
pub extend PathRefused with Eq::{not_equal, equal}

///|
pub extend PathRefused with @debug.Debug::{to_repr}
