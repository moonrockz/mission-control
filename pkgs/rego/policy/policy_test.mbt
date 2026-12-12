///|
fn host(
  name : String,
  arity : Int32,
  call : (ReadOnlyArray[@value.Value]) -> @value.Value? raise,
) -> @policy.HostBuiltin raise {
  @policy.HostBuiltin(
    @policy.HostSignature(@builtins.BuiltinName(name), @policy.HostArity(arity)),
    call,
  )
}

///|
/// A host builtin for a policy that is not evaluated.
fn declared(name : String, arity : Int32) -> @policy.HostBuiltin raise {
  host(name, arity, _ => None)
}

///|
fn prepare(
  source : String,
  entrypoints : Array[String],
  hosts~ : Array[@policy.HostBuiltin] = [],
) -> @policy.PreparedPolicy raise {
  @policy.PreparedPolicy(
    sources=[source],
    entrypoints=entrypoints.map(text => @policy.Entrypoint(text)),
    host_builtins=hosts,
  )
}

///|
/// The text of the error of an action, or the text `no error`.
fn error_of(action : () -> Unit raise) -> String {
  try {
    action()
    "no error"
  } catch {
    error => "\{error}"
  }
}

///|
test "an entrypoint has one path part or more and no empty part" {
  for text in ["demo", "demo/allow", "demo/a.b/é"] {
    assert_eq(@policy.Entrypoint(text).to_string(), text)
  }
  for text in ["", "/", "/demo", "demo/", "demo//allow"] {
    assert_eq(
      error_of(() => @policy.Entrypoint(text) |> ignore),
      "entrypoint `\{text}` has an empty path part",
    )
  }
  assert_eq(@policy.Entrypoint("demo/allow").path(), ["demo", "allow"])
}

///|
test "a host builtin has 0 to 4 arguments" {
  for count in [0, 4] {
    assert_eq(@policy.HostArity(count).to_int(), count)
  }
  for count in [-1, 5] {
    assert_eq(
      error_of(() => @policy.HostArity(count) |> ignore),
      "a host builtin has 0 to 4 arguments, and not \{count}",
    )
  }
}

///|
test "entrypoint numbers outside the list have no ID" {
  let policy = prepare("package demo\na := 1\nb := 2", [
    "demo/b", "demo/a", "demo/b",
  ])
  assert_eq(policy.entrypoints(), [
    @policy.Entrypoint("demo/b"),
    @policy.Entrypoint("demo/a"),
  ])
  assert_eq([-1, 0, 1, 2].map(n => policy.entrypoint_at(n) is Some(_)), [
    false, true, true, false,
  ])
  assert_eq(
    policy.entrypoint_id(@policy.Entrypoint("demo/a")).map(id => id.to_int()),
    Some(1),
  )
  assert_true(policy.entrypoint_id(@policy.Entrypoint("demo")) is None)
}

///|
test "the rule tree decides which paths are entrypoints" {
  let source =
    #|package demo.deep
    #|value := {"a": {"b": 1}}
    #|items contains 1
    #|object.fixed := 1
    #|object[key] := 2 if some key in input.keys
    #|f(x) := x
  for
    entrypoint in [
      "demo", "demo/deep", "demo/deep/value", "demo/deep/value/a/b", "demo/deep/items",
      "demo/deep/items/1", "demo/deep/object", "demo/deep/object/fixed", "demo/deep/object/other",
    ] {
    assert_eq(
      error_of(() => prepare(source, [entrypoint]) |> ignore),
      "no error",
    )
  }
  for
    entrypoint in [
      "other", "demo/missing", "demo/deep/missing", "demo/deep/f/x",
    ] {
    assert_eq(
      error_of(() => prepare(source, [entrypoint]) |> ignore),
      "entrypoint `\{entrypoint}` refers to no rule or package",
    )
  }
  assert_eq(
    error_of(() => prepare(source, ["demo/deep/f"]) |> ignore),
    "entrypoint `demo/deep/f` is a function",
  )
  assert_eq(
    error_of(() => prepare(source, []) |> ignore),
    "a prepared policy needs one entrypoint or more",
  )
}

///|
test "the error of a source names the source" {
  let sources = ["package a\nx := 1", "package b\nx := "]
  try
    @policy.PreparedPolicy(sources~, entrypoints=[@policy.Entrypoint("a/x")])
  catch {
    @policy.PrepareError::InvalidSource(index~, ..) => assert_eq(index, 1)
    error => fail("unexpected error: \{error}")
  } noraise {
    _ => fail("no error")
  }
}

///|
test "host builtins that the engine cannot call are errors" {
  let source = "package demo\na := 1"
  let cases = [
    (
      [declared("net.lookup", 1), declared("net.lookup", 2)],
      "host builtin `net.lookup` is declared two times",
    ),
    (
      [declared("time.now_ns", 1)],
      "host builtin `time.now_ns` has another number of arguments (1) than the standard builtin (0)",
    ),
    ([declared("walk", 1)], "a host builtin cannot replace `walk`"),
  ]
  for item in cases {
    assert_eq(
      error_of(() => prepare(source, ["demo/a"], hosts=item.0) |> ignore),
      item.1,
    )
  }
}

///|
fn used_names(policy : @policy.PreparedPolicy) -> Array[String] {
  policy
  .host_builtins()
  .iter()
  .map(signature => signature.name().to_string())
  .collect()
}

///|
test "the used host builtins include each place of a plan that has a call" {
  let rules = [
    ("value of a rule", "r := h(1)"),
    ("body", "r if h(1)"),
    ("value of a rule with a default", "default r := 0\nr := h(1) if input.x"),
    ("default value", "default r := [x | some x in h(1)]"),
    ("else value", "r := 1 if { input.x } else := h(1)"),
    ("else body", "r := 1 if { input.x } else := 2 if { h(1) }"),
    ("negation", "r if not h(1)"),
    ("array comprehension", "r := [x | some x in h(1)]"),
    ("set comprehension", "r := {x | some x in h(1)}"),
    ("object comprehension", "r := {x: 1 | some x in h(1)}"),
    ("every", "r if every x in [1] { h(x) }"),
    ("set rule", "r contains h(1)"),
    ("object rule", "r[k] := h(k) if some k in [\"a\"]"),
    (
      "fixed key of an object rule", "r.a := h(1)\nr[k] := 1 if some k in [\"b\"]",
    ),
    ("function", "f(x) := h(x)\nr := f(1)"),
    ("argument of a call", "r := count(h(1))"),
    ("body below with", "r if h(1) with input as 1"),
    ("value of with", "r if input.x with input as h(1)"),
    ("replacement with with", "r := x if x := count([1]) with count as h"),
    ("template string", "r := $\"a {h(1)}\""),
  ]
  for rule in rules {
    let policy = prepare("package demo\n\{rule.1}", ["demo/r"], hosts=[
      declared("unused", 1),
      declared("h", 1),
    ])
    assert_eq(used_names(policy), ["h"], msg=rule.0)
  }
}

///|
test "a builtin that is only the target of with is not used" {
  let policy = prepare("package demo\nr if true with h as 2", ["demo/r"], hosts=[
    declared("h", 1),
  ])
  assert_eq(used_names(policy), [])
}

///|
test "an ID of a policy with more entrypoints is an error" {
  let small = prepare("package demo\na := 1", ["demo/a"])
  let large = prepare("package demo\na := 1\nb := 2", ["demo/a", "demo/b"])
  guard large.entrypoint_at(1) is Some(id) else { fail("no entrypoint 1") }
  assert_eq(
    error_of(() => small.evaluate(id) |> ignore),
    "the policy has no entrypoint 1",
  )
}

///|
test "a host builtin gets its arguments, and an error makes the call undefined" {
  let policy = prepare(
    "package demo\na := h(1, \"x\")\nb := fails(1)",
    ["demo/a", "demo/b"],
    hosts=[
      host("h", 2, args => Some(@value.Value::array(args.iter().collect()))),
      host("fails", 1, _ => fail("no connection")),
    ],
  )
  let results = [0, 1].map(number => {
    guard policy.entrypoint_at(number) is Some(id) else { fail("no ID") }
    policy.evaluate(id)
  })
  assert_eq(results, [Some(@value.Value::from_json_string("[1, \"x\"]")), None])
}

///|
test "a module gets the time and the random values from its host" {
  let definition = @policy.ModuleDefinition(
    sources=["package demo\nr := [time.now_ns(), h(1)]"],
    entrypoints=[@policy.Entrypoint("demo/r")],
    host_builtins=[declared("h", 1).signature()],
  )
  let policy = definition.prepare(signature => {
    _ => Some(String(signature.name().to_string()))
  })
  guard policy.entrypoint_at(0) is Some(id) else { fail("no entrypoint") }
  assert_eq(
    definition
    .host_builtins()
    .iter()
    .map(signature => "\{signature.name()}/\{signature.arity().to_int()}")
    .collect(),
    ["h/1", "rand.intn/2", "time.now_ns/0", "uuid.rfc4122/1"],
  )
  assert_eq(used_names(policy), ["h", "time.now_ns"])
  assert_eq(
    policy.evaluate(id),
    Some(@value.Value::from_json_string("[\"time.now_ns\", \"h\"]")),
  )
  assert_eq(policy.step_budget().limit(), 10_000_000)
}

///|
test "a module definition keeps the number of arguments of the caller" {
  let definition = @policy.ModuleDefinition(
    sources=["package demo\nr := 1"],
    entrypoints=[@policy.Entrypoint("demo/r")],
    host_builtins=[declared("time.now_ns", 1).signature()],
  )
  assert_eq(
    error_of(() => definition.prepare(_ => _ => None) |> ignore),
    "host builtin `time.now_ns` has another number of arguments (1) than the standard builtin (0)",
  )
}

///|
test "strict_builtin_errors raises BuiltinFailure instead of undefined" {
  let src =
    #|package demo
    #|deny contains "bad" if {
    #|  glob.match("[unclosed", null, "abc")
    #|}
  let ep = @policy.Entrypoint("demo/deny")
  let soft = @policy.PreparedPolicy(sources=[src], entrypoints=[ep])
  assert_false(soft.strict_builtin_errors())
  guard soft.entrypoint_id(ep) is Some(soft_id) else { fail("no soft ID") }
  assert_eq(soft.evaluate(soft_id), Some(@value.Value::set([])))

  let strict = @policy.PreparedPolicy(
    sources=[src],
    entrypoints=[ep],
    strict_builtin_errors=true,
  )
  assert_true(strict.strict_builtin_errors())
  guard strict.entrypoint_id(ep) is Some(strict_id) else {
    fail("no strict ID")
  }
  try strict.evaluate(strict_id) |> ignore catch {
    @policy.EvaluateError::EvaluationFailed(
      @vm.EvalError::BuiltinFailure(name="glob.match", ..),
    ) => ()
    err => fail("expected BuiltinFailure(glob.match), got: \{err}")
  } noraise {
    _ => fail("expected BuiltinFailure under strict_builtin_errors=true")
  }
}

///|
test "evaluate_counted reports consumed steps and honors per-call step_budget" {
  let src =
    #|package demo
    #|allow if {
    #|  input.x == 1
    #|}
  let ep = @policy.Entrypoint("demo/allow")
  let policy = @policy.PreparedPolicy(
    sources=[src],
    entrypoints=[ep],
    strict_builtin_errors=true,
  )
  guard policy.entrypoint_id(ep) is Some(id) else { fail("no ID") }
  let input = @value.Value::from_json_string("{\"x\": 1}")
  let (res, steps) = policy.evaluate_counted(id, input~)
  assert_eq(res, Ok(Some(@value.Value::Bool(true))))
  assert_true(steps > 0)

  let tiny = @vm.StepBudget(1)
  let (exhausted, used) = policy.evaluate_counted(id, input~, step_budget=tiny)
  match exhausted {
    Err(
      @policy.EvaluateError::EvaluationFailed(
        @vm.EvalError::BudgetExceeded(limit=1),
      ),
    ) => assert_true(used >= 1)
    _ => fail("expected BudgetExceeded(1)")
  }
}
