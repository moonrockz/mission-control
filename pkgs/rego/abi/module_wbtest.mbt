///|
/// A host that has no builtins.
priv struct TestHost {}

///|
suberror HostError {
  HostError
}

///|
impl Host for TestHost with fn abort(_, _) {
  raise HostError
}

///|
impl Host for TestHost with fn call_builtin(_, id~, _) {
  ignore(id)
  raise HostError
}

///|
fn policy_module() -> PolicyModule[TestMemory, TestHost] raise {
  PolicyModule(
    memory=TestMemory(2, 2),
    host=TestHost::{ },
    heap_base=Address(1024),
    definition=@policy.ModuleDefinition(
      sources=["package demo\nallow := true\n"],
      entrypoints=[@policy.Entrypoint("demo/allow")],
    ),
  )
}

///|
/// The abort message of a call, or "no abort".
fn abort_of(
  policy : PolicyModule[TestMemory, TestHost],
  action : () -> Unit raise,
) -> String raise {
  try action() catch {
    HostError => {
      let bytes = policy.arena.memory.bytes
      let text = StringBuilder()
      let mut index = message_start.reinterpret_as_int()
      while bytes[index] != 0 {
        text.write_char(bytes[index].to_char())
        index += 1
      }
      text.to_string()
    }
    error => raise error
  } noraise {
    _ => "no abort"
  }
}

///|
fn put(
  policy : PolicyModule[TestMemory, TestHost],
  text : String,
) -> Address raise {
  policy.arena.put(@value.Value::from_json_string(text))
}

///|
test "the message for data without a value has the function that the host called" {
  let policy = policy_module()
  let data = put(policy, "{}")
  let context = policy.eval_ctx_new()
  policy.eval_ctx_set_data(context, data)
  policy.free(data)
  assert_eq(
    abort_of(policy, () => policy.eval(context) |> ignore),
    "eval: no value at address \{data}",
  )
  let call = () => {
    policy.opa_eval(
      reserved=0,
      entrypoint=0,
      data~,
      input=context,
      input_length=0,
      heap_pointer=policy.heap_ptr_get(),
      format=Json,
    )
    |> ignore
  }
  assert_eq(abort_of(policy, call), "opa_eval: no value at address \{data}")
}

///|
test "a wrong path gives 3 before the document is used, and no document gives 2" {
  let policy = policy_module()
  let null = Address::null()
  let (empty, path, value) = (
    put(policy, "[]"),
    put(policy, "[\"a\"]"),
    put(policy, "1"),
  )
  assert_eq(policy.value_add_path(null, empty, value), WrongPath)
  assert_eq(policy.value_remove_path(null, empty), WrongPath)
  assert_eq(policy.value_add_path(null, path, value), WrongType)
  assert_eq(policy.value_remove_path(null, path), WrongType)
}

///|
test "a context is completely in the memory" {
  let policy = policy_module()
  // Two pages have 131,072 bytes.
  policy.eval_ctx_set_entrypoint(Address(131056), 0)
  for offset in [131057U, 0xFFFF_FFF8, 0xFFFF_FFFC, 0xFFFF_FFFF] {
    let context = Address(offset)
    let calls : Array[(String, () -> Unit raise)] = [
      (
        "opa_eval_ctx_set_input",
        () => policy.eval_ctx_set_input(context, context),
      ),
      (
        "opa_eval_ctx_set_data",
        () => policy.eval_ctx_set_data(context, context),
      ),
      (
        "opa_eval_ctx_set_entrypoint",
        () => policy.eval_ctx_set_entrypoint(context, 1),
      ),
      (
        "opa_eval_ctx_get_result",
        () => policy.eval_ctx_get_result(context) |> ignore,
      ),
      ("eval", () => policy.eval(context) |> ignore),
    ]
    for call in calls {
      assert_eq(
        abort_of(policy, call.1),
        "\{call.0}: 16 bytes at address \{context} are not in the memory",
      )
    }
  }
}

///|
/// A memory of 4 GiB that has no bytes. Each read is an error of the test.
priv struct LargeMemory {}

///|
impl LinearMemory for LargeMemory with fn read(_, _, length) {
  abort("a read of \{length} bytes")
}

///|
impl LinearMemory for LargeMemory with fn write(_, _, _) {
  ()
}

///|
impl LinearMemory for LargeMemory with fn pages(_) {
  65536
}

///|
impl LinearMemory for LargeMemory with fn grow(_, _) {
  false
}

///|
test "a text with 2 GiB or more is an error and not an empty text" {
  let arena = Arena(LargeMemory::{ }, Address(1024))
  for length in [0x8000_0000U, 0xFFFF_0000] {
    assert_eq(
      fault_of(() => arena.read_text("f", Address(1024), length) |> ignore),
      Some(TextTooLong(function="f", length~)),
    )
  }
}
