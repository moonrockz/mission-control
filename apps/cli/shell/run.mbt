///|
/// Writes lines at once. A pipe that closed is no failure of the command.
///
/// `println` keeps its text in a native program while the output is a file or a pipe,
/// and `@env.exit` then loses it.
///
/// `@stdio` is the one of `moonbitlang/core/async`, as in the log. It has a lock for each
/// output. `moonbitlang/async/stdio` has other locks, and two writes at the same time end the
/// program.
async fn write_lines(lines : ArrayView[@command.Out]) -> Unit noraise {
  for start = 0; start < lines.length(); {
    // One write for the lines that go to the same place.
    let text = StringBuilder()
    let is_error = match lines[start] {
      Stdout(_) | StdoutText(_) => false
      Stderr(_) | StderrText(_) => true
    }
    let mut end = start
    while end < lines.length() {
      match lines[end] {
        Stderr(line) if is_error => text.write_string("\{line}\n")
        StderrText(part) if is_error => text.write_string(part)
        Stdout(line) if !is_error => text.write_string("\{line}\n")
        StdoutText(part) if !is_error => text.write_string(part)
        _ => break
      }
      end += 1
    }
    try {
      let bytes = @utf8.encode(text.to_string())
      if is_error {
        @stdio.stderr.write(bytes)
      } else {
        @stdio.stdout.write(bytes)
      }
    } catch {
      _ => ()
    }
    continue end
  }
}

///|
/// Stateful bounded line reader over `@stdio.stdin` for interactive stdio
/// protocols (`mission-control mcp`). Enforces `max_bytes` per line so an
/// oversized frame never exhausts memory before returning JSON-RPC `-32700`.
priv struct StdinLineReader {
  buf : Array[Byte]
  mut eof : Bool
}

///|
fn StdinLineReader::StdinLineReader() -> StdinLineReader {
  { buf: [], eof: false, }
}

///|
fn find_newline_byte(buf : Array[Byte]) -> Int32? {
  for i = 0; i < buf.length(); i = i + 1 {
    if buf[i] == b'\n' {
      return Some(i)
    }
  }
  None
}

///|
fn shift_front_bytes(buf : Array[Byte], count : Int32) -> Unit {
  if count <= 0 {
    return
  }
  if count >= buf.length() {
    buf.clear()
    return
  }
  let rem = buf.length() - count
  for i = 0; i < rem; i = i + 1 {
    buf[i] = buf[i + count]
  }
  buf.truncate(rem)
}

///|
async fn StdinLineReader::next_line(
  self : StdinLineReader,
  max_bytes : Int32,
) -> @command.StdinLine? noraise {
  let mut oversized = false
  for ;; {
    match find_newline_byte(self.buf) {
      Some(nl) => {
        if oversized || nl > max_bytes {
          shift_front_bytes(self.buf, nl + 1)
          return Some(Oversized)
        }
        let end = if nl > 0 && self.buf[nl - 1] == b'\r' { nl - 1 } else { nl }
        let line_bytes = Bytes::makei(end, i => self.buf[i])
        shift_front_bytes(self.buf, nl + 1)
        return Some(Line(@utf8.decode_lossy(line_bytes)))
      }
      None => {
        if self.buf.length() > max_bytes {
          oversized = true
          self.buf.clear()
        }
        if self.eof {
          if oversized {
            return Some(Oversized)
          }
          if self.buf.is_empty() {
            return None
          }
          let end = if self.buf.length() > 0 &&
            self.buf[self.buf.length() - 1] == b'\r' {
            self.buf.length() - 1
          } else {
            self.buf.length()
          }
          let line_bytes = Bytes::makei(end, i => self.buf[i])
          self.buf.clear()
          return Some(Line(@utf8.decode_lossy(line_bytes)))
        }
        let chunk : Bytes? = @stdio.stdin.read() catch { _ => None }
        match chunk {
          None => self.eof = true
          Some(bytes) if bytes.length() == 0 => self.eof = true
          Some(bytes) =>
            for b in bytes {
              self.buf.push(b)
            }
        }
      }
    }
  }
}

///|
/// The shell: build the host from the process, run the command, write its
/// lines and exit with its code.
///
/// The end is always `@env.exit`. A server in this process can have folder reads that
/// nothing can cancel, and the group would wait for them. After Ctrl+C, `serve` gives no
/// lines, and nothing here waits.
///
/// `extension_host` loads the module of an extension. An entry package without an engine
/// gives none. An embedding host can install trusted trigger services in
/// the serving process. No provider or credential is read from a project.
pub async fn run(
  extension_host? : &@extension.ExtensionHost,
  trigger_host? : @server.TriggerHost,
) -> Unit {
  @async.with_task_group(reads => {
    let args = program_args()
    if args == ["__github-store"] {
      @server.run_github_store_worker()
      @env.exit(0)
    }
    if args == [analysis_worker_subcommand] {
      @server.run_analysis_worker(
        reads~,
        app_version=@contracts.version().to_string(),
        extension_host?,
      )
      @env.exit(0)
    }
    let env_vars = @env.get_env_vars()
    let (platform, path_platform) : (@config.Platform, @core.Platform) = match
      @async.platform {
      Windows => (Windows, Windows)
      MacOS => (MacOs, MacOs)
      Linux => (Linux, Linux)
    }
    // The store of the whole machine: each drive on Windows, and `/` on the other systems.
    let store : &@provider.DocumentStore = @okf_fs.MachineStore(
      @paths.machine_layout(path_platform),
    )
    let stdin_reader = StdinLineReader()
    let host : @command.Host = {
      store,
      config_files: MachineFiles::{ platform, },
      working_dir: @env.current_dir().unwrap_or("/"),
      env_vars,
      platform: Some(platform),
      read_stdin: async fn() {
        if args is ["dry", ..] {
          return read_snapshot()
        }
        @utf8.decode(@stdio.stdin.read_all()) catch {
          _ => ""
        }
      },
      read_stdin_line: Some(async fn() {
        stdin_reader.next_line(@command.mcp_max_frame_bytes)
      }),
      clock: @okf.FixedClock(
        @okf.Instant::of_millis(@env.now().reinterpret_as_int64()),
      ),
      launcher: MachineLauncher::{
        trigger_host,
        env_vars,
        platform: path_platform,
        reads,
        servers: Map([]),
      },
      desktop_app: (source, logger) => {
        desktop_provider(source, logger, path_platform, env_vars)
      },
      log: (plan, work) => run_with_log(plan, work, path_platform, env_vars),
      real_folder: folder => @server.real_folder(folder, reads~),
      real_folder_strict: folder => @server.real_folder_strict(folder, reads~),
      write: line => write_lines([line]),
      stderr_is_terminal: stderr_is_terminal(),
      extension_host,
      workspace_files: MachineWorkspaceFiles::{
        machine: @server.RealMachine::RealMachine(reads),
      },
      repo_setup: MachineRepoSetupHost::{ },
    }
    let outcome = @command.execute_with_provider(args, host, provider=(
      permit,
      collection,
      input,
    ) => source_provider(host, path_platform, permit, collection, input))
    write_lines(outcome.lines)
    @env.exit(outcome.exit.to_int())
  })
}
