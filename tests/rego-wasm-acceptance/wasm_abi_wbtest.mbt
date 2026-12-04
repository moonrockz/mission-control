///|
/// How the last call of the host ended.
priv enum Outcome {
  NoCall
  Context(@abi.Address)
  Text(String)
  Aborted(String)
  HostFailed(String)
}

///|
/// What the host does when the module calls a builtin.
priv enum Answer {
  Json(String)
  Failure(String)
}

///|
/// The error of a host builtin.
priv suberror NoAnswer {
  NoAnswer(String)
}

///|
priv struct AbiWorld {
  mut source : String
  mut entrypoints : Array[String]
  signatures : Array[@policy.HostSignature]
  mut budget : @vm.StepBudget?
  mut largest_pages : Int32
  answers : Array[Answer]
  mut session : @host.Session?
  mut data : @abi.Address
  mut heap : @abi.Address
  values : Map[String, @abi.Address]
  mut context : @abi.Address
  mut outcome : Outcome
  mut status : Int32?
  mut pages : (Int32, Int32)
}

///|
fn AbiWorld::AbiWorld() -> AbiWorld {
  {
    source: "",
    entrypoints: [],
    signatures: [],
    budget: None,
    largest_pages: 512,
    answers: [],
    session: None,
    data: @abi.Address::null(),
    heap: @abi.Address::null(),
    values: {},
    context: @abi.Address::null(),
    outcome: NoCall,
    status: None,
    pages: (0, 0),
  }
}

///|
fn AbiWorld::session(self : AbiWorld) -> @host.Session raise {
  guard self.session is Some(session) else { fail("the module is not loaded") }
  session
}

///|
fn AbiWorld::load(self : AbiWorld) -> Unit raise {
  let definition = @policy.ModuleDefinition(
    sources=[self.source],
    entrypoints=self.entrypoints.map(text => @policy.Entrypoint(text)),
    host_builtins=self.signatures,
    step_budget?=self.budget,
  )
  let session = @host.Session(
    definition,
    memory=@host.TestMemory(largest_pages=self.largest_pages),
    answer=_ => {
      if self.answers.is_empty() {
        return None
      }
      match self.answers.remove(0) {
        Json(text) => Some(text)
        Failure(message) => raise NoAnswer(message)
      }
    },
  )
  self.session = Some(session)
  self.heap = session.heap()
}

///|
fn AbiWorld::value(self : AbiWorld, name : String) -> @abi.Address raise {
  guard self.values.get(name) is Some(address) else { fail("no value \{name}") }
  address
}

///|
fn AbiWorld::entrypoint(self : AbiWorld, name : String) -> Int32 raise {
  guard self.entrypoints.search(name) is Some(id) else {
    fail("no entrypoint \{name}")
  }
  id
}

///|
/// Runs a call that can end with `opa_abort` or with an error of the host.
fn AbiWorld::attempt(
  self : AbiWorld,
  action : () -> Outcome raise,
) -> Unit raise {
  self.outcome = action() catch {
    @host.HostAbort(message) => Aborted(message)
    NoAnswer(message) => HostFailed(message)
    error => raise error
  }
}

///|
/// Loads the input at the heap pointer and evaluates it with a context.
fn AbiWorld::evaluate(
  self : AbiWorld,
  entrypoint : Int32,
  input? : String,
) -> Unit raise {
  let session = self.session()
  session.reset(self.heap)
  self.attempt(() => {
    let input = match input {
      None => @abi.Address::null()
      Some(text) => session.load_json(text)
    }
    let context = session.new_context()
    session.set_context(context, input~, data=self.data, entrypoint~)
    @expect.expect(session.eval(context)).to_equal(0)
    Context(context)
  })
}

///|
fn AbiWorld::abort_text(self : AbiWorld) -> String raise {
  guard self.outcome is Aborted(message) else {
    fail("the module did not abort")
  }
  message
}

///|
/// The address of the context that the last `eval` filled.
fn AbiWorld::result(self : AbiWorld) -> @abi.Address raise {
  match self.outcome {
    Context(context) => self.session().result(context)
    Aborted(message) => fail("the module aborted: \{message}")
    _ => fail("no evaluation with a context")
  }
}

///|
fn check_gone(session : @host.Session, address : @abi.Address) -> Unit raise {
  let message = @host.abort_message(() => session.json(address) |> ignore)
  @expect.expect(message).to_equal(
    Some("opa_json_dump: no value at address \{address}"),
  )
}

///|
impl @moonspec.World for AbiWorld with fn configure(self, setup) {
  self.configure_module(setup)
  self.configure_evaluation(setup)
  self.configure_values(setup)
}

///|
fn AbiWorld::configure_module(self : AbiWorld, setup : @moonspec.Setup) -> Unit {
  setup.given1("the policy of the module:", (doc : @moonspec.DocString) => {
    self.source = doc.content
  })
  setup.given1("the module has the entrypoints {string}", (names : String) => {
    self.entrypoints = words(names)
  })
  setup.given2("the module can call {string} with {int} argument(s)", (
    name : String,
    arity : Int32,
  ) => {
    self.signatures.push(
      @policy.HostSignature(
        @builtins.BuiltinName(name),
        @policy.HostArity(arity),
      ),
    )
  })
  setup.given1("the budget of the module is {int} steps", (steps : Int32) => {
    self.budget = Some(@vm.StepBudget(steps))
  })
  setup.given1("the memory has at most {int} pages", (pages : Int32) => {
    self.largest_pages = pages
  })
  setup.given1("the host answers {string}", (text : String) => {
    self.answers.push(Json(text))
  })
  setup.given1("the host fails with {string}", (message : String) => {
    self.answers.push(Failure(message))
  })
  setup.given0("the module is loaded", () => self.load())
  setup.given1("the data {string}", (text : String) => {
    let session = self.session()
    self.data = session.load_json(text)
    self.heap = session.heap()
  })
  setup.then1("the entrypoint table is {string}", (expected : String) => {
    let session = self.session()
    @expect.expect(session.json(session.entrypoints())).to_equal(expected)
  })
  setup.then1("the builtin table is {string}", (expected : String) => {
    let session = self.session()
    @expect.expect(session.json(session.builtins())).to_equal(expected)
  })
  setup.then1("the module aborts with {string}", (expected : String) => {
    @expect.expect(self.abort_text()).to_equal(expected)
  })
  setup.then1("the module aborts with a message that has {string}", (
    expected : String,
  ) => {
    let message = self.abort_text()
    guard message.contains(expected) else {
      fail("`\{message}` does not have `\{expected}`")
    }
  })
  setup.then1("the evaluation ends with the error of the host {string}", (
    expected : String,
  ) => {
    guard self.outcome is HostFailed(message) else {
      fail("the host did not fail")
    }
    @expect.expect(message).to_equal(expected)
  })
  setup.then3("the host got {int} call(s) of the builtin {int} with {string}", (
    count : Int32,
    id : Int32,
    arg : String,
  ) => {
    @expect.expect(self.session().calls()).to_equal(
      Array::make(count, { id, args: [arg], }),
    )
  })
}

///|
fn AbiWorld::configure_evaluation(
  self : AbiWorld,
  setup : @moonspec.Setup,
) -> Unit {
  setup.when2("the host evaluates {string} with the input {string}", (
    entrypoint : String,
    input : String,
  ) => self.evaluate(self.entrypoint(entrypoint), input~))
  setup.when1("the host evaluates {string} without an input", (
    entrypoint : String,
  ) => self.evaluate(self.entrypoint(entrypoint)))
  setup.when1("the host evaluates the entrypoint {int}", (id : Int32) => {
    self.evaluate(id)
  })
  setup.when3(
    "the host evaluates {string} {int} times with the input {string}",
    (entrypoint : String, times : Int32, input : String) => {
      let session = self.session()
      let id = self.entrypoint(entrypoint)
      let run = () => session.evaluate(id, self.data, self.heap, input~)
      let first = run()
      let pages = session.memory().page_count()
      for _ in 1..<times {
        let next = run()
        guard next == first else { fail("\{next} after \{first}") }
      }
      self.pages = (pages, session.memory().page_count())
      self.outcome = Text(first)
    },
  )
  setup.then1("each result is {string}", (expected : String) => {
    guard self.outcome is Text(text) else { fail("no result") }
    @expect.expect(text).to_equal(expected)
  })
  setup.then0("the memory did not grow", () => {
    @expect.expect(self.pages.1).to_equal(self.pages.0)
  })
  setup.when0("the host makes a context", () => {
    self.context = self.session().new_context()
  })
  setup.then0("the context has no result", () => {
    @expect.expect(self.session().result(self.context)).to_equal(
      @abi.Address::null(),
    )
  })
  setup.when0("the host sets the heap pointer to the address of the context", () => {
    self.session().reset(self.context)
  })
  setup.when1(
    "the host sets the data of the context and the entrypoint {string}",
    (entrypoint : String) => {
      self
      .session()
      .set_context(
        self.context,
        input=@abi.Address::null(),
        data=self.data,
        entrypoint=self.entrypoint(entrypoint),
      )
    },
  )
  setup.when0("the host evaluates the context", () => {
    self.attempt(() => {
      @expect.expect(self.session().eval(self.context)).to_equal(0)
      Context(self.context)
    })
  })
  setup.then1("the JSON result is {string}", (expected : String) => {
    @expect.expect(self.session().json(self.result())).to_equal(expected)
  })
  setup.then1("the Rego result is {string}", (expected : String) => {
    @expect.expect(self.session().rego(self.result())).to_equal(expected)
  })
  setup.when3(
    "the host evaluates {string} with one call, the input {string} and the format {int}",
    (entrypoint : String, input : String, format : Int32) => {
      let id = self.entrypoint(entrypoint)
      self.attempt(() => {
        Text(
          self
          .session()
          .opa_eval(
            id,
            self.data,
            self.heap,
            input=@utf8.encode(input),
            format~,
          ),
        )
      })
    },
  )
  setup.when2(
    "the host evaluates {string} with one call over the value {string}",
    (entrypoint : String, name : String) => {
      let id = self.entrypoint(entrypoint)
      let address = self.value(name)
      self.attempt(() => {
        Text(
          self
          .session()
          .opa_eval(id, self.data, address, input=b"{\"user\": \"alice\"}"),
        )
      })
    },
  )
  setup.when2(
    "the host evaluates {string} with one call and the reserved argument {int}",
    (entrypoint : String, reserved : Int32) => {
      let id = self.entrypoint(entrypoint)
      self.attempt(() => {
        Text(self.session().opa_eval(id, self.data, self.heap, reserved~))
      })
    },
  )
  setup.then1("the text of the call is {string}", (expected : String) => {
    guard self.outcome is Text(text) else { fail("no text") }
    @expect.expect(text).to_equal(expected)
  })
}

///|
fn AbiWorld::configure_values(self : AbiWorld, setup : @moonspec.Setup) -> Unit {
  setup.given2("the value {string} with the name {string}", (
    text : String,
    name : String,
  ) => self.values[name] = self.session().load_value(@utf8.encode(text)))
  setup.then1("the JSON text {string} gives an address", (text : String) => {
    @expect.expect(self.session().load_json(text).is_null()).to_equal(false)
  })
  setup.then1("the JSON text {string} gives 0", (text : String) => {
    @expect.expect(self.session().load_json(text)).to_equal(
      @abi.Address::null(),
    )
  })
  setup.then1("the value text {string} gives 0", (text : String) => {
    @expect.expect(self.session().load_value(@utf8.encode(text))).to_equal(
      @abi.Address::null(),
    )
  })
  setup.then2("the value text {string} has the Rego text {string}", (
    text : String,
    expected : String,
  ) => {
    let session = self.session()
    let address = session.load_value(@utf8.encode(text))
    @expect.expect(session.rego(address)).to_equal(expected)
  })
  setup.then2("the value text {string} has the JSON text {string}", (
    text : String,
    expected : String,
  ) => {
    let session = self.session()
    let address = session.load_value(@utf8.encode(text))
    @expect.expect(session.json(address)).to_equal(expected)
  })
  setup.when0("the host parses a byte that is not UTF-8", () => {
    self.attempt(() => {
      self.session().load_value(b"\xff") |> ignore
      NoCall
    })
  })
  setup.then0("the dumps of the address 0 are 0", () => {
    let session = self.session()
    let null = @abi.Address::null()
    @expect.expect_all(s => {
      s.expect(session.json_dump(null)).to_equal(null)
      s.expect(session.value_dump(null)).to_equal(null)
    })
  })
  setup.then0("a free of the address 0 changes nothing", () => {
    let session = self.session()
    let before = session.heap()
    session.free(@abi.Address::null())
    @expect.expect(session.heap()).to_equal(before)
  })
  setup.when1("the host allocates {int} bytes", (length : Int32) => {
    self.attempt(() => {
      self.session().malloc(length.reinterpret_as_uint()) |> ignore
      NoCall
    })
  })
  setup.then1("the memory has {int} pages", (pages : Int32) => {
    @expect.expect(self.session().memory().page_count()).to_equal(pages)
  })
  setup.when1("the host sets the heap pointer to the value {string}", (
    name : String,
  ) => self.session().reset(self.value(name)))
  setup.when1("the host frees the value {string}", (name : String) => {
    self.session().free(self.value(name))
  })
  setup.then1("the value {string} is gone", (name : String) => {
    check_gone(self.session(), self.value(name))
  })
  setup.then2("the value {string} has the JSON text {string}", (
    name : String,
    expected : String,
  ) => @expect.expect(self.session().json(self.value(name))).to_equal(expected))
  setup.when3("the host adds {string} to {string} at the path {string}", (
    text : String,
    name : String,
    path : String,
  ) => {
    let session = self.session()
    let value = session.load_value(@utf8.encode(text))
    let path = session.load_value(@utf8.encode(path))
    self.status = Some(session.add_path(self.value(name), path, value))
  })
  setup.when3(
    "the host adds the value {string} to {string} at the path {string}",
    (value : String, name : String, path : String) => {
      let session = self.session()
      let path = session.load_value(@utf8.encode(path))
      self.status = Some(
        session.add_path(self.value(name), path, self.value(value)),
      )
    },
  )
  setup.when2("the host removes the path {string} from {string}", (
    path : String,
    name : String,
  ) => {
    let session = self.session()
    let path = session.load_value(@utf8.encode(path))
    self.status = Some(session.remove_path(self.value(name), path))
  })
  setup.then1("the status is {int}", (expected : Int32) => {
    @expect.expect(self.status).to_equal(Some(expected))
  })
}

///|
async test "wasm abi features" {
  @moonspec.run_or_fail(
    () => AbiWorld(),
    @moonspec.RunOptions::RunOptions([
      @moonspec.FeatureSource::File(
        "rego-wasm-acceptance/features/wasm_abi.feature",
      ),
    ]),
  )
  |> ignore
}
