// The load of an extension: the checks before the engine reads a byte of the
// module, the sandbox, the policy and the limits.

///|
/// The fixed limit for the memory of a request and a reply, in pages of
/// WebAssembly memory: 512 pages are 32 mebibytes. A declaration cannot
/// change it.
pub const TRANSFER_MEMORY_PAGES : Int32 = 512

///|
/// The number of failed calls after which the host stops a call port.
pub const MAX_FAILED_CALLS : Int32 = 4

///|
/// The seed of the random bytes that a guest gets. Each instance starts with
/// it again, so a guest gets the same bytes in each run of each program.
const RANDOM_SEED : UInt64 = 0x4d697373696f6e43UL

///|
/// The extension host for the native target.
///
/// A module gets the bytes of a request and gives the bytes of a reply. It
/// gets no file, no folder, no environment variable, no argument, no network
/// connection, no configuration value and no log. Its clock is fixed at the
/// Unix epoch, and its random bytes are the same in each run.
pub struct ExtismHost {
  priv clock : () -> Int64
  priv bounds : () -> @engine.Bounds
}

///|
/// Makes a host. It starts no engine: a program that loads no extension pays
/// nothing for its host.
///
/// `clock` gives a time in milliseconds. The host uses it only to add the
/// time of the calls of a call port, so only the difference of two answers
/// counts. `bounds` says which limits the engine enforces. Without it the
/// host asks the engine at its first load, and a test gives a different
/// answer.
pub fn ExtismHost::ExtismHost(
  clock~ : () -> Int64 = system_clock,
  bounds? : @engine.Bounds,
) -> ExtismHost {
  let bounds = match bounds {
    Some(given) => () => given
    None => engine_bounds()
  }
  { clock, bounds, }
}

///|
/// The answer of the engine about the limits that it enforces. The question
/// starts the engine, so the host asks it one time, at the first load.
fn engine_bounds() -> () -> @engine.Bounds {
  let answer : Ref[@engine.Bounds?] = Ref(None)
  () => {
    match answer.val {
      Some(bounds) => bounds
      None => {
        let bounds = @engine.Engine::default().bounds()
        answer.val = Some(bounds)
        bounds
      }
    }
  }
}

///|
/// The clock of the system, in milliseconds.
fn system_clock() -> Int64 {
  @env.now().reinterpret_as_int64()
}

///|
/// The name of the first limit that the engine does not enforce.
fn unenforced_limit(bounds : @engine.Bounds) -> String? {
  if bounds.memory is NotEnforced {
    Some("memory")
  } else if bounds.budget is NotEnforced {
    Some("instructions")
  } else if bounds.interruption is NotEnforced {
    Some("time")
  } else {
    None
  }
}

///|
/// The SHA-256 digest of the bytes of a module.
fn module_digest(bytes : Bytes) -> @extension.Sha256Digest? {
  let hash = @crypto.sha256(bytes)
  try
    @extension.Sha256Digest::of_hash(
      Bytes::makei(hash.length(), index => hash[index]),
    )
  catch {
    _ => None
  } noraise {
    digest => Some(digest)
  }
}

///|
/// A source of random bytes with a fixed seed (SplitMix64). Equal requests in
/// an equal order give equal bytes.
fn fixed_random() -> (Int32) -> Bytes {
  let state : Ref[UInt64] = Ref(RANDOM_SEED)
  count => {
    Bytes::makei(count, _ => {
      state.val = state.val + 0x9E3779B97F4A7C15UL
      let first = (state.val ^ (state.val >> 30)) * 0xBF58476D1CE4E5B9UL
      let second = (first ^ (first >> 27)) * 0x94D049BB133111EBUL
      ((second ^ (second >> 31)) & 0xFFUL).to_byte()
    })
  }
}

///|
/// The manifest of one instance: the bytes of the module, the limits, the
/// policy that refuses each capability, and a WASI sandbox with no folder, no
/// argument and no variable, a clock at the Unix epoch and random bytes from
/// a fixed seed. The sandbox has no sink, so it discards each byte that the
/// guest writes to standard output or to standard error.
fn instance_manifest(
  bytes : Bytes,
  limits : @extension.HostLimits,
) -> @extism.Manifest raise @engine.LimitError {
  let engine_limits = @extism.Limits::default()
    .plugin_memory(@engine.PageCount::parse(limits.memory().pages()))
    .kernel_memory(@engine.PageCount::parse(TRANSFER_MEMORY_PAGES))
    .budget(@engine.Budget::parse(limits.instructions().instructions()))
    .deadline(@engine.Deadline::parse(limits.deadline().milliseconds()))
  let policy = @extism.Policy::default()
    .config(Empty)
    .variables(Empty)
    .logging(Discard)
    .http(Deny)
  let sandbox = @wasi.Sandbox::new()
    .clock({ time: _ => 0UL, resolution: _ => 1UL, })
    .random(fixed_random())
  @extism.Manifest::new(bytes)
  .limits(engine_limits)
  .policy(policy)
  .wasi(sandbox)
}

///|
/// The text of a trap, for a person who reads a finding.
fn trap_text(kind : @engine.TrapKind) -> String {
  match kind {
    Unreachable => "the guest stopped itself (unreachable)"
    MemoryOutOfBounds => "the guest read or wrote outside its memory"
    DivideByZero => "the guest divided by zero"
    IntegerOverflow => "an integer of the guest was too large"
    InvalidConversion => "the guest converted a number that has no integer"
    StackExhausted => "the stack of the guest was full"
    IndirectCall => "the guest called a function of a different type"
    TableOutOfBounds => "the guest read outside a table"
    Host => "a function of the host stopped the guest"
    Other => "the guest stopped with a trap"
  }
}

///|
/// The text of a failure of the engine in a call.
fn engine_failure_text(error : @engine.CallError) -> String {
  match error {
    Trap(kind) => trap_text(kind)
    BudgetExhausted => "the guest reached the instruction limit"
    Interrupted => "the guest reached the time limit"
    MemoryLimit => "the guest reached the memory limit"
    Host(HostError(message)) => "a function of the host failed: \{message}"
    Host(Exit(code)) => "the guest ended with the exit code \{code}"
    UnknownExport(name) => "the module has no export \{name}"
    ArgumentMismatch(name, detail) =>
      "the export \{name} has a different signature: \{detail}"
    Unusable => "the instance cannot run after an earlier failure"
  }
}

///|
/// The reason why the engine did not load a module.
fn load_failure_text(error : @extism.LoadError) -> String {
  match error {
    UnlinkedImport(module_name, name) =>
      "the module imports the function \{name} of the module \{module_name}, and the host does not give that function"
    WrongSignature(import_name, detail) =>
      "the module imports \{import_name} with a different signature: \{detail}"
    Engine(Invalid(message)) =>
      "the bytes are not a valid WebAssembly module: \{message}"
    Engine(FeatureUnsupported(feature)) =>
      "the module uses the feature \{feature.name()}, and the engine does not support it"
    Engine(LinkError(import_name, detail)) =>
      "the host cannot link the import \{import_name} of the module: \{detail}"
    Engine(CeilingBelowInitial(ceiling, initial)) =>
      "the module starts with \{initial} pages of memory, and its limit is \{ceiling} pages"
    Engine(Start(failure)) =>
      "the start of the module failed: \{engine_failure_text(failure)}"
  }
}

///|
/// Loads the module of an extension. Each load makes a new instance with a
/// call port of its own.
///
/// The checks that need no engine come first: the size, and the digest when
/// the declaration has one. A module does not load when the engine does not
/// enforce one of the three limits.
pub impl @extension.ExtensionHost for ExtismHost with fn load(self, extension) {
  let size = extension.bytes.length()
  if size > @extension.MAX_MODULE_BYTES {
    return Unavailable(
      LoadFailed(
        @extension.GuestMessage(
          "the module has \{size} bytes, and the limit is \{@extension.MAX_MODULE_BYTES} bytes",
        ),
      ),
    )
  }
  if extension.digest is Some(declared) {
    match module_digest(extension.bytes) {
      Some(actual) =>
        if actual != declared {
          return Unavailable(
            DigestDifferent(
              "the declaration has the digest \{declared}, and the file has the digest \{actual}",
            ),
          )
        }
      None =>
        return Unavailable(
          LoadFailed(
            @extension.GuestMessage("the host has no digest of the module"),
          ),
        )
    }
  }
  if unenforced_limit((self.bounds)()) is Some(limit) {
    return Unavailable(
      LoadFailed(
        @extension.GuestMessage(
          "the engine does not enforce the limit of \{limit}",
        ),
      ),
    )
  }
  let port = ExtismPort::new(extension, self.clock)
  match port.instantiate() {
    Ok(_) => Loaded(port)
    Err(reason) => Unavailable(LoadFailed(@extension.GuestMessage(reason)))
  }
}
