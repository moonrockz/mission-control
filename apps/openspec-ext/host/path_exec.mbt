// Resolve external executables strictly from absolute `PATH` directories so
// Windows `CreateProcessW` never falls back to searching the current working
// directory for bare command names.

///|
/// Rejection reasons for a bare executable name passed to `ProgramName`.
#derive(Eq, Debug)
pub(all) suberror ProgramNameError {
  EmptyName
  InvalidProgramName(String)
}

///|
/// Human-readable message for a rejected `ProgramName`.
pub fn ProgramNameError::message(self : ProgramNameError) -> String {
  match self {
    EmptyName => "executable name must not be empty"
    InvalidProgramName(text) =>
      "executable name `\{text}` must be a bare ASCII name without path separators"
  }
}

///|
/// A validated bare executable name (for example `git` or `openspec`) without
/// path separators, whitespace, or dot-traversal segments.
#derive(Eq, Debug)
pub struct ProgramName {
  priv name : String
}

///|
/// Parses a bare executable name. Rejects empty strings, `.`, `..`, NUL,
/// whitespace, path separators (`/`, `\`), and drive colons (`:`).
pub fn ProgramName::ProgramName(
  text : String,
) -> ProgramName raise ProgramNameError {
  guard !text.is_empty() else { raise EmptyName }
  guard text != "." && text != ".." else { raise InvalidProgramName(text) }
  for cu in text {
    let is_ok = (cu >= 'a' && cu <= 'z') ||
      (cu >= 'A' && cu <= 'Z') ||
      (cu >= '0' && cu <= '9') ||
      cu == '-' ||
      cu == '_' ||
      cu == '.'
    guard is_ok else { raise InvalidProgramName(text) }
  }
  { name: text, }
}

///|
/// Returns the bare executable name text.
pub fn ProgramName::text(self : ProgramName) -> String {
  self.name
}

///|
/// An absolute filesystem path to an executable resolved from an absolute
/// `PATH` directory.
#derive(Eq, Debug)
pub struct ProgramPath {
  priv path : String
}

///|
/// Returns the resolved absolute executable path string.
pub fn ProgramPath::text(self : ProgramPath) -> String {
  self.path
}

///|
/// Looks up an environment variable in `env`. On Windows, variable names match
/// without case; on POSIX, they match exactly.
fn lookup_env_var(
  platform : @types.Platform,
  env : Map[String, String],
  name : String,
) -> String? {
  if env.get(name) is Some(value) {
    return Some(value)
  }
  if platform is Windows {
    let target = name.to_upper()
    for key, value in env {
      if key.to_upper() == target {
        return Some(value)
      }
    }
  }
  None
}

///|
/// Strips one pair of surrounding double quotes from a Windows `PATH` entry.
fn strip_windows_quotes(entry : String) -> String {
  if entry.length() >= 2 && entry.has_prefix("\"") && entry.has_suffix("\"") {
    entry[1:entry.length() - 1].to_owned()
  } else {
    entry
  }
}

///|
/// True when `dir` is an absolute directory path on `platform`: starting with
/// `/` on POSIX, or with `<drive>:\`, `<drive>:/`, or a non-empty UNC prefix
/// `\\<rest>` on Windows. Rejects empty, relative (`.`, `.\bin`), drive-relative
/// (`C:rel`), and drive-root-relative (`\dir`) paths.
fn is_absolute_dir(platform : @types.Platform, dir : String) -> Bool {
  guard !dir.is_empty() else { return false }
  match platform {
    Windows => {
      if dir.has_prefix("\\\\") && dir.length() > 2 {
        return true
      }
      if dir.length() >= 3 {
        let drive = dir[0].to_int()
        let is_alpha = (drive >= 'A'.to_int() && drive <= 'Z'.to_int()) ||
          (drive >= 'a'.to_int() && drive <= 'z'.to_int())
        if is_alpha && dir[1] == ':' && (dir[2] == '\\' || dir[2] == '/') {
          return true
        }
      }
      false
    }
    _ => dir.has_prefix("/")
  }
}

///|
/// Returns the absolute directories listed in `PATH` of `env` for `platform`,
/// skipping empty and relative entries so the working directory is never
/// searched.
fn path_dirs(
  platform : @types.Platform,
  env : Map[String, String],
) -> Array[String] {
  guard lookup_env_var(platform, env, "PATH") is Some(raw) else { return [] }
  let sep = if platform is Windows { ";" } else { ":" }
  let dirs = []
  for part in raw.split(sep) {
    let raw_dir = part.to_owned()
    let dir = if platform is Windows {
      strip_windows_quotes(raw_dir)
    } else {
      raw_dir
    }
    if !dir.is_empty() && is_absolute_dir(platform, dir) {
      dirs.push(dir)
    }
  }
  dirs
}

///|
/// Joins an absolute directory path and one filename using the separator of
/// `platform`, without duplicating a trailing separator.
fn join_dir_entry(
  platform : @types.Platform,
  dir : String,
  name : String,
) -> String {
  match platform {
    Windows =>
      if dir.has_suffix("\\") || dir.has_suffix("/") {
        dir + name
      } else {
        dir + "\\" + name
      }
    _ => if dir.has_suffix("/") { dir + name } else { dir + "/" + name }
  }
}

///|
/// Returns the executable filename searched in each `PATH` directory on
/// `platform`. On Windows, only `<name>.exe` is accepted (never `.cmd` or
/// `.bat`, which `moonbitlang/async` cannot spawn directly and which would
/// route arguments through `cmd.exe`).
fn platform_executable_name(
  platform : @types.Platform,
  program : ProgramName,
) -> String {
  let raw = program.text()
  match platform {
    Windows =>
      if raw.to_lower().has_suffix(".exe") {
        raw
      } else {
        raw + ".exe"
      }
    _ => raw
  }
}

///|
/// True when `path` resolves (following symlinks) to a regular file that is
/// executable on `platform`.
pub async fn is_executable_file(
  platform : @types.Platform,
  path : String,
) -> Bool noraise {
  let kind = @fs.kind(path, follow_symlink=true) catch { _ => return false }
  guard kind is Regular else { return false }
  match platform {
    Windows => true
    _ => @fs.can_execute(path) catch { _ => false }
  }
}

///|
/// Resolves `program` from absolute `PATH` directories in `env` on `platform`
/// using `is_executable`. Returns `None` when no absolute `PATH` directory
/// contains a matching executable.
pub async fn resolve_executable_with(
  platform : @types.Platform,
  env : Map[String, String],
  program : ProgramName,
  is_executable : async (String) -> Bool noraise,
) -> ProgramPath? noraise {
  let dirs = path_dirs(platform, env)
  let name = platform_executable_name(platform, program)
  for dir in dirs {
    let candidate = join_dir_entry(platform, dir, name)
    if is_executable(candidate) {
      return Some({ path: candidate, })
    }
  }
  None
}

///|
/// Resolves `program` from absolute `PATH` directories using the host platform
/// and either `env` (when supplied) or the current process environment.
pub async fn resolve_executable(
  program : ProgramName,
  env? : Map[String, String],
) -> ProgramPath? noraise {
  let search_env = match env {
    Some(variables) => variables
    None => @env.get_env_vars()
  }
  let platform = @async.platform
  resolve_executable_with(platform, search_env, program, path => {
    is_executable_file(platform, path)
  })
}
