///|
let law_policy : String =
  #|package demo
  #|
  #|echo := input
  #|
  #|known := data.a
  #|
  #|default allow := false
  #|allow if input.a == data.a
  #|
  #|items contains item if some item in input
  #|
  #|by_key[key] := value if some key, value in input
  #|
  #|total := sum([n | some n in input; is_number(n)])
  #|
  #|loop := count([1 | some x in numbers.range(1, 20); x > 3])
  #|
  #|conflict := 1
  #|conflict := input if input != null

///|
let law_paths : Array[String] = [
  "demo", "demo/echo", "demo/echo/a", "demo/known", "demo/allow", "demo/items", "demo/by_key",
  "demo/by_key/key", "demo/total", "demo/loop", "demo/conflict",
]

///|
test "law: a prepared policy gives the result of the engine for the same path" {
  @expect.for_all(count=150, max_size=24, max_shrinks=60, seed=20261201, (
    choices : Choices,
  ) => {
    let chooser = choices.chooser()
    let entrypoint = @policy.Entrypoint(
      law_paths[chooser.below(law_paths.length())],
    )
    let step_budget = @vm.StepBudget(
      if chooser.below(3) == 0 {
        chooser.below(80) + 1
      } else {
        10_000
      },
    )
    let input = if chooser.below(4) == 0 { None } else { Some(chooser.value()) }
    let data = chooser.json_object()
    let prepared = @policy.PreparedPolicy(
      sources=[law_policy],
      entrypoints=[entrypoint],
      step_budget~,
    )
    guard prepared.entrypoint_at(0) is Some(id) else { fail("no ID 0") }
    let expected = try
      @vm.eval_rule(
        @rego.compile_sources([law_policy]),
        entrypoint.path(),
        input~,
        data=Object(data),
        options=@vm.EngineOptions::default().with_step_budget(step_budget),
      )
    catch {
      error => Err("\{error}")
    } noraise {
      value => Ok(value)
    }
    // The second call proves that the first one leaves no state.
    @expect.expect_all(s => {
      for _ in 0..<2 {
        let actual = try prepared.evaluate(id, input?, data~) catch {
          error => Err("\{error}")
        } noraise {
          value => Ok(value)
        }
        s.expect(actual).to_equal(expected)
      }
    })
  })
}

///|
/// A rule with the name `r<index>` that calls the host builtin `h<callee>` with
/// one argument, or no host builtin for `None`.
fn rule_text(index : Int32, shape : Int32, callee : Int32?) -> String {
  let call = match callee {
    Some(callee) => "h\{callee}(input)"
    None => "count(input)"
  }
  match shape {
    0 => "r\{index} := \{call}"
    1 => "r\{index} if not \{call}"
    2 => "r\{index} contains x if some x in \{call}"
    3 => "r\{index} := 1 if { input.x } else := [x | some x in \{call}]"
    4 => "f\{index}(x) := [x, \{call}]"
    _ => "r\{index} := y if y := {k: v | some k, v in \{call}} with input as 1"
  }
}

///|
test "law: the used host builtins are the declared ones that a rule calls" {
  @expect.for_all(count=100, max_size=20, max_shrinks=60, seed=20261202, (
    choices : Choices,
  ) => {
    let chooser = choices.chooser()
    let declared_count = 5
    let called : Set[Int32] = Set([])
    let rules = Array::makei(chooser.below(6) + 1, index => {
      let callee = if chooser.below(3) == 0 {
        None
      } else {
        Some(chooser.below(declared_count))
      }
      if callee is Some(callee) {
        called.insert(callee)
      }
      rule_text(index, chooser.below(6), callee)
    })
    let host_builtins = Array::makei(declared_count, index => {
      @policy.HostBuiltin(
        @policy.HostSignature(
          @builtins.BuiltinName("h\{index}"),
          @policy.HostArity(1),
        ),
        _ => None,
      )
    })
    let source = "package demo\n\{rules.join("\n")}\n"
    let prepared = @policy.PreparedPolicy(
      sources=[source],
      entrypoints=[@policy.Entrypoint("demo")],
      host_builtins~,
    )
    let expected = called.iter().collect()
    expected.sort()
    @expect.expect(
      prepared
      .host_builtins()
      .iter()
      .map(signature => signature.name().to_string())
      .collect(),
    ).to_equal(expected.map(index => "h\{index}"))
  })
}
