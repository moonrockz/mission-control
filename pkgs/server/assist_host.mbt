///|
/// WSL must pass the policy checks for both operating systems.
#derive(Eq)
priv enum AssistHost {
  NativeWindows
  NativeMac
  NativeLinux
  Wsl
}

///|
/// A missing interop registration or cleared environment does not prove
/// native Linux. Kernel identity is mandatory even when a marker exists.
fn linux_assist_host(
  release : String,
  version : String,
  marker : Bool,
) -> AssistHost? {
  let name = release.trim().to_owned()
  let build = version.trim().to_owned()
  guard name is ['0'..<='9', ..] &&
    name.contains(".") &&
    !name.contains("\n") &&
    build.has_prefix("Linux version " + name + " ") &&
    !build.contains("\n") else {
    return None
  }
  let lower = build.to_lower()
  if marker || lower.contains("microsoft") || lower.contains("wsl") {
    Some(Wsl)
  } else {
    Some(NativeLinux)
  }
}

///|
async fn assist_proc(path : String, limit : Int64) -> String {
  let file = @fs.open(@core.FolderPath(path, Linux).to_string(), mode=ReadOnly)
  defer file.close()
  guard read_handle_limited(file, limit) is ReadBytes(bytes) else {
    raise Refusal("Cannot read kernel identity.")
  }
  @utf8.decode(bytes)
}

///|
async fn assist_host(host : @core.HostEnv) -> AssistHost? {
  guard host.platform == machine_platform() else { return None }
  match host.platform {
    Windows => Some(NativeWindows)
    MacOs => Some(NativeMac)
    Linux => {
      let release = assist_proc("/proc/sys/kernel/osrelease", 1024L)
      let version = assist_proc("/proc/version", 8192L)
      let interop = @core.FolderPath(
        "/proc/sys/fs/binfmt_misc/WSLInterop",
        Linux,
      )
      let env = agent_env_map(host)
      linux_assist_host(
        release,
        version,
        env.contains("WSL_DISTRO_NAME") ||
        env.contains("WSL_INTEROP") ||
        !setup_policy_absent(interop),
      )
    }
  }
}

///|
/// Only a missing path rules out a policy. A broken link or a path
/// component of the wrong kind is not evidence of absence.
async fn setup_policy_absent(path : @core.FolderPath) -> Bool noraise {
  ignore(@fs.kind(path.to_string(), follow_symlink=false)) catch {
    @os_error.OSError(_) as err if err.is_ENOENT() => return true
    _ => return false
  }
  false
}

///|
async fn assist_policy_files_absent(dir : @core.FolderPath) -> Bool {
  if setup_policy_absent(dir) {
    return true
  }
  guard @fs.kind(dir.to_string(), follow_symlink=false) is Directory else {
    return false
  }
  for
    name in ["managed-settings.json", "managed-settings.d", "managed-mcp.json"] {
    guard setup_policy_absent(dir.child(name)) else { return false }
  }
  true
}

///|
/// WSL reports the C drive either by its literal name or with a mountinfo
/// escape for the backslash. For 9p, require the matching drvfs share too.
fn assist_windows_drive(line : StringView) -> Bool {
  let parts = line.split(" - ").collect()
  guard parts.length() == 2 else { return false }
  let fields = parts[1].split(" ").collect()
  guard fields is [kind, source, options] && !options.is_empty() else {
    return false
  }
  let drive = source == "C:\\" || source == "C:\\134"
  if kind == "drvfs" {
    return drive
  }
  guard kind == "9p" && (drive || source == "drvfs") else { return false }
  let mut found = false
  for option in options.split(",") {
    if option.has_prefix("aname=") {
      guard !found &&
        (
          option.has_prefix("aname=drvfs;path=C:\\;") ||
          option.has_prefix("aname=drvfs;path=C:\\134;")
        ) &&
        option.split(";path=").count() == 2 else {
        return false
      }
      found = true
    }
  }
  found
}

///|
/// Use only the standard Windows system location. In WSL require the
/// Windows C drive itself, not a directory that merely has the same name.
fn assist_windows_mount(info : String) -> Bool {
  let mut found = false
  for line in info.split("\n") {
    let fields = line.split(" ").collect()
    guard fields.length() > 6 else { continue }
    let mount = fields[4]
    if mount.to_lower() == "/mnt/c" && mount != "/mnt/c" {
      return false
    }
    if mount == "/mnt/c" {
      guard !found && fields[3] == "/" && assist_windows_drive(line) else {
        return false
      }
      found = true
    } else if mount.to_lower().has_prefix("/mnt/c/") &&
      "/mnt/c/windows/system32/windowspowershell/v1.0/powershell.exe".has_prefix(
        mount.to_lower(),
      ) {
      return false
    }
  }
  found
}

///|
/// Fixed .NET metadata calls only. Enumerate key names at each level so
/// an unreadable key never looks like a missing leaf. Do not access values
/// or open policy documents. Exit codes, stderr and stdout must all agree.
let assist_windows_probe =
  #|$ErrorActionPreference='Stop'
  #|try {
  #|  if ([Environment]::SystemDirectory -ine 'C:\Windows\System32') {exit 2}
  #|  foreach ($hive in 'LocalMachine','CurrentUser') {
  #|    foreach ($view in 'Registry64','Registry32') {
  #|      $key=[Microsoft.Win32.RegistryKey]::OpenBaseKey($hive,$view)
  #|      foreach ($part in 'SOFTWARE','Policies','ClaudeCode') {
  #|        if ($key.GetSubKeyNames() -notcontains $part) {break}
  #|        if ($part -eq 'ClaudeCode') {exit 1}
  #|        $key=$key.OpenSubKey($part)
  #|        if ($null -eq $key) {exit 2}
  #|      }
  #|    }
  #|  }
  #|  foreach ($base in 'C:\Program Files','C:\ProgramData','C:\Program Files (x86)',[Environment]::GetFolderPath('ProgramFiles'),[Environment]::GetFolderPath('CommonApplicationData')) {
  #|    if (!$base -or $base -notmatch '^[a-zA-Z]:\\') {exit 2}
  #|    if ([IO.File]::GetAttributes($base) -band [IO.FileAttributes]::ReparsePoint) {exit 2}
  #|    $dirs=[IO.Directory]::GetFileSystemEntries($base,'ClaudeCode')
  #|    foreach ($dir in $dirs) {
  #|      if ([IO.File]::GetAttributes($dir) -band [IO.FileAttributes]::ReparsePoint) {exit 2}
  #|      foreach ($name in 'managed-settings.json','managed-settings.d','managed-mcp.json') {
  #|        if ([IO.Directory]::GetFileSystemEntries($dir,$name).Length) {exit 1}
  #|      }
  #|    }
  #|  }
  #|  [Console]::Write('policy-absent-v1')
  #|} catch {exit 2}

///|
fn assist_windows_absent(result : (Int32, String, String)?) -> Bool {
  result is Some((0, "policy-absent-v1", ""))
}

///|
fn assist_windows_env() -> Map[String, String] {
  Map([
    ("SystemRoot", "C:\\Windows"),
    ("WINDIR", "C:\\Windows"),
    ("PATH", "C:\\Windows\\System32"),
  ])
}

///|
async fn assist_windows_policy(
  host : AssistHost,
  roots : ReadOnlyArray[@core.FolderPath],
) -> Bool {
  assist_windows_absent(
    assist_windows_command(host, roots, assist_windows_probe, None),
  )
}

///|
/// The command is constant server code. Supply a scratch path only as
/// environment data. Neither user input nor paths enter PowerShell text.
async fn assist_windows_command(
  host : AssistHost,
  roots : ReadOnlyArray[@core.FolderPath],
  command : String,
  scratch : @core.FolderPath?,
) -> (Int32, String, String)? {
  let (system, env) = match host {
    NativeWindows => {
      // The Windows shell needs the verified system drive to expand its
      // CommonApplicationData location without inheriting the caller's env.
      let probe_env = assist_windows_env()
      probe_env["SystemDrive"] = "C:"
      (@core.FolderPath("C:\\Windows\\System32", Windows), probe_env)
    }
    Wsl => {
      guard assist_windows_mount(assist_proc("/proc/self/mountinfo", 4194304L)) else {
        return None
      }
      (@core.FolderPath("/mnt/c/Windows/System32", Linux), Map([]))
    }
    NativeMac | NativeLinux => return None
  }
  let path = system
    .child("WindowsPowerShell")
    .child("v1.0")
    .child("powershell.exe")
  guard !roots.iter().any(root => root.contains(path)) &&
    real_path(path).same_folder(path) &&
    @fs.kind(path.to_string(), follow_symlink=false) is Regular else {
    return None
  }
  let program = @agent_common.AbsoluteExecutable(
    path.to_string(),
    agent_host_platform(path.platform()),
  )
  if scratch is Some(path) {
    guard host == NativeWindows && path.volume() is Drive(_) else {
      return None
    }
    env["MC_ASSIST_SCRATCH"] = path.to_string()
  }
  @agent_common.run_probe_command(
    program,
    ["-NoLogo", "-NonInteractive", "-NoProfile", "-Command", command],
    env,
    working_dir=@agents_core.WorkingDir(system.to_string()),
    timeout_ms=5000,
  )
}

///|
async fn check_assist_policy(
  host : @core.HostEnv,
  roots : ReadOnlyArray[@core.FolderPath],
) -> Bool {
  guard assist_host(host) is Some(kind) else { return false }
  match kind {
    NativeWindows => assist_windows_policy(kind, roots)
    NativeLinux | Wsl => {
      guard assist_policy_files_absent(
        @core.FolderPath("/etc/claude-code", Linux),
      ) else {
        return false
      }
      kind == NativeLinux || assist_windows_policy(kind, roots)
    }
    NativeMac => {
      let prefs = @core.FolderPath("/Library/Managed Preferences", MacOs)
      let domain = "com.anthropic.claudecode.plist"
      guard setup_policy_absent(prefs.child(domain)) else { return false }
      if agent_env_map(host).get("USER") is Some(user) {
        guard !user.is_empty() &&
          !user.contains("/") &&
          user != "." &&
          user != ".." &&
          setup_policy_absent(prefs.child(user).child(domain)) else {
          return false
        }
      }
      assist_policy_files_absent(
        @core.FolderPath("/Library/Application Support/ClaudeCode", MacOs),
      )
    }
  }
}

///|
async fn setup_unmanaged_host(
  host : @core.HostEnv,
  roots : ReadOnlyArray[@core.FolderPath],
) -> Bool noraise {
  @async.with_timeout(6500, () => check_assist_policy(host, roots)) catch {
    _ => false
  }
}

///|
/// Require a native image. Reject interpreter wrappers, including Linux
/// launchers for Windows executables in WSL, before any CLI probe.
fn assist_native_image(
  platform : @core.Platform,
  name : String,
  magic : Bytes,
) -> Bool {
  match platform {
    Windows => name.to_lower().has_suffix(".exe") && magic is [b'M', b'Z', ..]
    Linux => magic == b"\x7fELF"
    MacOs =>
      magic == b"\xcf\xfa\xed\xfe" ||
      magic == b"\xca\xfe\xba\xbe" ||
      magic == b"\xca\xfe\xba\xbf"
  }
}

///|
async fn assist_native_program(path : @core.FolderPath) -> Bool {
  guard !(path.volume() is Share(..)) &&
    @fs.kind(path.to_string(), follow_symlink=false) is Regular else {
    return false
  }
  let file = @fs.open(path.to_string(), mode=ReadOnly)
  defer file.close()
  assist_native_image(path.platform(), path.name(), file.read_exactly(4))
}

///|
/// Describe where the server runs. This label does not qualify a provider.
async fn App::assist_host_label(self : App) -> String noraise {
  match
    (@async.with_timeout(1000, () => assist_host(self.host_env)) catch {
      _ => None
    }) {
    Some(NativeWindows) => "Windows"
    Some(NativeMac) => "macOS"
    Some(NativeLinux) => "Linux"
    Some(Wsl) => "WSL"
    None => "Unknown"
  }
}

///|
/// Windows ignores POSIX mode bits. Lock the new, still empty directory
/// before any probe or prompt. A writable parent can replace a protected
/// child, so refuse that parent without changing its permissions.
let assist_windows_private =
  #|$ErrorActionPreference='Stop'
  #|try {
  #|  if ([Environment]::SystemDirectory -ine 'C:\Windows\System32') {exit 2}
  #|  $path=$env:MC_ASSIST_SCRATCH
  #|  $parent=[IO.Path]::GetDirectoryName($path)
  #|  $sid=[Security.Principal.SecurityIdentifier]
  #|  $me=[Security.Principal.WindowsIdentity]::GetCurrent().User
  #|  $trusted=@($me.Value,'S-1-5-18','S-1-5-32-544')
  #|  foreach ($dir in $parent,$path) {
  #|    if ([IO.File]::GetAttributes($dir) -band [IO.FileAttributes]::ReparsePoint) {exit 2}
  #|    $acl=[IO.Directory]::GetAccessControl($dir)
  #|    if ($trusted -notcontains $acl.GetOwner($sid).Value) {exit 2}
  #|  }
  #|  $owner=[IO.Directory]::GetAccessControl($parent)
  #|  $unsafe=[Security.AccessControl.FileSystemRights]'Write, Delete, DeleteSubdirectoriesAndFiles, ChangePermissions, TakeOwnership'
  #|  $inherited=$owner.GetAccessRules($true,$true,$sid)
  #|  if (!$inherited.Count) {exit 2}
  #|  foreach ($rule in $inherited) {
  #|    if ($rule.AccessControlType -eq 'Allow' -and ($rule.FileSystemRights -band $unsafe) -and
  #|        !($rule.PropagationFlags -band [Security.AccessControl.PropagationFlags]::InheritOnly) -and
  #|        $trusted -notcontains $rule.IdentityReference.Value) {exit 2}
  #|  }
  #|  $private=[Security.AccessControl.DirectorySecurity]::new()
  #|  $private.SetAccessRuleProtection($true,$false)
  #|  $private.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new($me,'FullControl','ContainerInherit,ObjectInherit','None','Allow'))
  #|  [IO.Directory]::SetAccessControl($path,$private)
  #|  $check=[IO.Directory]::GetAccessControl($path)
  #|  $rules=$check.GetAccessRules($true,$true,$sid)
  #|  if (!$check.AreAccessRulesProtected -or $rules.Count -ne 1 -or
  #|      $rules[0].IdentityReference.Value -ne $me.Value -or $rules[0].IsInherited -or
  #|      $rules[0].AccessControlType -ne 'Allow' -or $rules[0].FileSystemRights -ne 'FullControl' -or
  #|      $rules[0].InheritanceFlags -ne 'ContainerInherit,ObjectInherit' -or
  #|      $rules[0].PropagationFlags -ne 'None' -or [IO.Directory]::GetFileSystemEntries($path).Length) {exit 2}
  #|  [Console]::Write('private-v1')
  #|} catch {exit 2}

///|
async fn restrict_assist_directory(
  path : @core.FolderPath,
  roots : ReadOnlyArray[@core.FolderPath],
) -> Bool noraise {
  guard path.platform() is Windows else { return true }
  let result = assist_windows_command(
    NativeWindows,
    roots,
    assist_windows_private,
    Some(path),
  ) catch {
    _ => return false
  }
  result is Some((0, "private-v1", ""))
}
