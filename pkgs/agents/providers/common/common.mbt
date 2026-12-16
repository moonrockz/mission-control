///|
/// Maximum bytes allowed for a single stdout JSONL record before UTF-8
/// decoding or JSON parsing (`1 MiB`).
pub let max_stdout_line_bytes : Int32 = 1048576

///|
/// Maximum bytes retained in the bounded child stderr ring buffer (`16 KiB`).
pub let max_stderr_bytes : Int32 = 16384

///|
/// Default grace window (`3000 ms`) between delivering `SIGTERM` / `SIGBREAK`
/// and forcefully tearing down the entire child process tree.
pub let default_cancel_grace_ms : Int32 = 3000

///|
/// Default timeout (`10000 ms`) for `--version` / `--help` capability probes.
pub let default_probe_timeout_ms : Int32 = 10000

///|
/// Host operating system category passed explicitly as a value to pure path,
/// environment, and cancellation helpers.
#derive(Eq, Hash, Debug)
pub(all) enum HostPlatform {
  Linux
  MacOs
  Windows
}

///|
/// Returns the host platform at the process boundary.
pub fn HostPlatform::current() -> HostPlatform {
  match @async.platform {
    Windows => Windows
    MacOS => MacOs
    Linux => Linux
  }
}

///|
/// Raised when a CLI provider executable, argument list, or launch parameter
/// violates fail-closed security rules.
#derive(Eq, Debug)
pub(all) suberror ProviderLaunchError {
  InvalidExecutablePath(String)
  DisallowedExtraArg(flag~ : String, reason~ : String)
  ProviderUnavailable(String)
}

///|
/// Raised when bounded pre-parse stdout framing rejects a child output record.
#derive(Eq, Debug)
pub(all) suberror StreamFrameError {
  StreamLineTooLarge(limit~ : Int32)
  StreamInvalidUtf8
  StreamMalformedJson(String)
}

///|
/// Validated absolute path to a resolved CLI executable, pinned between
/// capability probing and turn execution so relative `PATH` entries or CWD
/// lookalikes can never hijack launch.
#derive(Eq, Hash, Debug)
pub struct AbsoluteExecutable {
  priv path : String
}

///|
fn is_ascii_letter(ch : Char) -> Bool {
  (ch >= 'A' && ch <= 'Z') || (ch >= 'a' && ch <= 'z')
}

///|
fn has_ctrl(text : String) -> Bool {
  for ch in text {
    let c = ch.to_int()
    if c < 0x20 || c == 0x7F {
      return true
    }
  }
  false
}

///|
/// Returns true when `path` is syntactically an absolute path on `platform`.
pub fn is_absolute_path(path : String, platform : HostPlatform) -> Bool {
  if path.is_empty() || has_ctrl(path) {
    return false
  }
  match platform {
    Linux | MacOs => path.has_prefix("/")
    Windows => {
      if path.has_prefix("\\\\") && path.length() > 3 {
        return true
      }
      let chars = path.to_array()
      chars.length() >= 3 &&
      is_ascii_letter(chars[0]) &&
      chars[1] == ':' &&
      (chars[2] == '\\' || chars[2] == '/')
    }
  }
}

///|
/// Parses an `AbsoluteExecutable`, rejecting relative, empty, or
/// control-character paths.
pub fn AbsoluteExecutable::AbsoluteExecutable(
  path : String,
  platform : HostPlatform,
) -> AbsoluteExecutable raise ProviderLaunchError {
  if path.trim().is_empty() || !is_absolute_path(path, platform) {
    raise InvalidExecutablePath(path)
  }
  { path, }
}

///|
/// Returns the pinned absolute executable path string.
pub fn AbsoluteExecutable::as_string(self : AbsoluteExecutable) -> String {
  self.path
}

///|
/// Splits `PATH` from `env_vars` into absolute directories only, discarding
/// empty and relative segments so the current working directory is never
/// searched implicitly.
pub fn resolve_path_folders(
  env_vars : Map[String, String],
  platform : HostPlatform,
) -> ReadOnlyArray[String] {
  let (raw_path, sep) = match platform {
    Windows => {
      let mut found : String? = None
      env_vars.each((k, v) => {
        if found is None && k.to_upper() == "PATH" {
          found = Some(v)
        }
      })
      (found.unwrap_or(""), ";")
    }
    Linux | MacOs => (env_vars.get("PATH").unwrap_or(""), ":")
  }
  let out : Array[String] = []
  for part in raw_path.split(sep) {
    let dir = part.trim().to_owned()
    if is_absolute_path(dir, platform) {
      let cleaned = match platform {
        Windows =>
          if dir.length() > 3 && (dir.has_suffix("\\") || dir.has_suffix("/")) {
            dir[0:dir.length() - 1].to_owned()
          } else {
            dir
          }
        Linux | MacOs =>
          if dir.length() > 1 && dir.has_suffix("/") {
            dir[0:dir.length() - 1].to_owned()
          } else {
            dir
          }
      }
      out.push(cleaned)
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Returns true when `path` ends with a Windows directly-spawnable executable
/// extension (`.exe` or `.com`). `moonbitlang/async/process` appends `.exe` to
/// any other path on Windows, and `.cmd`/`.bat` wrappers cannot be spawned
/// safely without `cmd.exe`.
pub fn is_windows_spawnable_executable(path : String) -> Bool {
  let lower = path.to_lower()
  lower.has_suffix(".exe") || lower.has_suffix(".com")
}

///|
async fn is_executable_file(path : String, platform : HostPlatform) -> Bool {
  let kind = @fs.kind(path) catch { _ => return false }
  guard kind is Regular else { return false }
  match platform {
    Windows => is_windows_spawnable_executable(path)
    Linux | MacOs => @fs.can_execute(path) catch { _ => false }
  }
}

///|
/// Resolves `command` (either an explicit trusted absolute path or a bare
/// program name) to a pinned `AbsoluteExecutable` using only absolute `PATH`
/// entries. Never resolves relative paths or CWD lookalikes.
pub async fn find_executable(
  command : String,
  env_vars : Map[String, String],
  platform : HostPlatform,
) -> AbsoluteExecutable? {
  let trimmed = command.trim().to_owned()
  if trimmed.is_empty() || has_ctrl(trimmed) {
    return None
  }
  // If the caller supplied a path separator, it MUST be absolute.
  if trimmed.contains("/") || trimmed.contains("\\") {
    if !is_absolute_path(trimmed, platform) {
      return None
    }
    if is_executable_file(trimmed, platform) {
      return Some(AbsoluteExecutable(trimmed, platform)) catch { _ => None }
    }
    return None
  }
  let folders = resolve_path_folders(env_vars, platform)
  for folder in folders {
    match platform {
      Windows => {
        // `moonbitlang/async/process` only spawns `.exe`/`.com` directly on
        // Windows (it appends `.exe` to any other path), and avoiding `.cmd` /
        // `.bat` also eliminates `cmd.exe` metacharacter injection hazards.
        let lower = trimmed.to_lower()
        let candidates : Array[String] = if lower.has_suffix(".exe") ||
          lower.has_suffix(".com") {
          ["\{folder}\\\{trimmed}"]
        } else if lower.has_suffix(".cmd") || lower.has_suffix(".bat") {
          []
        } else {
          ["\{folder}\\\{trimmed}.exe", "\{folder}\\\{trimmed}.com"]
        }
        for c in candidates {
          if is_executable_file(c, platform) {
            return Some(AbsoluteExecutable(c, platform)) catch { _ => None }
          }
        }
      }
      Linux | MacOs => {
        let candidate = "\{folder}/\{trimmed}"
        if is_executable_file(candidate, platform) {
          return Some(AbsoluteExecutable(candidate, platform)) catch {
            _ => None
          }
        }
      }
    }
  }
  None
}

///|
/// Returns the current host environment as a plain map.
pub fn host_env_map() -> Map[String, String] {
  @env.get_env_vars()
}

///|
fn is_baseline_allowed_env_key(key : String, platform : HostPlatform) -> Bool {
  let upper = key.to_upper()
  if upper.has_prefix("MISSION_CONTROL_") {
    return false
  }
  match platform {
    Windows => {
      if upper.has_prefix("LC_") {
        return true
      }
      match upper {
        "PATH"
        | "HOME"
        | "TMPDIR"
        | "TEMP"
        | "TMP"
        | "LANG"
        | "TERM"
        | "NO_COLOR"
        | "HTTPS_PROXY"
        | "HTTP_PROXY"
        | "NO_PROXY"
        | "SSL_CERT_FILE"
        | "SSL_CERT_DIR"
        | "NODE_EXTRA_CA_CERTS"
        | "XDG_CONFIG_HOME"
        | "XDG_CACHE_HOME"
        | "XDG_DATA_HOME"
        | "XDG_STATE_HOME"
        | "ANTHROPIC_API_KEY"
        | "ANTHROPIC_BASE_URL"
        | "CLAUDE_CONFIG_DIR"
        | "OPENAI_API_KEY"
        | "OPENAI_BASE_URL"
        | "CODEX_HOME"
        | "USERPROFILE"
        | "USERNAME"
        | "APPDATA"
        | "LOCALAPPDATA"
        | "SYSTEMROOT"
        | "COMSPEC"
        | "PATHEXT"
        | "WINDIR" => true
        _ => false
      }
    }
    Linux | MacOs => {
      if key.has_prefix("LC_") {
        return true
      }
      match key {
        "PATH"
        | "HOME"
        | "USER"
        | "LOGNAME"
        | "TMPDIR"
        | "TEMP"
        | "TMP"
        | "LANG"
        | "TERM"
        | "NO_COLOR"
        | "HTTPS_PROXY"
        | "HTTP_PROXY"
        | "NO_PROXY"
        | "https_proxy"
        | "http_proxy"
        | "no_proxy"
        | "SSL_CERT_FILE"
        | "SSL_CERT_DIR"
        | "NODE_EXTRA_CA_CERTS"
        | "XDG_CONFIG_HOME"
        | "XDG_CACHE_HOME"
        | "XDG_DATA_HOME"
        | "XDG_STATE_HOME"
        | "ANTHROPIC_API_KEY"
        | "ANTHROPIC_BASE_URL"
        | "CLAUDE_CONFIG_DIR"
        | "OPENAI_API_KEY"
        | "OPENAI_BASE_URL"
        | "CODEX_HOME" => true
        _ => false
      }
    }
  }
}

///|
/// Builds an allowlisted child environment map for spawning CLI providers with
/// `inherit_env = false`. Never passes `MISSION_CONTROL_*` variables or
/// unapproved host secrets.
pub fn build_child_env(
  parent_env : Map[String, String],
  passthrough : ReadOnlyArray[String],
  platform : HostPlatform,
) -> Map[String, String] {
  let allowed_extra : Array[String] = []
  for name in passthrough {
    let trimmed = name.trim().to_owned()
    if !trimmed.is_empty() && !trimmed.to_upper().has_prefix("MISSION_CONTROL_") {
      allowed_extra.push(
        if platform is Windows {
          trimmed.to_upper()
        } else {
          trimmed
        },
      )
    }
  }
  let out : Map[String, String] = Map([])
  parent_env.each((k, v) => {
    if k.to_upper().has_prefix("MISSION_CONTROL_") {
      return
    }
    let normalized = if platform is Windows { k.to_upper() } else { k }
    if is_baseline_allowed_env_key(k, platform) ||
      allowed_extra.contains(normalized) {
      out[k] = v
    }
  })
  out
}

///|
fn flag_stem(arg : String) -> String {
  match arg.find("=") {
    Some(idx) => arg[0:idx].to_owned()
    None => arg
  }
}

///|
fn has_blocked_short_option_prefix(arg : String) -> Bool {
  // Block attached single-dash short options without `=` or space
  // (e.g., `-sworkspace-write`, `-C/etc`, `-c...`, `-aon-failure`, `-p...`, `-w...`, `-r...`).
  if arg.length() < 2 || !arg.has_prefix("-") || arg.has_prefix("--") {
    return false
  }
  let second = arg[1].to_int().unsafe_to_char()
  second == 's' ||
  second == 'C' ||
  second == 'c' ||
  second == 'p' ||
  second == 'a' ||
  second == 'w' ||
  second == 'r'
}

///|
/// Validates trusted `extra_args` against launcher-owned security and
/// wire-format flags (including `--flag=value`, attached short-option forms,
/// and `-c`/`--config` overrides).
pub fn validate_extra_args(
  extra_args : ReadOnlyArray[String],
) -> Unit raise ProviderLaunchError {
  let blocked_lower : Array[String] = [
    "-p", "--print", "--output-format", "--json", "--include-partial-messages", "--verbose",
    "--restricted", "--strict-mcp-config", "--mcp-config", "--disable-slash-commands",
    "--tools", "--allowedtools", "--allowed-tools", "--disallowedtools", "--disallowed-tools",
    "--permission-mode", "--dangerously-skip-permissions", "--allow-dangerously-skip-permissions",
    "--dangerously-bypass-approvals-and-sandbox", "--full-auto", "--yolo", "-a",
    "--ask-for-approval", "--add-dir", "--settings", "--setting-sources", "-s", "--sandbox",
    "-c", "--cd", "--worktree", "-w", "--ignore-rules", "--skip-git-repo-check",
    "-r", "--resume", "--json-schema", "--output-schema", "--config", "--",
  ]
  for arg in extra_args {
    let stem = flag_stem(arg)
    let stem_lower = stem.to_lower()
    if blocked_lower.contains(stem_lower) ||
      stem_lower.has_prefix("--dangerously-") ||
      has_blocked_short_option_prefix(arg) {
      raise DisallowedExtraArg(
        flag=arg,
        reason="flag is owned by the Mission Control launcher security policy",
      )
    }
  }
}

///|
/// Inserts validated `extra_args` immediately before the final `--` prompt
/// separator (or before `resume` if present in Codex argv).
pub fn splice_extra_args(
  base_args : ReadOnlyArray[String],
  extra_args : ReadOnlyArray[String],
) -> ReadOnlyArray[String] raise ProviderLaunchError {
  validate_extra_args(extra_args)
  if extra_args.is_empty() {
    return base_args
  }
  let out : Array[String] = []
  let mut inserted = false
  for arg in base_args {
    if !inserted && (arg == "resume" || arg == "--") {
      for extra in extra_args {
        out.push(extra)
      }
      inserted = true
    }
    out.push(arg)
  }
  if !inserted {
    for extra in extra_args {
      out.push(extra)
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Bounded pre-parse incremental byte line framer enforcing `max_bytes`
/// (`<= 1 MiB`) before UTF-8 decoding or JSON parsing.
pub struct BoundedLineFramer {
  priv max_bytes : Int32
  priv buf : Array[Byte]
}

///|
/// Constructs a `BoundedLineFramer` (default limit 1 MiB).
pub fn BoundedLineFramer::BoundedLineFramer(
  max_bytes~ : Int32 = max_stdout_line_bytes,
) -> BoundedLineFramer {
  let cap = if max_bytes > 0 { max_bytes } else { max_stdout_line_bytes }
  { max_bytes: cap, buf: [], }
}

///|
fn decode_utf8_line(raw : Array[Byte]) -> String raise StreamFrameError {
  let len = if raw.length() > 0 && raw[raw.length() - 1] == b'\r' {
    raw.length() - 1
  } else {
    raw.length()
  }
  let slice = Bytes::makei(len, i => raw[i])
  @utf8.decode(slice) catch {
    _ => raise StreamInvalidUtf8
  }
}

///|
/// Feeds a raw byte chunk from child stdout and returns all completed UTF-8
/// lines. Raises `StreamLineTooLarge` before allocating beyond `max_bytes` and
/// `StreamInvalidUtf8` on invalid byte sequences.
pub fn BoundedLineFramer::push_chunk(
  self : BoundedLineFramer,
  chunk : BytesView,
) -> ReadOnlyArray[String] raise StreamFrameError {
  let lines : Array[String] = []
  for b in chunk {
    if b == b'\n' {
      let line = decode_utf8_line(self.buf)
      self.buf.clear()
      lines.push(line)
    } else {
      if self.buf.length() >= self.max_bytes {
        self.buf.clear()
        raise StreamLineTooLarge(limit=self.max_bytes)
      }
      self.buf.push(b)
    }
  }
  ReadOnlyArray::from_array(lines)
}

///|
/// Flushes any trailing unterminated line at EOF.
pub fn BoundedLineFramer::finish(
  self : BoundedLineFramer,
) -> String? raise StreamFrameError {
  if self.buf.is_empty() {
    return None
  }
  let line = decode_utf8_line(self.buf)
  self.buf.clear()
  Some(line)
}

///|
/// Bounded stderr ring buffer retaining at most `max_bytes` (default 16 KiB).
pub struct BoundedStderrBuffer {
  priv max_bytes : Int32
  priv buf : Array[Byte]
}

///|
/// Constructs a `BoundedStderrBuffer`.
pub fn BoundedStderrBuffer::BoundedStderrBuffer(
  max_bytes~ : Int32 = max_stderr_bytes,
) -> BoundedStderrBuffer {
  let cap = if max_bytes > 0 { max_bytes } else { max_stderr_bytes }
  { max_bytes: cap, buf: [], }
}

///|
/// Appends raw stderr bytes, dropping oldest bytes once the cap is reached.
pub fn BoundedStderrBuffer::push_chunk(
  self : BoundedStderrBuffer,
  chunk : BytesView,
) -> Unit {
  for b in chunk {
    if self.buf.length() >= self.max_bytes {
      let half = self.max_bytes / 2
      let kept : Array[Byte] = []
      for i = half; i < self.buf.length(); i = i + 1 {
        kept.push(self.buf[i])
      }
      self.buf.clear()
      for k in kept {
        self.buf.push(k)
      }
    }
    self.buf.push(b)
  }
}

///|
/// Returns the retained stderr text decoded lossily as UTF-8.
pub fn BoundedStderrBuffer::to_string(self : BoundedStderrBuffer) -> String {
  if self.buf.is_empty() {
    return ""
  }
  let bytes = Bytes::makei(self.buf.length(), i => self.buf[i])
  @utf8.decode_lossy(bytes).trim().to_owned()
}

///|
/// Availability classification produced by probing a local CLI provider.
#derive(Eq, Debug)
pub(all) enum ProviderAvailability {
  Available(
    version~ : String,
    executable~ : AbsoluteExecutable,
    supported_mutations~ : ReadOnlyArray[@core.MutationPolicy],
    supports_effort~ : Bool,
    supports_isolated_mcp~ : Bool,
    supports_ambient_mcp_isolation~ : Bool,
  )
  NotFound
  Disabled
  Unusable(reason~ : String)
}

///|
/// Runs one bounded short-lived probe command (such as `--version` or `--help`)
/// with `inherit_env = false`, closed stdin, and an explicit millisecond
/// timeout.
pub async fn run_probe_command(
  exe : AbsoluteExecutable,
  args : ArrayView[String],
  env : Map[String, String],
  timeout_ms~ : Int32 = default_probe_timeout_ms,
  working_dir? : @core.WorkingDir,
) -> (Int32, String, String)? {
  @async.with_timeout_opt(timeout_ms, async fn() {
    for attempt = 0; attempt < 4; attempt = attempt + 1 {
      let (stdin_in, stdin_w) = @process.write_to_process()
      stdin_w.close()
      let res : Result[(Int32, String, String), Error] = try {
        let (code, stdout_data, stderr_data) = @process.collect_output(
          exe.as_string(),
          args,
          cwd?=working_dir.map(dir => dir.as_string()[:]),
          extra_env=env,
          inherit_env=false,
          stdin=stdin_in,
          no_console_window=true,
        )
        Ok(
          (
            code,
            @utf8.decode_lossy(stdout_data.binary()),
            @utf8.decode_lossy(stderr_data.binary()),
          ),
        )
      } catch {
        err => Err(err)
      }
      match res {
        Ok(result) => return result
        Err(err) =>
          if attempt < 3 {
            // Retry with short exponential backoff (25ms, 50ms, 100ms) to
            // absorb transient ETXTBSY on freshly written scripts under heavy
            // parallel CI load.
            @async.sleep(25 << attempt)
          } else {
            raise err
          }
      }
    }
    raise ProviderUnavailable("probe exhausted retry attempts")
  }) catch {
    _ => None
  }
}

///|
/// Collects descendant PIDs of `root_pid` from POSIX `ps -A -o pid=,ppid=`
/// output (`pid ppid` lines) in bottom-up order.
pub fn collect_descendant_pids(
  ps_output : String,
  root_pid : Int32,
) -> ReadOnlyArray[Int32] {
  let children : Map[Int32, Array[Int32]] = Map([])
  for raw_line in ps_output.split("\n") {
    let parts : Array[String] = []
    for tok in raw_line.trim().split(" ") {
      let t = tok.trim().to_owned()
      if !t.is_empty() {
        parts.push(t)
      }
    }
    if parts.length() >= 2 {
      let pid_opt = Some(@string.parse_int(parts[0])) catch { _ => None }
      let ppid_opt = Some(@string.parse_int(parts[1])) catch { _ => None }
      match (pid_opt, ppid_opt) {
        (Some(pid), Some(ppid)) if pid > 0 && ppid > 0 =>
          match children.get(ppid) {
            Some(list) => list.push(pid)
            None => children[ppid] = [pid]
          }
        _ => ()
      }
    }
  }
  let visited : Array[Int32] = []
  let queue : Array[Int32] = [root_pid]
  let mut idx = 0
  while idx < queue.length() {
    let cur = queue[idx]
    idx += 1
    match children.get(cur) {
      Some(kids) =>
        for k in kids {
          if !visited.contains(k) {
            visited.push(k)
            queue.push(k)
          }
        }
      None => ()
    }
  }
  // Return deepest descendants first so children die before parents reparent them.
  let reversed : Array[Int32] = []
  for i = visited.length() - 1; i >= 0; i = i - 1 {
    reversed.push(visited[i])
  }
  ReadOnlyArray::from_array(reversed)
}

///|
/// Extracts and normalizes `%SystemRoot%` from `env_vars` (trimming whitespace
/// and any trailing path separator).
fn windows_system_root(env_vars : Map[String, String]) -> String? {
  let mut sys_root : String? = None
  env_vars.each((k, v) => {
    if k.to_upper() == "SYSTEMROOT" && !v.trim().is_empty() {
      sys_root = Some(v.trim().to_owned())
    }
  })
  guard sys_root is Some(root) else { return None }
  if root.has_suffix("\\") || root.has_suffix("/") {
    Some(root[:root.length() - 1].to_owned())
  } else {
    Some(root)
  }
}

///|
/// Resolves `taskkill.exe` strictly under `%SystemRoot%\System32\taskkill.exe`
/// so Windows cancellation never performs a CWD/relative executable lookup.
pub fn windows_taskkill_path(
  env_vars : Map[String, String],
) -> AbsoluteExecutable? {
  guard windows_system_root(env_vars) is Some(clean) else { return None }
  let candidate = "\{clean}\\System32\\taskkill.exe"
  Some(AbsoluteExecutable(candidate, Windows)) catch {
    _ => None
  }
}

///|
/// Builds the minimal isolated environment (`SystemRoot`, `WINDIR`, `PATH`)
/// required for Windows `taskkill.exe` to load its WMI/COM DLLs while keeping
/// `inherit_env=false` (verified on Windows 11 ARM64 for Claim 33).
pub fn windows_taskkill_env(
  env_vars : Map[String, String],
) -> Map[String, String] {
  guard windows_taskkill_path(env_vars) is Some(_) &&
    windows_system_root(env_vars) is Some(clean) else {
    return Map([])
  }
  Map([
    ("SystemRoot", clean),
    ("WINDIR", clean),
    ("PATH", "\{clean}\\System32;\{clean}"),
  ])
}

///|
async fn read_posix_ps_table() -> String {
  let has_bin_ps = try (@fs.kind("/bin/ps") is Regular) catch {
    _ => false
  }
  let ps_bin = if has_bin_ps { "/bin/ps" } else { "/usr/bin/ps" }
  try {
    let (_, data, _) = @process.collect_output(
      ps_bin,
      ["-A", "-o", "pid=,ppid="],
      inherit_env=false,
    )
    @utf8.decode_lossy(data.binary())
  } catch {
    _ => ""
  }
}

///|
fn collect_live_posix_pids(ps_output : String) -> Map[Int32, Bool] {
  let live : Map[Int32, Bool] = Map([])
  for raw_line in ps_output.split("\n") {
    let parts : Array[String] = []
    for tok in raw_line.trim().split(" ") {
      let t = tok.trim().to_owned()
      if !t.is_empty() {
        parts.push(t)
      }
    }
    if parts.length() >= 1 {
      let pid_opt = Some(@string.parse_int(parts[0])) catch { _ => None }
      if pid_opt is Some(pid) && pid > 0 {
        live[pid] = true
      }
    }
  }
  live
}

///|
async fn kill_posix_descendants_hard(
  root_pid : Int32,
  captured : ReadOnlyArray[Int32],
  include_root~ : Bool,
) -> Unit {
  let ps_out = read_posix_ps_table()
  let live = collect_live_posix_pids(ps_out)
  let seen : Map[Int32, Bool] = Map([])
  let targets : Array[Int32] = []
  let add_subtree = (anchor : Int32) => {
    for child in collect_descendant_pids(ps_out, anchor) {
      if !seen.contains(child) {
        seen[child] = true
        targets.push(child)
      }
    }
  }
  if include_root {
    add_subtree(root_pid)
  }
  for cap_pid in captured {
    if live.contains(cap_pid) {
      add_subtree(cap_pid)
      if !seen.contains(cap_pid) {
        seen[cap_pid] = true
        targets.push(cap_pid)
      }
    }
  }
  for target_pid in targets {
    (@process.hard_cancel().0)(target_pid)
  }
  if include_root {
    (@process.hard_cancel().0)(root_pid)
  }
}

///|
/// Terminates an entire child process tree forcefully (POSIX descendants +
/// `SIGKILL`, Windows `%SystemRoot%\System32\taskkill.exe /PID <pid> /T /F` +
/// `TerminateProcess`).
pub async fn kill_process_tree_hard(
  pid : Int32,
  platform : HostPlatform,
) -> Unit {
  match platform {
    Windows => {
      let host_env = host_env_map()
      if windows_taskkill_path(host_env) is Some(taskkill_exe) {
        let _ = @process.collect_output(
          taskkill_exe.as_string(),
          ["/PID", pid.to_string(), "/T", "/F"],
          extra_env=windows_taskkill_env(host_env),
          inherit_env=false,
          no_console_window=true,
        ) catch {
          _ => (0, "", "")
        }
      }
      (@process.hard_cancel().0)(pid)
    }
    Linux | MacOs => kill_posix_descendants_hard(pid, [], include_root=true)
  }
}

///|
/// Builds a cross-platform process-tree `CancellationHandler` that delivers
/// `SIGTERM` (POSIX, bypassing inherited ignored `SIGINT`) or `SIGBREAK`
/// (Windows), waits up to `grace_ms` (waking immediately when `exited` becomes
/// true so already-exited parent PIDs are never signalled), and still tears
/// down any captured POSIX descendants that survived after the parent exited.
pub fn tree_cancel_handler(
  grace_ms~ : Int32 = default_cancel_grace_ms,
  platform~ : HostPlatform,
  exited~ : Ref[Bool]? = None,
  exited_cond~ : @cond_var.Cond? = None,
) -> @process.CancellationHandler {
  @process.CancellationHandler(async fn(pid) {
    if exited is Some(flag) && flag.val {
      return
    }
    // Capture POSIX descendants BEFORE signalling the parent so helpers that
    // survive parent exit (and get reparented to init/PID 1) remain owned and
    // are guaranteed to be terminated.
    let initial_descendants : ReadOnlyArray[Int32] = match platform {
      Linux | MacOs => collect_descendant_pids(read_posix_ps_table(), pid)
      Windows => []
    }
    let sig : @signal.Signal = match platform {
      Windows => SIGBREAK
      Linux | MacOs => SIGTERM
    }
    let grace = if grace_ms > 0 { grace_ms } else { 0 }
    if grace == 0 {
      match platform {
        Linux | MacOs =>
          kill_posix_descendants_hard(
            pid,
            initial_descendants,
            include_root=true,
          )
        Windows => kill_process_tree_hard(pid, platform)
      }
      return
    }
    // Deliver grace signal via moonbitlang/async/process graceful_cancel with a
    // long secondary timeout, raced against our grace window (which wakes
    // early if the process exits cleanly) so descendants are killed BEFORE the
    // parent is SIGKILLed and reparents them.
    @async.with_task_group(async fn(g) {
      g.spawn_bg(no_wait=true, async fn() {
        (@process.graceful_cancel(timeout=grace + 5000, signal=sig).0)(pid)
      })
      // Also deliver graceful SIGTERM to captured POSIX descendants upfront.
      if platform is (Linux | MacOs) {
        for desc_pid in initial_descendants {
          g.spawn_bg(no_wait=true, allow_failure=true, async fn() {
            (@process.graceful_cancel(timeout=grace + 5000, signal=sig).0)(
              desc_pid,
            )
          })
        }
      }
      match (exited, exited_cond) {
        (Some(flag), Some(cond)) => {
          let waited : Unit? = @async.with_timeout_opt(grace, async fn() {
            while !flag.val {
              cond.wait()
            }
          }) catch {
            _ => None
          }
          ignore(waited)
        }
        _ => @async.sleep(grace)
      }
      let parent_exited = exited is Some(flag) && flag.val
      match platform {
        Linux | MacOs =>
          if parent_exited {
            if !initial_descendants.is_empty() {
              // Parent exited promptly; give helpers a short moment to honor
              // SIGTERM, then SIGKILL any surviving reparented helpers.
              @async.protect_from_cancel(() => {
                @async.sleep(50)
                kill_posix_descendants_hard(
                  pid,
                  initial_descendants,
                  include_root=false,
                )
              })
            }
          } else {
            @async.protect_from_cancel(() => {
              kill_posix_descendants_hard(
                pid,
                initial_descendants,
                include_root=true,
              )
            })
          }
        Windows =>
          if !parent_exited {
            @async.protect_from_cancel(() => {
              kill_process_tree_hard(pid, platform)
            })
          }
      }
    }) catch {
      _ => {
        let parent_exited = exited is Some(flag) && flag.val
        match platform {
          Linux | MacOs =>
            @async.protect_from_cancel(() => {
              kill_posix_descendants_hard(
                pid,
                initial_descendants,
                include_root=!parent_exited,
              )
            })
          Windows =>
            if !parent_exited {
              @async.protect_from_cancel(() => {
                kill_process_tree_hard(pid, platform)
              })
            }
        }
      }
    }
  })
}

///|
/// Result of executing a streaming CLI subprocess with bounded stdout framing
/// and stderr capture.
#derive(Eq, Debug)
pub(all) enum StreamingCliResult {
  Exited(exit_code~ : Int32, stderr_summary~ : String)
  FramingFailed(error~ : StreamFrameError, stderr_summary~ : String)
  Cancelled(stderr_summary~ : String)
}

///|
/// Validates that a non-blank stdout line is syntactically valid JSON before
/// handing it to a dialect classifier.
pub fn validate_jsonl_line(line : String) -> Unit raise StreamFrameError {
  let trimmed = line.trim().to_owned()
  if trimmed.is_empty() {
    return
  }
  let parsed = @json.parse(trimmed) catch {
    err => raise StreamMalformedJson("\{err}")
  }
  guard parsed is Object(_) else {
    raise StreamMalformedJson("expected JSON object record")
  }
}

///|
/// Spawns a CLI subprocess with closed stdin, allowlisted child environment,
/// bounded 1 MiB stdout line framing, bounded 16 KiB stderr capture, and
/// cross-platform process-tree cancellation. Invokes `on_line` immediately as
/// each complete JSONL line arrives, before process exit.
/// The optional PID observer returns a cleanup to run once at exit or unwind.
pub async fn run_streaming_cli(
  exe : AbsoluteExecutable,
  args : ReadOnlyArray[String],
  working_dir~ : @core.WorkingDir,
  env~ : Map[String, String],
  platform~ : HostPlatform,
  on_line~ : (String) -> Unit,
  grace_ms~ : Int32 = default_cancel_grace_ms,
  max_line_bytes~ : Int32 = max_stdout_line_bytes,
  stdin_text~ : String? = None,
  cancel_signal? : async () -> Unit,
  on_spawn? : (Int32) -> () -> Unit,
) -> StreamingCliResult {
  let (stdin_in, stdin_w) = @process.write_to_process() catch {
    _ =>
      return Exited(
        exit_code=1,
        stderr_summary="failed to create child stdin pipe",
      )
  }
  if stdin_text is None {
    stdin_w.close()
  }
  let (stdout_r, stdout_w) = @process.read_from_process() catch {
    _ => {
      if stdin_text is Some(_) {
        stdin_w.close()
      }
      return Exited(
        exit_code=1,
        stderr_summary="failed to create child stdout pipe",
      )
    }
  }
  let (stderr_r, stderr_w) = @process.read_from_process() catch {
    _ => {
      if stdin_text is Some(_) {
        stdin_w.close()
      }
      stdout_r.close()
      stdout_w.close()
      return Exited(
        exit_code=1,
        stderr_summary="failed to create child stderr pipe",
      )
    }
  }
  let stderr_buf = BoundedStderrBuffer()
  let framer = BoundedLineFramer(max_bytes=max_line_bytes)
  let frame_err : Ref[StreamFrameError?] = Ref(None)
  let cancelled : Ref[Bool] = Ref(false)
  let exit_code_ref : Ref[Int32] = Ref(0)
  let exited : Ref[Bool] = Ref(false)
  let exited_cond = @cond_var.Cond()
  let mut stdin_handed_off = false
  let argv = args.iter().collect()
  let handler = tree_cancel_handler(
    grace_ms~,
    platform~,
    exited=Some(exited),
    exited_cond=Some(exited_cond),
  )
  let mut cleanup : (() -> Unit)? = None
  defer (if cleanup is Some(finish) { finish() })
  let run_res : Result[Unit, Error] = try {
    @async.with_task_group(async fn(group) {
      let proc = @process.spawn(
        group,
        exe.as_string(),
        argv,
        extra_env=env,
        inherit_env=false,
        stdin=stdin_in,
        stdout=stdout_w,
        stderr=stderr_w,
        cwd=working_dir.as_string(),
        no_console_window=true,
        cancel_handler=handler,
      )
      cleanup = on_spawn.map(observe => observe(proc.pid))
      // Close parent's write ends so EOF is observed promptly when child exits.
      stdout_w.close()
      stderr_w.close()
      // When piping a prompt over stdin, write UTF-8 payload asynchronously so
      // large prompts never deadlock against stdout/stderr buffers, then close.
      if stdin_text is Some(text) {
        let payload = @utf8.encode(text)
        stdin_handed_off = true
        group.spawn_bg(no_wait=true, async fn() {
          defer stdin_w.close()
          stdin_w.write(payload) catch {
            _ => ()
          }
        })
      }
      // Drain stderr into bounded ring buffer in background.
      group.spawn_bg(no_wait=true, async fn() {
        let chunk_buf = FixedArray::make(4096, b'\x00')
        while true {
          let n = stderr_r.read(chunk_buf, offset=0, max_len=4096) catch {
            _ => break
          }
          if n <= 0 {
            break
          }
          let view = Bytes::makei(n, i => chunk_buf[i])
          stderr_buf.push_chunk(view[:])
        }
      })
      // Optional caller cancellation trigger: runs grace-window tree cancel
      // while stdout reader keeps draining any late flushed usage until child
      // exits!
      let cancel_task : @async.Task[Unit]? = match cancel_signal {
        Some(wait_cancel) =>
          Some(
            group.spawn(no_wait=true, async fn() {
              wait_cancel()
              cancelled.val = true
              (handler.0)(proc.pid)
            }),
          )
        None => None
      }
      // Stream stdout through bounded pre-parse framer. Spawned with
      // `no_wait=true` so `with_task_group` cancels it cleanly if an orphaned
      // pipe lingers after the child exits.
      let read_task = group.spawn(no_wait=true, async fn() {
        let chunk_buf = FixedArray::make(8192, b'\x00')
        while true {
          let n = stdout_r.read(chunk_buf, offset=0, max_len=8192) catch {
            _ => break
          }
          if n <= 0 {
            break
          }
          let view = Bytes::makei(n, i => chunk_buf[i])
          let lines = framer.push_chunk(view[:]) catch {
            err => {
              frame_err.val = Some(err)
              kill_process_tree_hard(proc.pid, platform)
              stdout_r.close()
              break
            }
          }
          for line in lines {
            if !line.trim().is_empty() {
              validate_jsonl_line(line) catch {
                err => {
                  frame_err.val = Some(err)
                  kill_process_tree_hard(proc.pid, platform)
                  stdout_r.close()
                  return
                }
              }
              on_line(line)
            }
          }
        }
        if frame_err.val is None {
          match
            (framer.finish() catch {
              err => {
                frame_err.val = Some(err)
                None
              }
            }) {
            Some(line) if !line.trim().is_empty() =>
              match
                (try {
                  validate_jsonl_line(line)
                  None
                } catch {
                  err => Some(err)
                }) {
                Some(err) => frame_err.val = Some(err)
                None => on_line(line)
              }
            _ => ()
          }
        }
      })
      let code = proc.wait()
      if cleanup is Some(finish) {
        cleanup = None
        finish()
      }
      exited.val = true
      exited_cond.broadcast()
      exit_code_ref.val = code
      // If cancellation was triggered, wait for descendant cleanup in the
      // cancel handler to finish before tearing down the task group.
      if cancelled.val && cancel_task is Some(ct) {
        let _ = @async.with_timeout_opt(grace_ms + 2000, async fn() {
          ct.wait()
        }) catch {
          _ => None
        }
      }
      // Once child exits (or tree was killed), wait briefly for pipe drain then
      // cancel the reader task and close pipes so nothing can linger.
      let _ = @async.with_timeout_opt(200, async fn() { read_task.wait() })
      read_task.cancel()
      stdout_r.close()
      stderr_r.close()
    })
    Ok(())
  } catch {
    err => Err(err)
  }
  if stdin_text is Some(_) && !stdin_handed_off {
    stdin_w.close()
  }
  stdout_r.close()
  stderr_r.close()
  let stderr_summary = stderr_buf.to_string()
  if frame_err.val is Some(err) {
    return FramingFailed(error=err, stderr_summary~)
  }
  if cancelled.val {
    return Cancelled(stderr_summary~)
  }
  match run_res {
    Ok(_) => Exited(exit_code=exit_code_ref.val, stderr_summary~)
    Err(err) => {
      let summary = if stderr_summary.is_empty() {
        "\{err}"
      } else {
        "\{stderr_summary}\n\{err}"
      }
      Cancelled(stderr_summary=summary)
    }
  }
}
