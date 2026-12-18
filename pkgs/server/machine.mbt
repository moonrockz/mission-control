///|
/// Opt-in, count-only instrumentation for the isolated browser benchmark.
let measure_journeys : Bool = @env.get_env_var("MISSION_CONTROL_BENCH_JOURNEYS") ==
  Some("1")

///|
/// Single async I/O boundary answering pure `@core.Inquiry[T]` decision trees.
pub(open) trait Machine {
  async fn run(Self, @core.ToolCall) -> @core.ToolAnswer noraise
  async fn look(Self, @core.FolderPath) -> @core.Looked noraise
  async fn names(Self, @core.FolderPath) -> @core.Listing noraise
  async fn read_file(Self, @core.FolderPath, @core.ReadLimit) -> @core.FileText noraise
  async fn read_prefix(Self, @core.FolderPath, @core.ReadLimit) -> @core.EvidencePrefix noraise = _
  async fn real_path(Self, @core.FolderPath) -> @core.RealPathAnswer noraise
}

///|
/// Executes a pure `@core.Inquiry[T]` decision tree against a `Machine`.
pub async fn[T] answer(
  inquiry : @core.Inquiry[T],
  machine : &Machine,
) -> T noraise {
  let mut step = inquiry
  while true {
    match step {
      Done(value) => return value
      Run(call, resume_fn) => step = resume_fn(machine.run(call))
      Look(path, resume_fn) => step = resume_fn(machine.look(path))
      Names(path, resume_fn) => step = resume_fn(machine.names(path))
      ReadFile(path, resume_fn) =>
        step = resume_fn(machine.read_file(path, @core.ReadLimit::standard()))
      ReadFileUpTo(path, limit, resume_fn) =>
        step = resume_fn(machine.read_file(path, limit))
      RealPath(path, resume_fn) => step = resume_fn(machine.real_path(path))
    }
  }
  panic()
}

///|
/// Raised when constructing a `MachineTimeout` with a zero duration.
#derive(Eq, Debug)
pub(all) suberror MachineTimeoutError {
  ZeroTimeout
}

///|
/// A validated positive per-call timeout (1 to 65535 milliseconds) for
/// `RealMachine` subprocess and filesystem operations.
#derive(Eq, Debug)
struct MachineTimeout {
  duration : Duration
}

///|
/// Constructs a positive `MachineTimeout` in milliseconds (1 to 65535).
pub fn MachineTimeout::MachineTimeout(
  millis : UInt16,
) -> MachineTimeout raise MachineTimeoutError {
  guard millis > 0 else { raise ZeroTimeout }
  { duration: Duration(millis), }
}

///|
/// The default `MachineTimeout` (5000 milliseconds).
pub fn MachineTimeout::default() -> MachineTimeout {
  { duration: Duration(5000), }
}

///|
/// The timeout in milliseconds.
pub fn MachineTimeout::millis(self : MachineTimeout) -> Int32 {
  self.duration.millis()
}

///|
/// Allowed external tool names that `RealMachine::run` may execute. `gh` runs
/// only with the arguments that `tool_refusal` accepts.
let allowed_tools : ReadOnlyArray[@core.ToolName] = [
  @core.ToolName::git(),
  @core.ToolName::gh(),
]

///|
/// The environment that each tool gets in addition to the environment of the
/// server. No tool asks for input or for a password (design RUN-3).
let tool_prompts_off : ReadOnlyArray[(String, String)] = [
  ("GH_PROMPT_DISABLED", "1"),
  ("GIT_TERMINAL_PROMPT", "0"),
]

///|
/// The only API operation permitted for a personal identity check.
let github_user_args : ReadOnlyArray[String] = [
  "api", "--hostname", "github.com", "user", "--jq", "{id: (.id | tostring), login: .login}",
]

///|
/// The reason that `RealMachine::run` refuses a call, or `None` when it runs
/// the call. A tool must be in `allowed_tools`. `gh` runs only as `gh pr list`
/// or a fixed issue, Discussion, Actions, project or milestone read, the authenticated user query or `gh auth status`, and `gh auth status` never with the option that prints
/// the token (`--show-token`, `-t`, or `t` in a group of short options), so a
/// call cannot write to GitHub or read a token (design RUN-3, ACC-1).
fn tool_refusal(call : @core.ToolCall) -> String? {
  let outside = Some("tool \"\{call.program}\" is not in the allowed tool list")
  guard allowed_tools.contains(call.program) else { return outside }
  guard call.program == @core.ToolName::gh() else { return None }
  let args = call.args
  if (args == github_user_args || is_work_read(args)) &&
    call.stdin.is_empty() &&
    call.output is Text {
    return None
  }
  match (args.get(0), args.get(1)) {
    (Some("pr"), Some("list")) => None
    (Some("auth"), Some("status")) =>
      if args.iter().any(shows_token) {
        Some(
          "tool \"gh\" with an option that prints the token is not in the allowed tool list",
        )
      } else {
        None
      }
    _ =>
      Some("tool \"gh\" with these arguments is not in the allowed tool list")
  }
}

///|
/// True when an argument of `gh auth status` asks for the token: the long
/// option `--show-token` (also with a value), or a group of short options
/// with `t`, such as `-t` or `-at`.
fn shows_token(arg : String) -> Bool {
  if arg.has_prefix("--") {
    arg == "--show-token" || arg.has_prefix("--show-token=")
  } else if arg.has_prefix("-") {
    arg.contains_char('t')
  } else {
    false
  }
}

///|
/// Production `Machine` implementation enforcing an allow-list of tools,
/// positive bounded timeouts, file reads with a limit, and detached filesystem probes
/// so hung network shares or slow subprocesses cannot stall calls.
pub struct RealMachine {
  priv spawn : (async () -> Unit) -> Unit
  priv timeout : MachineTimeout
  /// The environment that each tool gets in addition to the environment of
  /// the server and to `tool_prompts_off`.
  priv tool_env : Map[String, String]
  priv read_kind : async (@core.FolderPath) -> @core.Looked noraise
  priv read_names : async (@core.FolderPath) -> @core.Listing noraise
  priv read_text : async (@core.FolderPath, @core.ReadLimit) -> @core.FileText noraise
  priv resolve_real : async (@core.FolderPath) -> @core.RealPathAnswer noraise
}

///|
/// Constructs a `RealMachine` running filesystem probes in `reads` with a
/// validated positive per-call `timeout` (default 5000 ms). Each tool gets
/// the variables of `tool_env` in addition to the environment of the server,
/// so a test can turn off the settings of the machine for Git. The variables
/// that turn off the prompts of the tools always win.
pub fn[X] RealMachine::RealMachine(
  reads : @async.TaskGroup[X],
  timeout~ : MachineTimeout = MachineTimeout::default(),
  tool_env~ : Map[String, String] = Map([]),
) -> RealMachine {
  let env = Map([])
  for name, value in tool_env {
    env[name] = value
  }
  for pair in tool_prompts_off {
    env[pair.0] = pair.1
  }
  {
    spawn: run => reads.spawn_bg(run, no_wait=true),
    timeout,
    tool_env: env,
    read_kind: look_path,
    read_names: list_path,
    read_text: read_text_path,
    resolve_real: real_path_answer,
  }
}

///|
async fn read_text_path(
  path : @core.FolderPath,
  limit : @core.ReadLimit,
) -> @core.FileText noraise {
  let max_bytes = limit.bytes().to_int64()
  try {
    let file = @fs.open(path.to_string(), mode=ReadOnly)
    defer file.close()
    guard file.kind() is Regular else {
      return Failed("path is not a regular file")
    }
    if file.size() > max_bytes {
      return TooLarge
    }
    let chunks : Array[Bytes] = []
    let mut total : Int64 = 0L
    while true {
      match file.read_some(max_len=16384) {
        None => break
        Some(chunk) => {
          total += chunk.length().to_int64()
          if total > max_bytes {
            return TooLarge
          }
          chunks.push(chunk)
        }
      }
    }
    let out = FixedArray::make(total.to_int(), b'\x00')
    let mut offset = 0
    for chunk in chunks {
      for i in 0..<chunk.length() {
        out[offset + i] = chunk[i]
      }
      offset += chunk.length()
    }
    let bytes = Bytes::from_array(out)
    if limit.strict_utf8() {
      Found(
        @utf8.decode(bytes) catch {
          _ => return Failed("invalid UTF-8 in locked input")
        },
      )
    } else {
      Found(@utf8.decode_lossy(bytes))
    }
  } catch {
    error if is_missing(error) => Missing
    error => Failed(reason_of(error))
  }
}

///|
async fn real_path_answer(
  path : @core.FolderPath,
) -> @core.RealPathAnswer noraise {
  try real_path(path) catch {
    error if is_missing(error) => Missing
    error => Failed(reason_of(error))
  } noraise {
    resolved => Resolved(resolved)
  }
}

///|
async fn look_path(path : @core.FolderPath) -> @core.Looked noraise {
  try @fs.kind(path.to_string()) catch {
    @os_error.OSError(_) as err if err.is_ENOENT() => Missing
    @os_error.OSError(_) as err if err.is_EACCES() => Folder
    err => Failed(reason_of(err))
  } noraise {
    Directory => Folder
    Regular => File
    _ => Missing
  }
}

///|
async fn list_path(path : @core.FolderPath) -> @core.Listing noraise {
  try @fs.readdir(path.to_string()) catch {
    @os_error.OSError(_) as err if err.is_ENOENT() => Missing
    err => Failed(reason_of(err))
  } noraise {
    entries => Entries(ReadOnlyArray::from_array(entries))
  }
}

///|
async fn[T] run_detached(
  spawn : (async () -> Unit) -> Unit,
  timeout : MachineTimeout,
  work : async () -> T noraise,
  on_timeout : T,
) -> T noraise {
  let result : Ref[T?] = Ref(None)
  let ended = Ref(false)
  let end = @cond_var.Cond()
  spawn(() => {
    defer {
      ended.val = true
      end.broadcast()
    }
    result.val = Some(work())
  })
  try
    @async.with_timeout_opt(timeout.millis(), () => {
      while !ended.val {
        end.wait()
      }
    })
    |> ignore
  catch {
    _ => ()
  }
  match result.val {
    Some(value) => value
    None => on_timeout
  }
}

///|
/// Only names from the startup snapshot and tool overrides are needed.
fn github_override(key : String) -> Bool {
  key.to_upper()
  is ("GH_TOKEN"
  | "GITHUB_TOKEN"
  | "GH_ENTERPRISE_TOKEN"
  | "GITHUB_ENTERPRISE_TOKEN"
  | "GH_DEBUG")
}

///|
/// Runs an allowed tool with optional standard input (or an empty standard
/// input when `call.stdin` is empty), no console window on Windows, and the
/// prompts of the tools turned off, so a tool cannot wait for input.
pub impl Machine for RealMachine with fn run(self, call) {
  if tool_refusal(call) is Some(reason) {
    return Failed(reason)
  }
  if call.program == @core.ToolName::gh() && is_work_read(call.args) {
    let limit = if @core.is_counterpart_read(call.args) {
      counterpart_read_millis
    } else {
      self.timeout.millis()
    }
    let result = @async.with_timeout_opt(limit, () => self.run_work_read(call)) catch {
      @os_error.OSError(_) as err if err.is_ENOENT() => return NotInstalled
      _ => return Failed("Cannot read the GitHub response.")
    }
    return result.unwrap_or(TimedOut)
  }
  if call.program == @core.ToolName::gh() && call.args == github_user_args {
    if self.tool_env.keys().any(github_override) {
      return Failed("Use a personal GitHub CLI login.")
    }
  }
  if measure_journeys && call.program == @core.ToolName::git() {
    if call.args.contains("--show-toplevel") &&
      call.args.contains("--absolute-git-dir") {
      write_log("journey checkout")
    }
    write_log(
      if call.args.iter().any(a => a == "worktree") &&
        call.args.iter().any(a => a == "list") {
        "journey worktrees"
      } else {
        "journey git"
      },
    )
  }
  let res = @async.with_timeout_opt(self.timeout.millis(), () => {
    let (input, writer) = @process.write_to_process()
    if call.stdin.is_empty() {
      // The tool reads the end of the input at once.
      writer.close()
      @process.collect_output(
        call.program.to_string(),
        call.args.iter().collect(),
        extra_env=self.tool_env,
        stdin=input,
        cwd=call.cwd.to_string(),
        no_console_window=true,
      )
    } else {
      @async.with_task_group(group => {
        group.spawn_bg(no_wait=true, () => {
          try {
            defer writer.close()
            writer.write(@utf8.encode(call.stdin))
          } catch {
            // If the child exited before reading all input, `collect_output`
            // reports its exit code and stderr.
            _ => ()
          }
        })
        @process.collect_output(
          call.program.to_string(),
          call.args.iter().collect(),
          extra_env=self.tool_env,
          stdin=input,
          cwd=call.cwd.to_string(),
          no_console_window=true,
        )
      })
    }
  }) catch {
    @os_error.OSError(_) as err if err.is_ENOENT() =>
      return @core.ToolAnswer::NotInstalled
    err => return @core.ToolAnswer::Failed(reason_of(err))
  }
  match res {
    None => TimedOut
    Some((code, out_data, err_data)) => {
      let stderr = @utf8.decode_lossy(err_data.binary()[:])
      match call.output {
        Text => {
          let stdout = @utf8.decode_lossy(out_data.binary()[:])
          Exited(code~, stdout~, stderr~)
        }
        RawBytes => ExitedBytes(code~, stdout=out_data.binary(), stderr~)
      }
    }
  }
}

///|
pub impl Machine for RealMachine with fn look(self, path) {
  if measure_journeys {
    write_log("journey look")
  }
  run_detached(self.spawn, self.timeout, () => (self.read_kind)(path), TimedOut)
}

///|
pub impl Machine for RealMachine with fn names(self, path) {
  run_detached(
    self.spawn,
    self.timeout,
    () => (self.read_names)(path),
    Failed("listing timed out"),
  )
}

///|
pub impl Machine for RealMachine with fn read_file(self, path, limit) {
  run_detached(
    self.spawn,
    self.timeout,
    () => (self.read_text)(path, limit),
    TimedOut,
  )
}

///|
/// Custom machines without prefix support must not fall back to an unbounded read.
impl Machine with fn read_prefix(_self, _path, _limit) {
  Unreadable
}

///|
async fn read_prefix_path(
  path : @core.FolderPath,
  limit : @core.ReadLimit,
) -> @core.EvidencePrefix noraise {
  try {
    let file = @fs.open(path.to_string(), mode=ReadOnly)
    defer file.close()
    guard file.kind() is Regular else { return Unreadable }
    let size = file.size()
    let count = @cmp.minimum(size, limit.bytes().to_int64()).to_int()
    let bytes = if count == 0 {
      b""
    } else {
      file.read_exactly_at(count, position=0L)
    }
    Prefix(bytes, truncated=size > count.to_int64())
  } catch {
    error if is_missing(error) => Missing
    _ => Unreadable
  }
}

///|
pub impl Machine for RealMachine with fn read_prefix(self, path, limit) {
  run_detached(
    self.spawn,
    self.timeout,
    () => read_prefix_path(path, limit),
    Unreadable,
  )
}

///|
pub impl Machine for RealMachine with fn real_path(self, path) {
  run_detached(
    self.spawn,
    self.timeout,
    () => (self.resolve_real)(path),
    TimedOut,
  )
}

///|
/// Deterministic in-memory `Machine` implementation for acceptance and unit
/// tests running the real `GitBackend`, `GitMetadataDeriver`, source adapters,
/// mount providers, and `ProjectList`.
pub struct FakeMachine {
  priv on_run : (@core.ToolCall) -> @core.ToolAnswer
  priv on_look : (@core.FolderPath) -> @core.Looked
  priv on_names : (@core.FolderPath) -> @core.Listing
  priv on_read_file : (@core.FolderPath) -> @core.FileText
  priv on_real_path : (@core.FolderPath) -> @core.RealPathAnswer
}

///|
/// Constructs a `FakeMachine` from scripted handlers.
pub fn FakeMachine::FakeMachine(
  on_run~ : (@core.ToolCall) -> @core.ToolAnswer = _ => NotInstalled,
  on_look~ : (@core.FolderPath) -> @core.Looked = _ => Folder,
  on_names~ : (@core.FolderPath) -> @core.Listing = _ => Entries([]),
  on_read_file~ : (@core.FolderPath) -> @core.FileText = _ => Missing,
  on_real_path~ : (@core.FolderPath) -> @core.RealPathAnswer = p => Resolved(p),
) -> FakeMachine {
  { on_run, on_look, on_names, on_read_file, on_real_path, }
}

///|
pub impl Machine for FakeMachine with fn run(self, call) {
  (self.on_run)(call)
}

///|
pub impl Machine for FakeMachine with fn look(self, path) {
  (self.on_look)(path)
}

///|
pub impl Machine for FakeMachine with fn names(self, path) {
  (self.on_names)(path)
}

///|
pub impl Machine for FakeMachine with fn read_file(self, path, _limit) {
  (self.on_read_file)(path)
}

///|
pub impl Machine for FakeMachine with fn read_prefix(self, path, limit) {
  match (self.on_read_file)(path) {
    Found(text) => {
      let bytes = @utf8.encode(text)
      if bytes.length() > limit.bytes() {
        Prefix(bytes[:limit.bytes()].to_owned(), truncated=true)
      } else {
        Prefix(bytes, truncated=false)
      }
    }
    Missing => Missing
    _ => Unreadable
  }
}

///|
pub impl Machine for FakeMachine with fn real_path(self, path) {
  (self.on_real_path)(path)
}

///|
/// Answers a pure `@core.Inquiry[T]` synchronously using this `FakeMachine`'s
/// scripted handlers (useful inside synchronous Gherkin step definitions).
pub fn[T] FakeMachine::answer_sync(
  self : FakeMachine,
  inquiry : @core.Inquiry[T],
) -> T {
  let mut step = inquiry
  while true {
    match step {
      Done(value) => return value
      Run(call, resume_fn) => step = resume_fn((self.on_run)(call))
      Look(path, resume_fn) => step = resume_fn((self.on_look)(path))
      Names(path, resume_fn) => step = resume_fn((self.on_names)(path))
      ReadFile(path, resume_fn) | ReadFileUpTo(path, _, resume_fn) =>
        step = resume_fn((self.on_read_file)(path))
      RealPath(path, resume_fn) => step = resume_fn((self.on_real_path)(path))
    }
  }
  panic()
}

///|
/// Default built-in VCS backends (`GitBackend`).
pub fn default_backends() -> @core.Backends {
  @core.Backends::Backends([@git.GitBackend::GitBackend()]) catch {
    _ => @core.Backends::empty()
  }
}

///|
/// Default built-in metadata deriver chain (`GitMetadataDeriver`, then
/// `FolderPathDeriver`).
pub fn default_derivers() -> @core.MetadataDerivers {
  @core.MetadataDerivers::MetadataDerivers([
    @git.GitMetadataDeriver::GitMetadataDeriver() as &@core.MetadataDeriver,
    @core.FolderPathDeriver::{ } as &@core.MetadataDeriver,
  ])
}

///|
pub extend MachineTimeoutError with Eq::{not_equal, equal}

///|
pub extend MachineTimeoutError with @debug.Debug::{to_repr}

///|
pub extend MachineTimeout with Eq::{not_equal, equal}

///|
pub extend MachineTimeout with @debug.Debug::{to_repr}

///|
pub extend RealMachine with Machine::{run, look, names, read_file, real_path}

///|
pub extend FakeMachine with Machine::{run, look, names, read_file, real_path}

///|
/// Drain both pipes concurrently. An over-limit stream cancels the child
/// and its other reader. GitHub diagnostics never enter an intake reply.
async fn read_work_pipe(
  pipe : @process.ReadFromProcess,
  limit~ : Int32 = 32768,
) -> Bytes {
  defer pipe.close()
  let buf = Buffer()
  let mut size = 0
  while pipe.read_some(max_len=4096) is Some(chunk) {
    size += chunk.length()
    if size > limit {
      fail("GitHub response too large.")
    }
    buf.write_bytesview(chunk[:])
  }
  buf.to_bytes()
}

///|
async fn RealMachine::run_work_read(
  self : RealMachine,
  call : @core.ToolCall,
) -> @core.ToolAnswer {
  let (input, writer) = @process.write_to_process()
  writer.close()
  let (out, output) = @process.read_from_process()
  let (err, errors) = @process.read_from_process()
  @async.with_task_group(group => {
    let process = group.spawn(() => {
      @process.run(
        call.program.to_string(),
        call.args.iter().collect(),
        extra_env=self.tool_env,
        stdin=input,
        stdout=output,
        stderr=errors,
        cwd=call.cwd.to_string(),
        no_console_window=true,
      )
    })
    let limit = if @core.is_counterpart_read(call.args) {
      @core.counterpart_page_bytes
    } else {
      32768
    }
    let stdout = group.spawn(() => read_work_pipe(out, limit~))
    let stderr = group.spawn(() => read_work_pipe(err))
    let code = process.wait()
    ignore(stderr.wait())
    Exited(code~, stdout=@utf8.decode(stdout.wait()), stderr="")
  })
}

///|
/// The time for one read of a counterpart. A normal read takes 3 to 10 seconds,
/// and no view waits for it (`map-github-milestones`, design SRC-2).
let counterpart_read_millis : Int32 = 30000

///|
fn is_work_read(args : ReadOnlyArray[String]) -> Bool {
  @core.is_counterpart_read(args) ||
  @core.is_issue_read(args) ||
  @core.is_action_read(args) ||
  @core.is_discussion_read(args) ||
  @core.is_project_read(args)
}
