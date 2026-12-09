// The call port of a loaded extension: one instance of the module, the
// errors of a call, a new instance after a failed call, and the stop of the
// port.

///|
/// The call port of one load.
///
/// The port is the adapter between the pure code and the engine, so it keeps
/// state: the instance, the number of failed calls, the time of its calls and
/// the reason of its stop. No other code can read or change these fields.
priv struct ExtismPort {
  bytes : Bytes
  limits : @extension.HostLimits
  clock : () -> Int64
  /// The instance of the module. It is `None` after a call that ended with a
  /// limit, a refused capability or a failure of the engine.
  mut plugin : @extism.Plugin?
  mut failed_calls : Int32
  mut spent_ms : Int64
  mut stopped : @extension.StopReason?
}

///|
/// A port without an instance. `instantiate` makes the first one.
fn ExtismPort::new(
  extension : @extension.ExtensionModule,
  clock : () -> Int64,
) -> ExtismPort {
  {
    bytes: extension.bytes,
    limits: extension.limits,
    clock,
    plugin: None,
    failed_calls: 0,
    spent_ms: 0L,
    stopped: None,
  }
}

///|
/// Makes a new instance of the module and keeps it, or gives the reason why
/// the engine did not load the module.
fn ExtismPort::instantiate(self : ExtismPort) -> Result[@extism.Plugin, String] {
  let manifest = instance_manifest(self.bytes, self.limits) catch {
    _ => return Err("the engine does not accept a limit of the declaration")
  }
  let plugin = @extism.Plugin::load(manifest) catch {
    error => return Err(load_failure_text(error))
  }
  self.plugin = Some(plugin)
  Ok(plugin)
}

///|
/// The outcome of one call of the engine: the call error for the caller, and
/// if the instance can run the next call.
priv struct CallFailure {
  error : @extension.ExtensionCallError
  instance_usable : Bool
}

///|
/// An engine failure with its cause. The instance does not run again.
fn engine_failure(text : String) -> CallFailure {
  { error: Engine(@extension.GuestMessage(text)), instance_usable: false, }
}

///|
/// The text of a call that the policy refused.
fn denied_text(call : @extism.DeniedCall) -> String {
  let buf = StringBuilder()
  buf.write_string(call.function)
  if call.method_ is Some(http_method) {
    buf.write_string(" \{http_method}")
  }
  if call.url is Some(url) {
    buf.write_string(" \{url}")
  }
  buf.to_string()
}

///|
/// Maps an error of the host library to a call error of the contract.
///
/// An error that the guest reports and a missing export leave the instance as
/// it is. Each other error ends the instance: a limit, a refused capability
/// and a failure of the engine.
fn call_failure(
  export_name : @extension.ExportName,
  error : @extism.CallError,
) -> CallFailure {
  match error {
    Plugin(_, message) =>
      { error: Guest(@extension.GuestMessage(message)), instance_usable: true, }
    UnknownExport(_) => { error: NoExport(export_name), instance_usable: true, }
    Engine(UnknownExport(_)) =>
      { error: NoExport(export_name), instance_usable: true, }
    Denied(call) =>
      {
        error: Denied(@extension.GuestMessage(denied_text(call))),
        instance_usable: false,
      }
    MemoryLimit(PluginMemory) =>
      { error: MemoryLimit(GuestMemory), instance_usable: false, }
    MemoryLimit(KernelMemory) =>
      { error: MemoryLimit(TransferMemory), instance_usable: false, }
    Engine(MemoryLimit) =>
      { error: MemoryLimit(GuestMemory), instance_usable: false, }
    Engine(BudgetExhausted) =>
      { error: InstructionLimit, instance_usable: false, }
    Engine(Interrupted) => { error: TimeLimit, instance_usable: false, }
    Engine(failure) => engine_failure(engine_failure_text(failure))
    // The library runs the start of the guest runtime (`_initialize`) in the first call of
    // an instance, and not in the load. A limit there is the limit of that call.
    Initialization(MemoryLimit) =>
      { error: MemoryLimit(GuestMemory), instance_usable: false, }
    Initialization(BudgetExhausted) =>
      { error: InstructionLimit, instance_usable: false, }
    Initialization(Interrupted) => { error: TimeLimit, instance_usable: false, }
    Initialization(failure) =>
      engine_failure(
        "the start of the module failed: \{engine_failure_text(failure)}",
      )
    Exit(code) => engine_failure("the guest ended with the exit code \{code}")
    HostFunction(name, message) =>
      engine_failure("the function \{name} of the host failed: \{message}")
    Limit(name) => engine_failure("the guest reached the limit of \{name}")
  }
}

///|
/// Counts a failed call: the instance is gone, and the fourth failed call
/// stops the port.
fn ExtismPort::record_failed_call(self : ExtismPort) -> Unit {
  self.plugin = None
  self.failed_calls += 1
  if self.failed_calls >= MAX_FAILED_CALLS && self.stopped is None {
    self.stopped = Some(FailedCalls)
  }
}

///|
/// Adds the time of one call. The port stops when the sum is at the limit of
/// the total time.
fn ExtismPort::record_time(self : ExtismPort, started : Int64) -> Unit {
  let elapsed = (self.clock)() - started
  if elapsed > 0L {
    self.spent_ms += elapsed
  }
  if self.spent_ms >= self.limits.total().milliseconds().to_int64() &&
    self.stopped is None {
    self.stopped = Some(TotalTime)
  }
}

///|
/// One call of the guest, with no count of its time.
fn ExtismPort::call_guest(
  self : ExtismPort,
  export_name : @extension.ExportName,
  request : BytesView,
) -> Bytes raise @extension.ExtensionCallError {
  let plugin = match self.plugin {
    Some(plugin) => plugin
    None =>
      match self.instantiate() {
        Ok(plugin) => plugin
        Err(reason) => {
          self.record_failed_call()
          raise Engine(@extension.GuestMessage(reason))
        }
      }
  }
  let name = @extism.ExportName::parse(export_name.as_str()) catch {
    _ => raise NoExport(export_name)
  }
  if !plugin.has_function(name) {
    raise NoExport(export_name)
  }
  plugin.call(name, request) catch {
    error => {
      let failure = call_failure(export_name, error)
      if !failure.instance_usable {
        self.record_failed_call()
      }
      raise failure.error
    }
  }
}

///|
/// Calls an export of the guest.
///
/// A stopped port calls nothing. After a call that ended the instance, the
/// next call gets a new instance.
impl @extension.ExtensionPort for ExtismPort with fn call(
  self,
  export_name,
  request,
) {
  if self.stopped is Some(reason) {
    raise Stopped(reason)
  }
  let started = (self.clock)()
  // The time of a failed call counts also.
  defer self.record_time(started)
  self.call_guest(export_name, request)
}

///|
impl @extension.ExtensionPort for ExtismPort with fn stop_reason(self) {
  self.stopped
}
