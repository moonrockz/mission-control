// Async native+wasm child worker process driver and pipe transport (IPC-1,
// P3-3, P3-4, P3-7). Uses owned `@process.Process` handles exclusively (never
// `@process.wait_pid`).

///|
/// Raised when worker transport, framing, codec, handshake, or spawn fails.
#derive(Eq, Debug)
pub(all) suberror WorkerTransportError {
  Closed
  ReadFailed(String)
  WriteFailed(String)
  FrameError(@core.WorkerFrameError)
  CodecError(@core.WorkerCodecError)
  HandshakeError(@core.WorkerHandshakeError)
  SpawnFailed(String)
}

///|
/// Human-readable message for a `WorkerTransportError`.
pub fn WorkerTransportError::message(self : WorkerTransportError) -> String {
  match self {
    Closed => "worker pipe closed"
    ReadFailed(msg) => "worker read failed: \{msg}"
    WriteFailed(msg) => "worker write failed: \{msg}"
    FrameError(err) => "worker frame error: \{@debug.to_string(err)}"
    CodecError(err) => "worker codec error: \{@debug.to_string(err)}"
    HandshakeError(err) => "worker handshake error: \{@debug.to_string(err)}"
    SpawnFailed(msg) => "worker spawn failed: \{msg}"
  }
}

///|
/// Open-closed byte-frame transport between hub and child worker (IPC-1).
pub(open) trait WorkerTransport {
  async fn send_frame(Self, Bytes, @core.FrameByteLimit) -> Unit raise WorkerTransportError
  async fn recv_frame(Self, @core.FrameByteLimit) -> Bytes raise WorkerTransportError
  fn close_input(Self) -> Unit
  fn close_output(Self) -> Unit
}

///|
/// Reads one length-prefixed frame from any `@io.Reader`.
async fn[R : @io.Reader] read_length_prefixed_frame(
  reader : R,
  limit : @core.FrameByteLimit,
) -> Bytes raise WorkerTransportError {
  let header = reader.read_exactly(4) catch {
    @io.ReaderClosed => raise Closed
    error => raise ReadFailed(reason_of(error))
  }
  let frame_len = @core.decode_frame_header(header[:], limit) catch {
    err => raise FrameError(err)
  }
  reader.read_exactly(frame_len) catch {
    @io.ReaderClosed => raise Closed
    error => raise ReadFailed(reason_of(error))
  }
}

///|
/// Writes one length-prefixed frame to any `@io.Writer`.
async fn[W : @io.Writer] write_length_prefixed_frame(
  writer : W,
  payload : Bytes,
  limit : @core.FrameByteLimit,
) -> Unit raise WorkerTransportError {
  let framed = @core.encode_frame(payload, limit) catch {
    err => raise FrameError(err)
  }
  writer.write(framed) catch {
    error => raise WriteFailed(reason_of(error))
  }
}

///|
/// Parent-side pipe transport wrapping `@process.WriteToProcess` (child stdin)
/// and `@process.ReadFromProcess` (child stdout).
priv struct ProcessWorkerTransport {
  stdin_writer : @process.WriteToProcess
  stdout_reader : @process.ReadFromProcess
  mut input_closed : Bool
  mut output_closed : Bool
}

///|
fn ProcessWorkerTransport::ProcessWorkerTransport(
  stdin_writer : @process.WriteToProcess,
  stdout_reader : @process.ReadFromProcess,
) -> ProcessWorkerTransport {
  { stdin_writer, stdout_reader, input_closed: false, output_closed: false, }
}

///|
impl WorkerTransport for ProcessWorkerTransport with fn send_frame(
  self,
  payload,
  limit,
) {
  write_length_prefixed_frame(self.stdin_writer, payload, limit)
}

///|
impl WorkerTransport for ProcessWorkerTransport with fn recv_frame(self, limit) {
  read_length_prefixed_frame(self.stdout_reader, limit)
}

///|
impl WorkerTransport for ProcessWorkerTransport with fn close_input(self) {
  if !self.input_closed {
    self.input_closed = true
    self.stdin_writer.close()
  }
}

///|
impl WorkerTransport for ProcessWorkerTransport with fn close_output(self) {
  if !self.output_closed {
    self.output_closed = true
    self.stdout_reader.close()
  }
}

///|
/// Live handle to one spawned worker instance. Both the real OS-process driver
/// and deterministic fake test drivers implement this trait.
pub(open) trait WorkerSession {
  fn pid(Self) -> Int32
  async fn send_request(Self, @core.WorkerRequestEnvelope) -> Unit raise WorkerTransportError
  async fn recv_reply(Self) -> @core.WorkerReplyEnvelope raise WorkerTransportError
  fn close_input(Self) -> Unit
  fn kill(Self) -> Unit
  async fn wait_exit(Self) -> Int32 noraise
}

///|
/// Open-closed driver trait that spawns worker sessions for `WorkerPool`
/// (SUP-1).
pub(open) trait WorkerDriver {
  async fn spawn(Self, slot~ : Int32) -> &WorkerSession raise WorkerTransportError
}

///|
/// Runs the versioned `Hello` / `HelloAck` handshake on a newly spawned worker
/// session (IPC-1, P3-3).
pub async fn run_hello_handshake(
  session : &WorkerSession,
  app_version : String,
) -> Unit raise WorkerTransportError {
  let req : @core.WorkerRequestEnvelope = Hello(
    protocol_version=@core.ProtocolVersion::current(),
    app_version~,
  )
  session.send_request(req)
  let reply_env = session.recv_reply()
  @core.verify_hello_ack(
    @core.ProtocolVersion::current(),
    app_version,
    reply_env,
  ) catch {
    err => raise HandshakeError(err)
  }
}

///|
/// Maps the server machine platform to `@agent_common.HostPlatform` for
/// cross-platform process-tree cancellation.
fn worker_host_platform() -> @agent_common.HostPlatform {
  match machine_platform() {
    Windows => Windows
    MacOs => MacOs
    Linux => Linux
  }
}

///|
/// Real OS-process worker session holding an owned `@process.Process` handle
/// (never calls `@process.wait_pid`, avoiding the Windows wasm defect).
priv struct ProcessWorkerSession {
  process : @process.Process
  transport : &WorkerTransport
  codec : &@core.WorkerCodec
  frame_limit : @core.FrameByteLimit
  log : async (String) -> Unit noraise
  exited : Ref[Bool]
  reaped : () -> Unit
  mut exit_logged : Bool
}

///|
impl WorkerSession for ProcessWorkerSession with fn pid(self) {
  self.process.pid
}

///|
impl WorkerSession for ProcessWorkerSession with fn send_request(self, envelope) {
  let bytes = self.codec.encode_request(envelope) catch {
    err => raise CodecError(err)
  }
  self.transport.send_frame(bytes, self.frame_limit)
}

///|
impl WorkerSession for ProcessWorkerSession with fn recv_reply(self) {
  let bytes = self.transport.recv_frame(self.frame_limit)
  self.codec.decode_reply(bytes[:]) catch {
    err => raise CodecError(err)
  }
}

///|
impl WorkerSession for ProcessWorkerSession with fn close_input(self) {
  self.transport.close_input()
}

///|
impl WorkerSession for ProcessWorkerSession with fn kill(self) {
  self.transport.close_input()
  self.transport.close_output()
  self.process.cancel()
}

///|
impl WorkerSession for ProcessWorkerSession with fn wait_exit(self) {
  let code = self.process.wait() catch { _ => return -1 }
  self.exited.val = true
  self.transport.close_input()
  self.transport.close_output()
  if !self.exit_logged {
    self.exit_logged = true
    (self.reaped)()
    (self.log)("worker_exited pid=\{self.process.pid}")
  }
  code
}

///|
/// OS-process `WorkerDriver` using `moonbitlang/async/process` parent-child
/// stdin/stdout pipes and forwarding child stderr with `[worker]` prefix.
priv struct ProcessWorkerDriver[X] {
  group : @async.TaskGroup[X]
  starter : Starter
  tracker : PoolTracker
  spec : @core.WorkerSpec
  codec : &@core.WorkerCodec
  log : async (String) -> Unit noraise
  extra_env : Map[String, String]
}

///|
fn[X] ProcessWorkerDriver::ProcessWorkerDriver(
  group : @async.TaskGroup[X],
  starter : Starter,
  tracker : PoolTracker,
  spec~ : @core.WorkerSpec = @core.WorkerSpec::default(),
  codec~ : &@core.WorkerCodec = @core.JsonWorkerCodec() as &@core.WorkerCodec,
  log~ : async (String) -> Unit noraise = write_log,
  extra_env~ : Map[String, String] = Map([]),
) -> ProcessWorkerDriver[X] {
  { group, starter, tracker, spec, codec, log, extra_env, }
}

///|
/// Forwards stderr lines from a child worker process to `log` with a `[worker]`
/// prefix until the pipe closes.
async fn forward_worker_stderr(
  stderr_reader : @process.ReadFromProcess,
  log : async (String) -> Unit noraise,
) -> Unit noraise {
  defer stderr_reader.close()
  for ;; {
    let line = stderr_reader.read_until("\n") catch { _ => break }
    match line {
      Some(text) => {
        let trimmed = text.trim_end(chars="\r\n").to_owned()
        if !trimmed.is_empty() {
          log("[worker] \{trimmed}")
        }
      }
      None => break
    }
  }
}

///|
impl[X] WorkerDriver for ProcessWorkerDriver[X] with fn spawn(self, slot~) {
  let (stdin_in, stdin_writer) = @process.write_to_process() catch {
    error => raise SpawnFailed(reason_of(error))
  }
  let (stdout_reader, stdout_out) = @process.read_from_process() catch {
    error => {
      stdin_writer.close()
      raise SpawnFailed(reason_of(error))
    }
  }
  let (stderr_reader, stderr_out) = @process.read_from_process() catch {
    error => {
      stdin_writer.close()
      stdout_reader.close()
      raise SpawnFailed(reason_of(error))
    }
  }
  let (inherit_env, child_env) : (Bool, Map[String, String]) = match
    self.spec.env_policy() {
    InheritAll => (true, self.extra_env)
    Allowlist(names) => {
      let env : Map[String, String] = Map([])
      let host_vars = @env.get_env_vars()
      for name in names {
        if host_vars.get(name) is Some(v) {
          env[name] = v
        }
      }
      for k, v in self.extra_env {
        env[k] = v
      }
      (false, env)
    }
  }
  let exited : Ref[Bool] = Ref(false)
  let proc = @process.spawn(
    self.group,
    self.starter.program,
    self.starter.args[:],
    extra_env=child_env,
    inherit_env~,
    stdin=stdin_in,
    stdout=stdout_out,
    stderr=stderr_out,
    no_console_window=true,
    // Full process-tree teardown on cancel (Claim 33 / Task 1.2): on Windows
    // invokes `%SystemRoot%\System32\taskkill.exe /PID <pid> /T /F` before
    // `TerminateProcess` so child `moonrun.exe` spawned by shims or `moonx`
    // cannot survive as an orphan; on POSIX kills captured descendants + SIGKILL.
    cancel_handler=@agent_common.tree_cancel_handler(
      grace_ms=0,
      platform=worker_host_platform(),
      exited=Some(exited),
    ),
    no_wait=true,
  ) catch {
    error => {
      stdin_writer.close()
      stdout_reader.close()
      stderr_reader.close()
      raise SpawnFailed(reason_of(error))
    }
  }
  // Logging can suspend after spawn but before the pool receives a
  // session. The driver still owns the process and pipes at that point.
  let activity = self.tracker.slots[slot]
  let generation = activity.generation
  let reaped = activity.spawned(generation, proc.pid)
  let mut handed_off = false
  defer (if !handed_off {
    stdin_writer.close()
    stdout_reader.close()
    stderr_reader.close()
    proc.cancel()
    defer reaped()
    @async.protect_from_cancel(() => ignore(proc.wait())) catch {
      _ => ()
    }
  })
  (self.log)("worker_started pid=\{proc.pid} slot=\{slot}")
  let log_fn = self.log
  self.group.spawn_bg(no_wait=true, () => {
    forward_worker_stderr(stderr_reader, log_fn)
  })
  let transport = ProcessWorkerTransport(stdin_writer, stdout_reader)
    as &WorkerTransport
  let session : ProcessWorkerSession = {
    process: proc,
    transport,
    codec: self.codec,
    frame_limit: self.spec.frame_byte_limit(),
    log: self.log,
    exited,
    reaped,
    exit_logged: false,
  }
  handed_off = true
  session as &WorkerSession
}

///|
pub extend WorkerTransportError with Eq::{not_equal, equal}

///|
pub extend WorkerTransportError with @debug.Debug::{to_repr}
