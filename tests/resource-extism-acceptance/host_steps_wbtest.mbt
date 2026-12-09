// The steps of the scenarios of the capability `resource/extension-host`.
// Each scenario runs a guest of `tests/extension-guests` in the real engine.

///|
/// The result of one call through a call port.
priv enum CallOutcome {
  Replied(String)
  Failed(@extension.ExtensionCallError)
}

///|
/// The state of one scenario.
priv struct HostWorld {
  /// The name of each scenario that the runner started, for the whole run.
  ran : Array[String]
  /// The bytes of the module, and the digest and the limits of the
  /// declaration.
  mut bytes : Bytes
  mut digest : @extension.Sha256Digest?
  mut memory : @extension.MemoryCeiling
  mut instructions : @extension.InstructionBudget
  mut deadline : @extension.CallDeadline
  mut total : @extension.TotalCallTime
  /// The milliseconds that the clock of the host counts for each call, or 0
  /// for the clock of the system.
  mut clock_step : Int64
  clock : Ref[Int64]
  /// The answer of the engine for the limits that it enforces.
  mut bounds : @engine.Bounds
  /// True when the host asks the engine itself, as the host of the native command does.
  mut asks_engine : Bool
  /// The answer of each load, and the result of each call.
  states : Array[@extension.ExtensionState]
  outcomes : Array[CallOutcome]
  /// The time of the last call on the clock of the system, in milliseconds.
  mut elapsed_ms : Int64
}

///|
fn HostWorld::HostWorld(ran : Array[String]) -> HostWorld {
  {
    ran,
    bytes: b"",
    digest: None,
    memory: @extension.MemoryCeiling::default(),
    instructions: @extension.InstructionBudget::default(),
    deadline: @extension.CallDeadline::default(),
    total: @extension.TotalCallTime::default(),
    clock_step: 0L,
    clock: Ref(0L),
    bounds: { memory: Enforced, budget: Enforced, interruption: Enforced, },
    asks_engine: false,
    states: [],
    outcomes: [],
    elapsed_ms: 0L,
  }
}

///|
/// The module of a guest of the generated file.
fn guest_module(name : String) -> Bytes raise {
  for entry in guest_modules {
    if entry.0 == name {
      return @base64.decode(entry.1, ignore_whitespace=true) catch {
        _ => fail("the module of the guest \{name} is not Base64")
      }
    }
  }
  fail("no guest has the name \{name}")
}

///|
fn sha256_digest(bytes : Bytes) -> @extension.Sha256Digest raise {
  let hash = @crypto.sha256(bytes)
  @extension.Sha256Digest::of_hash(
    Bytes::makei(hash.length(), index => hash[index]),
  ) catch {
    _ => fail("a SHA-256 hash has 32 bytes")
  }
}

///|
fn HostWorld::limits(self : HostWorld) -> @extension.HostLimits {
  @extension.HostLimits(
    memory=self.memory,
    instructions=self.instructions,
    deadline=self.deadline,
    total=self.total,
  )
}

///|
/// Loads the module with a new host, as one program does for one load.
fn HostWorld::load(self : HostWorld) -> Unit raise {
  let name = @extension.ExtensionName("team-notes") catch {
    _ => fail("valid test extension name")
  }
  let clock : () -> Int64 = if self.clock_step > 0L {
    // Each call reads the clock at its start and at its end, so the two
    // answers of one call are `clock_step` apart.
    let ticks = self.clock
    let step = self.clock_step
    let reads : Ref[Int32] = Ref(0)
    () => {
      let now = ticks.val
      reads.val += 1
      if reads.val % 2 == 1 {
        ticks.val += step
      }
      now
    }
  } else {
    () => @env.now().reinterpret_as_int64()
  }
  let host : &@extension.ExtensionHost = if self.asks_engine {
    @host.ExtismHost(clock~)
  } else {
    @host.ExtismHost(clock~, bounds=self.bounds)
  }
  self.states.push(
    host.load(
      @extension.ExtensionModule(
        name,
        self.bytes,
        digest?=self.digest,
        limits=self.limits(),
      ),
    ),
  )
}

///|
/// The answer of the last load.
fn HostWorld::the_state(self : HostWorld) -> @extension.ExtensionState raise {
  guard self.states.last() is Some(state) else {
    fail("the scenario loaded no extension")
  }
  state
}

///|
/// The call port of the load `number`, where the first load has the number 1.
fn HostWorld::the_port(
  self : HostWorld,
  number : Int32,
) -> &@extension.ExtensionPort raise {
  match self.states.get(number - 1) {
    Some(Loaded(port)) => port
    Some(Unavailable(reason)) =>
      fail("the load \{number} is unavailable: \{reason_text(reason)}")
    None => fail("the scenario has no load \{number}")
  }
}

///|
fn reason_text(reason : @extension.UnavailableReason) -> String {
  match reason {
    NoHost => "no host"
    NoPermit(detail) => "no permit: \{detail}"
    FileRefused(detail) => "file refused: \{detail}"
    DigestDifferent(detail) => "digest different: \{detail}"
    LoadFailed(detail) => "load failed: \{detail}"
  }
}

///|
/// The cause of a call error, as the scenarios name it.
fn cause_text(error : @extension.ExtensionCallError) -> String {
  match error {
    NoExport(_) => "no export"
    Guest(_) => "guest error"
    Denied(_) => "refused capability"
    MemoryLimit(GuestMemory) => "memory limit of the guest"
    MemoryLimit(TransferMemory) => "memory limit of the transfer"
    InstructionLimit => "instruction limit"
    TimeLimit => "time limit"
    Engine(_) => "engine failure"
    Stopped(FailedCalls) => "stop: failed calls"
    Stopped(TotalTime) => "stop: total time"
  }
}

///|
/// The text that a call error has for a person.
fn message_text(error : @extension.ExtensionCallError) -> String {
  match error {
    NoExport(name) => name.as_str()
    Guest(message) | Denied(message) | Engine(message) => message.as_str()
    MemoryLimit(_) | InstructionLimit | TimeLimit | Stopped(_) => ""
  }
}

///|
fn outcome_text(outcome : CallOutcome) -> String {
  match outcome {
    Replied(reply) => "reply: \{reply}"
    Failed(error) => {
      let message = message_text(error)
      if message == "" {
        cause_text(error)
      } else {
        "\{cause_text(error)}: \{message}"
      }
    }
  }
}

///|
/// Calls the export `FUNCTION_v1` through the call port of the load `number`.
fn HostWorld::call(
  self : HostWorld,
  number : Int32,
  function : String,
  request : Bytes,
) -> Unit raise {
  let port = self.the_port(number)
  let export_name = @extension.ExportName(function~, version=1) catch {
    _ => fail("valid test export name: \{function}")
  }
  let started = @env.now()
  let outcome = try port.call(export_name, request) catch {
    error => Failed(error)
  } noraise {
    reply =>
      Replied(@utf8.decode(reply) catch { _ => "a reply that is not UTF-8" })
  }
  self.elapsed_ms = (@env.now() - started).reinterpret_as_int64()
  self.outcomes.push(outcome)
}

///|
fn HostWorld::last_load(self : HostWorld) -> Int32 {
  self.states.length()
}

///|
/// The result of the call `number`, where the first call has the number 1.
fn HostWorld::the_outcome(
  self : HostWorld,
  number : Int32,
) -> CallOutcome raise {
  guard self.outcomes.get(number - 1) is Some(outcome) else {
    fail("the scenario has no call \{number}")
  }
  outcome
}

///|
fn HostWorld::last_outcome(self : HostWorld) -> CallOutcome raise {
  self.the_outcome(self.outcomes.length())
}

///|
fn HostWorld::last_error(
  self : HostWorld,
) -> @extension.ExtensionCallError raise {
  match self.last_outcome() {
    Failed(error) => error
    Replied(reply) => fail("the call gave the reply \{reply}")
  }
}

///|
impl @moonspec.World for HostWorld with fn configure(self, setup) {
  setup.before_test_case(ctx => self.ran.push(ctx.scenario().scenario_name))
  configure_module_steps(self, setup)
  configure_load_steps(self, setup)
  configure_call_steps(self, setup)
  configure_result_steps(self, setup)
}

///|
fn configure_module_steps(world : HostWorld, setup : @moonspec.Setup) -> Unit {
  setup.given1("the guest {string}", (name : String) => {
    world.bytes = guest_module(name)
  })
  setup.given1("a module file with the text {string}", (text : String) => {
    world.bytes = @utf8.encode(text)
  })
  setup.given1("a module of {int} bytes", (count : Int32) => {
    world.bytes = Bytes::make(count, b'\x00')
  })
  setup.given0("the declaration has the digest of the module", () => {
    world.digest = Some(sha256_digest(world.bytes))
  })
  setup.given0("one byte of the module changes", () => {
    let last = world.bytes.length() - 1
    world.bytes = Bytes::makei(world.bytes.length(), index => {
      if index == last {
        world.bytes[index] ^ b'\x01'
      } else {
        world.bytes[index]
      }
    })
  })
  setup.given1("the limit of {int} MiB of memory", (mebibytes : Int32) => {
    world.memory = @extension.MemoryCeiling(mebibytes) catch {
      _ => fail("a memory limit of the scenario is in its range")
    }
  })
  setup.given1("the limit of {int} million instructions", (millions : Int32) => {
    world.instructions = @extension.InstructionBudget(
      millions.to_int64() * 1000000L,
    ) catch {
      _ => fail("an instruction limit of the scenario is in its range")
    }
  })
  setup.given1("the limit of {int} milliseconds for a call", (
    milliseconds : Int32,
  ) => {
    world.deadline = @extension.CallDeadline(milliseconds) catch {
      _ => fail("a time limit of the scenario is in its range")
    }
  })
  setup.given1("the limit of {int} milliseconds for the total time", (
    milliseconds : Int32,
  ) => {
    world.total = @extension.TotalCallTime(milliseconds) catch {
      _ => fail("a total time of the scenario is in its range")
    }
  })
  setup.given1("a clock that counts {int} milliseconds for each call", (
    milliseconds : Int32,
  ) => world.clock_step = milliseconds.to_int64())
  setup.given0("a host that asks the engine for the limits that it enforces", () => {
    world.asks_engine = true
  })
  setup.given0("an engine that does not enforce the limit of instructions", () => {
    world.bounds = {
      memory: Enforced,
      budget: NotEnforced,
      interruption: Enforced,
    }
  })
}

///|
fn configure_load_steps(world : HostWorld, setup : @moonspec.Setup) -> Unit {
  setup.when0("the caller loads the extension", () => world.load())
  setup.then0("the extension is loaded", () => {
    @expect.expect(
      match world.the_state() {
        Loaded(_) => "loaded"
        Unavailable(reason) => reason_text(reason)
      },
    ).to_equal("loaded")
  })
  setup.then1(
    "the extension is unavailable because the load failed, and the reason has {string}",
    (part : String) => {
      let detail = match world.the_state() {
        Unavailable(LoadFailed(detail)) => detail.as_str()
        Unavailable(reason) => fail("the reason is \{reason_text(reason)}")
        Loaded(_) => fail("the extension is loaded")
      }
      @expect.expect((detail, detail.contains(part))).to_equal((detail, true))
    },
  )
  setup.then1("the reason has {string}", (part : String) => {
    let detail = match world.the_state() {
      Unavailable(reason) => reason_text(reason)
      Loaded(_) => fail("the extension is loaded")
    }
    @expect.expect((detail, detail.contains(part))).to_equal((detail, true))
  })
  setup.then0(
    "the extension is unavailable because the digest is different, and the reason has the two digests",
    () => {
      let detail = match world.the_state() {
        Unavailable(DigestDifferent(detail)) => detail
        Unavailable(reason) => fail("the reason is \{reason_text(reason)}")
        Loaded(_) => fail("the extension is loaded")
      }
      guard world.digest is Some(declared) else {
        fail("the scenario has no declared digest")
      }
      let actual = sha256_digest(world.bytes)
      @expect.expect_all(s => {
        s.expect(actual == declared).to_be_false()
        s.expect(detail.contains(declared.as_str())).to_be_true()
        s.expect(detail.contains(actual.as_str())).to_be_true()
      })
    },
  )
  setup.then3(
    "the limits of the declaration are {int} MiB, {int} million instructions and {int} milliseconds",
    (mebibytes : Int32, millions : Int32, milliseconds : Int32) => {
      let limits = world.limits()
      @expect.expect_all(s => {
        s.expect(limits.memory().mebibytes()).to_equal(mebibytes)
        s
        .expect(limits.instructions().instructions())
        .to_equal(millions.to_int64() * 1000000L)
        s.expect(limits.deadline().milliseconds()).to_equal(milliseconds)
      })
    },
  )
}

///|
fn configure_call_steps(world : HostWorld, setup : @moonspec.Setup) -> Unit {
  setup.when1("the caller calls the export {string}", (function : String) => {
    world.call(world.last_load(), function, b"")
  })
  setup.when2(
    "the caller calls the export {string} with the request {string}",
    (function : String, request : String) => {
      world.call(world.last_load(), function, @utf8.encode(request))
    },
  )
  setup.when2("the caller calls the export {string} {int} times", (
    function : String,
    count : Int32,
  ) => {
    for _ in 0..<count {
      world.call(world.last_load(), function, b"")
    }
  })
  setup.when2(
    "the caller calls the export {string} with a request of {int} MiB",
    (function : String, mebibytes : Int32) => {
      world.call(
        world.last_load(),
        function,
        Bytes::make(mebibytes * 1024 * 1024, b'a'),
      )
    },
  )
  setup.when2(
    "the caller asks for the outline of the text {string} with the media type {string}",
    (text : String, media_type : String) => {
      let port = world.the_port(world.last_load())
      let media_type = @view.MediaType(media_type) catch {
        _ => fail("valid test media type")
      }
      // The scenario writes a line end as `|`.
      let text = @text.DocumentText::of_document_text(
        text.replace_all(old="|", new="\n"),
      )
      let outcome = try
        @extension.request_outline(port, media_type, text)
      catch {
        CallFailed(error) => Failed(error)
        ReplyRefused(_) => Replied("the library refused the reply")
      } noraise {
        outline => Replied(outline_text(outline))
      }
      world.outcomes.push(outcome)
    },
  )
}

///|
/// The parts of an outline in one line: the key, the kind and the range of
/// each part.
fn outline_text(outline : @view.Outline) -> String {
  let parts = []
  for part in outline.all_parts() {
    let kind = match part.kind() {
      Section(level~) => "Section \{level}"
      Paragraph => "Paragraph"
      _ => "other"
    }
    let range = match part.selector() {
      TextSpan(range) => "\{range.start()}-\{range.end()}"
      _ => "scheme"
    }
    let title = match part.title() {
      Some(title) => " \"\{title}\""
      None => ""
    }
    parts.push("\{part.key()} \{kind} \{range}\{title}")
  }
  parts.join("; ")
}

///|
fn configure_result_steps(world : HostWorld, setup : @moonspec.Setup) -> Unit {
  setup.then1("the reply is {string}", (reply : String) => {
    @expect.expect(outcome_text(world.last_outcome())).to_equal(
      "reply: \{reply}",
    )
  })
  setup.then2("the reply of the call {int} is {string}", (
    number : Int32,
    reply : String,
  ) => {
    @expect.expect(outcome_text(world.the_outcome(number))).to_equal(
      "reply: \{reply}",
    )
  })
  setup.then1("the reply of each call is {string}", (reply : String) => {
    @expect.expect(world.outcomes.map(outcome_text)).to_equal(
      world.outcomes.map(_ => "reply: \{reply}"),
    )
  })
  setup.then0("the replies of the two calls are equal", () => {
    let first = outcome_text(world.the_outcome(1))
    let second = outcome_text(world.the_outcome(2))
    @expect.expect_all(s => {
      s.expect(world.outcomes.length()).to_equal(2)
      s.expect(first.has_prefix("reply: ")).to_be_true()
      s.expect(second).to_equal(first)
    })
  })
  setup.then1("the reply is not {string}", (reply : String) => {
    @expect.expect(outcome_text(world.last_outcome()) == "reply: \{reply}").to_be_false()
  })
  setup.then1("the call ends with the cause {string}", (cause : String) => {
    @expect.expect(
      match world.last_outcome() {
        Failed(error) => cause_text(error)
        Replied(reply) => "reply: \{reply}"
      },
    ).to_equal(cause)
  })
  setup.then2("the call ends with the cause {string} or {string}", (
    first : String,
    second : String,
  ) => {
    let cause = cause_text(world.last_error())
    @expect.expect((cause, cause == first || cause == second)).to_equal(
      (cause, true),
    )
  })
  setup.then2("the call {int} ends with the cause {string}", (
    number : Int32,
    cause : String,
  ) => {
    @expect.expect(
      match world.the_outcome(number) {
        Failed(error) => cause_text(error)
        Replied(reply) => "reply: \{reply}"
      },
    ).to_equal(cause)
  })
  setup.then3("the calls {int} to {int} end with the cause {string}", (
    first : Int32,
    last : Int32,
    cause : String,
  ) => {
    let causes = []
    let expected = []
    for number in first..<(last + 1) {
      causes.push(
        match world.the_outcome(number) {
          Failed(error) => cause_text(error)
          Replied(reply) => "reply: \{reply}"
        },
      )
      expected.push(cause)
    }
    @expect.expect(causes).to_equal(expected)
  })
  setup.then1("the message of the error is {string}", (message : String) => {
    @expect.expect(message_text(world.last_error())).to_equal(message)
  })
  setup.then1("the message of the error has {string}", (part : String) => {
    let message = message_text(world.last_error())
    @expect.expect((message, message.contains(part))).to_equal((message, true))
  })
  setup.then1("the call ends in less than {int} milliseconds", (
    milliseconds : Int32,
  ) => {
    @expect.expect(
      (world.elapsed_ms, world.elapsed_ms < milliseconds.to_int64()),
    ).to_equal((world.elapsed_ms, true))
  })
  setup.then1("the call port is stopped because of {string}", (reason : String) => {
    let port = world.the_port(world.last_load())
    @expect.expect(
      match port.stop_reason() {
        Some(FailedCalls) => "failed calls"
        Some(TotalTime) => "total time"
        None => "not stopped"
      },
    ).to_equal(reason)
  })
  setup.then0("the call port is not stopped", () => {
    let port = world.the_port(world.last_load())
    @expect.expect(port.stop_reason()).to_equal(None)
  })
}
