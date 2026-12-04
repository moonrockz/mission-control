///|
/// What a scenario knows about the last evaluation.
priv enum Evaluation {
  NotEvaluated
  Evaluated(@value.Value?)
}

///|
priv struct PreparedWorld {
  mut source : String
  hosts : Array[@policy.HostBuiltin]
  mut data : @value.RegoObject
  mut prepared : Result[@policy.PreparedPolicy, Error]?
  mut evaluation : Evaluation
}

///|
fn PreparedWorld::PreparedWorld() -> PreparedWorld {
  {
    source: "",
    hosts: [],
    data: @value.RegoObject::empty(),
    prepared: None,
    evaluation: NotEvaluated,
  }
}

///|
fn words(text : String) -> Array[String] {
  text
  .split(" ")
  .filter(word => !word.is_empty())
  .map(word => word.to_owned())
  .collect()
}

///|
fn PreparedWorld::add_host(
  self : PreparedWorld,
  name : String,
  arity : Int32,
  result : @value.Value?,
) -> Unit raise {
  self.hosts.push(
    @policy.HostBuiltin(
      @policy.HostSignature(
        @builtins.BuiltinName(name),
        @policy.HostArity(arity),
      ),
      _ => result,
    ),
  )
}

///|
fn PreparedWorld::policy(self : PreparedWorld) -> @policy.PreparedPolicy raise {
  match self.prepared {
    None => fail("the policy is not prepared")
    Some(Err(error)) => fail("the preparation failed: \{error}")
    Some(Ok(policy)) => policy
  }
}

///|
fn PreparedWorld::failure(self : PreparedWorld) -> String raise {
  guard self.prepared is Some(Err(error)) else {
    fail("the preparation did not fail")
  }
  "\{error}"
}

///|
fn evaluate_entrypoint(
  policy : @policy.PreparedPolicy,
  entrypoint : String,
  input? : @value.Value,
  data~ : @value.RegoObject = @value.RegoObject::empty(),
) -> @value.Value? raise {
  guard policy.entrypoint_id(@policy.Entrypoint(entrypoint)) is Some(id) else {
    fail("no entrypoint \{entrypoint}")
  }
  policy.evaluate(id, input?, data~)
}

///|
fn PreparedWorld::with_budget(
  self : PreparedWorld,
  entrypoint : String,
  budget : Int32,
) -> @policy.PreparedPolicy raise {
  @policy.PreparedPolicy(
    sources=[self.source],
    entrypoints=[@policy.Entrypoint(entrypoint)],
    step_budget=@vm.StepBudget(budget),
  )
}

///|
fn is_exhausted(
  policy : @policy.PreparedPolicy,
  entrypoint : String,
) -> Bool raise {
  try evaluate_entrypoint(policy, entrypoint) catch {
    @policy.EvaluateError::EvaluationFailed(@vm.BudgetExceeded(..)) => true
    error => raise error
  } noraise {
    _ => false
  }
}

///|
/// The smallest budget that is sufficient for one evaluation.
fn PreparedWorld::steps_of(
  self : PreparedWorld,
  entrypoint : String,
) -> Int32 raise {
  for budget in 1..<10_000 {
    if !is_exhausted(self.with_budget(entrypoint, budget), entrypoint) {
      return budget
    }
  }
  fail("the evaluation needs too many steps")
}

///|
impl @moonspec.World for PreparedWorld with fn configure(self, setup) {
  setup.given1("the Rego policy:", (doc : @moonspec.DocString) => {
    self.source = doc.content
  })
  setup.given1("the data document:", (doc : @moonspec.DocString) => {
    guard @value.Value::from_json_string(doc.content) is Object(data) else {
      fail("the data document is not an object")
    }
    self.data = data
  })
  setup.given2("the host builtin {string} with {int} argument(s)", (
    name : String,
    arity : Int32,
  ) => self.add_host(name, arity, None))
  setup.given3(
    "the host builtin {string} with {int} argument(s) that returns {string}",
    (name : String, arity : Int32, result : String) => {
      self.add_host(name, arity, Some(@value.Value::from_json_string(result)))
    },
  )
  setup.when1("the policy is prepared with the entrypoints {string}", (
    entrypoints : String,
  ) => {
    let entrypoints = words(entrypoints).map(text => @policy.Entrypoint(text))
    self.prepared = Some(
      try
        @policy.PreparedPolicy(
          sources=[self.source],
          entrypoints~,
          host_builtins=self.hosts,
        )
      catch {
        error => Err(error)
      } noraise {
        policy => Ok(policy)
      },
    )
  })
  setup.when2("the entrypoint {string} is evaluated with the input:", (
    entrypoint : String,
    doc : @moonspec.DocString,
  ) => {
    self.evaluation = Evaluated(
      evaluate_entrypoint(
        self.policy(),
        entrypoint,
        input=@value.Value::from_json_string(doc.content),
        data=self.data,
      ),
    )
  })
  setup.when1("the entrypoint {string} is evaluated without an input", (
    entrypoint : String,
  ) => {
    self.evaluation = Evaluated(
      evaluate_entrypoint(self.policy(), entrypoint, data=self.data),
    )
  })
  setup.then1("the entrypoints are {string}", (expected : String) => {
    let policy = self.policy()
    let expected = words(expected)
    @expect.expect_all(s => {
      s.expect(policy.entrypoints().length()).to_equal(expected.length())
      for number, text in expected {
        s
        .expect(
          policy.entrypoint_id(@policy.Entrypoint(text)).map(id => id.to_int()),
        )
        .to_equal(Some(number))
      }
      s.expect(policy.entrypoint_at(expected.length()) is None).to_equal(true)
    })
  })
  setup.then1("the used host builtins are {string}", (expected : String) => {
    let names = self
      .policy()
      .host_builtins()
      .iter()
      .map(signature => signature.name().to_string())
      .collect()
    @expect.expect(names).to_equal(words(expected))
  })
  setup.then1("the preparation fails with {string}", (expected : String) => {
    @expect.expect(self.failure()).to_equal(expected)
  })
  setup.then1("the preparation fails with a message that has {string}", (
    expected : String,
  ) => {
    let message = self.failure()
    guard message.contains(expected) else {
      fail("`\{message}` does not have `\{expected}`")
    }
  })
  setup.then1("a host builtin with {int} arguments is possible", (arity : Int32) => {
    self.add_host("net.lookup", arity, None)
  })
  setup.then2("a host builtin with {int} arguments fails with {string}", (
    arity : Int32,
    expected : String,
  ) => {
    let message = try self.add_host("net.lookup", arity, None) catch {
      error => "\{error}"
    } noraise {
      _ => "no error"
    }
    @expect.expect(message).to_equal(expected)
  })
  setup.then1("the value is:", (doc : @moonspec.DocString) => {
    guard self.evaluation is Evaluated(value) else { fail("not evaluated") }
    @expect.expect(value).to_equal(
      Some(@value.Value::from_json_string(doc.content)),
    )
  })
  setup.then0("the value is undefined", () => {
    guard self.evaluation is Evaluated(value) else { fail("not evaluated") }
    @expect.expect(value).to_equal(None)
  })
  setup.then1(
    "two evaluations of {string} succeed with a budget for one evaluation",
    (entrypoint : String) => {
      let policy = self.with_budget(entrypoint, self.steps_of(entrypoint))
      @expect.expect_all(s => {
        for _ in 0..<2 {
          s.expect(is_exhausted(policy, entrypoint)).to_equal(false)
        }
      })
    },
  )
  setup.then1(
    "an evaluation of {string} with a smaller budget fails with the error for an exhausted budget",
    (entrypoint : String) => {
      let policy = self.with_budget(entrypoint, self.steps_of(entrypoint) - 1)
      @expect.expect(is_exhausted(policy, entrypoint)).to_equal(true)
    },
  )
}

///|
async test "prepared policy features" {
  @moonspec.run_or_fail(
    () => PreparedWorld(),
    @moonspec.RunOptions::RunOptions([
      @moonspec.FeatureSource::File(
        "rego-wasm-acceptance/features/prepared_policy.feature",
      ),
    ]),
  )
  |> ignore
}
