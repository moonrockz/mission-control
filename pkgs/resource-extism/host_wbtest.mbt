// The maps from an error of the host library to the contract. They need no engine.

///|
test "a limit in the start of the guest runtime is the limit of the call" {
  let export_name = @extension.ExportName::outline()
  let time = call_failure(export_name, Initialization(Interrupted))
  let instructions = call_failure(export_name, Initialization(BudgetExhausted))
  let memory = call_failure(export_name, Initialization(MemoryLimit))
  @expect.expect_all(s => {
    s.expect(time.error).to_equal(TimeLimit)
    s.expect(instructions.error).to_equal(InstructionLimit)
    s.expect(memory.error).to_equal(MemoryLimit(GuestMemory))
    // The instance did not start, so the next call gets a new one.
    s.expect(time.instance_usable).to_equal(false)
    s.expect(instructions.instance_usable).to_equal(false)
    s.expect(memory.instance_usable).to_equal(false)
  })
}

///|
test "a trap in the start of the guest runtime is a failure of the engine" {
  let failure = call_failure(
    @extension.ExportName::outline(),
    Initialization(Trap(Unreachable)),
  )
  guard failure.error is Engine(message) else {
    fail("a trap in the start is not a failure of the engine")
  }
  @expect.expect_all(s => {
    s
    .expect(message.as_str())
    .to_equal(
      "the start of the module failed: the guest stopped itself (unreachable)",
    )
    s.expect(failure.instance_usable).to_equal(false)
  })
}

///|
test "an error of the guest and a missing export keep the instance" {
  let export_name = @extension.ExportName::outline()
  let guest = call_failure(export_name, Plugin(1, "line 3: no heading"))
  let absent = call_failure(export_name, UnknownExport("outline_v1"))
  let absent_in_engine = call_failure(
    export_name,
    Engine(UnknownExport("outline_v1")),
  )
  @expect.expect_all(s => {
    s
    .expect(guest.error)
    .to_equal(Guest(@extension.GuestMessage("line 3: no heading")))
    s.expect(guest.instance_usable).to_equal(true)
    s.expect(absent.error).to_equal(NoExport(export_name))
    s.expect(absent.instance_usable).to_equal(true)
    s.expect(absent_in_engine.error).to_equal(NoExport(export_name))
    s.expect(absent_in_engine.instance_usable).to_equal(true)
  })
}

///|
test "a limit of a call ends the instance" {
  let export_name = @extension.ExportName::outline()
  let cases : Array[(@extism.CallError, @extension.ExtensionCallError)] = [
    (MemoryLimit(PluginMemory), MemoryLimit(GuestMemory)),
    (MemoryLimit(KernelMemory), MemoryLimit(TransferMemory)),
    (Engine(MemoryLimit), MemoryLimit(GuestMemory)),
    (Engine(BudgetExhausted), InstructionLimit),
    (Engine(Interrupted), TimeLimit),
  ]
  for pair in cases {
    let failure = call_failure(export_name, pair.0)
    @expect.expect_all(s => {
      s.expect(failure.error).to_equal(pair.1)
      s.expect(failure.instance_usable).to_equal(false)
    })
  }
}

///|
test "the reason of an import that the host does not link" {
  @expect.expect_all(s => {
    s
    .expect(load_failure_text(UnlinkedImport("env", "launch")))
    .to_equal(
      "the module imports the function launch of the module env, and the host does not give that function",
    )
    // The library gives the import and the detail, and not a module and a name.
    s
    .expect(
      load_failure_text(
        WrongSignature(
          "extism:host/env.config_get", "the library links it as (i64) -> i64",
        ),
      ),
    )
    .to_equal(
      "the module imports extism:host/env.config_get with a different signature: the library links it as (i64) -> i64",
    )
  })
}

///|
test "the first limit that the engine does not enforce" {
  @expect.expect_all(s => {
    s
    .expect(
      unenforced_limit({
        memory: Enforced,
        budget: Enforced,
        interruption: Enforced,
      }),
    )
    .to_equal(None)
    s
    .expect(
      unenforced_limit({
        memory: NotEnforced,
        budget: NotEnforced,
        interruption: NotEnforced,
      }),
    )
    .to_equal(Some("memory"))
    s
    .expect(
      unenforced_limit({
        memory: Enforced,
        budget: NotEnforced,
        interruption: NotEnforced,
      }),
    )
    .to_equal(Some("instructions"))
    s
    .expect(
      unenforced_limit({
        memory: Enforced,
        budget: Enforced,
        interruption: NotEnforced,
      }),
    )
    .to_equal(Some("time"))
  })
}

///|
test "a host loads no module when the engine does not enforce a limit" {
  let name = @extension.ExtensionName("team-notes")
  let host = ExtismHost(bounds={
    memory: NotEnforced,
    budget: Enforced,
    interruption: Enforced,
  })
  guard (host : &@extension.ExtensionHost).load(
      @extension.ExtensionModule(name, b"\x00asm"),
    )
    is Unavailable(LoadFailed(message)) else {
    fail("a module loads in an engine that does not enforce the memory limit")
  }
  @expect.expect(message.as_str()).to_equal(
    "the engine does not enforce the limit of memory",
  )
}
