// The modules of the example extension `release-notes`, one for each
// language of a guest kit. The suite loads each module through the host of
// the native release form with the default limits, calls each case, and reads
// each reply with the reader of Mission Control.

///|
/// The variable with the folder of the built modules.
let modules_variable : String = "MISSION_CONTROL_TEST_EXTENSION_KITS"

///|
/// The start of the file name of a module. The rest is the language.
let module_prefix : String = "release-notes-"

///|
/// The file of the module that uses only the outline function of the
/// TypeScript kit. Its source is `guests/outline-only`.
let outline_only_module : String = "outline-only-typescript.wasm"

///|
/// The result of one call.
priv enum Outcome {
  Replied(Bytes)
  Failed(@extension.ExtensionCallError)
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
/// A result as one text, for the comparison of two orders and for a message.
fn Outcome::text(self : Outcome) -> String {
  match self {
    Replied(reply) =>
      @utf8.decode(reply) catch {
        _ => "a reply that is not UTF-8"
      }
    Failed(Guest(message)) => "guest error: \{message.as_str()}"
    Failed(error) => cause_text(error)
  }
}

///|
/// A module of the suite: an example module of a language, or a guest of the
/// host tests.
priv struct Module {
  name : String
  bytes : Bytes
}

///|
/// The folder of the modules that the task built.
fn modules_folder() -> String raise {
  match @env.get_env_var(modules_variable) {
    Some(folder) if !folder.is_empty() => folder
    _ =>
      fail(
        "\{modules_variable} is not set. Run this suite with 'mise run test:extension-kits'.",
      )
  }
}

///|
/// The example modules of the folder that the task built, in the order of
/// their names.
fn example_modules() -> Array[Module] raise {
  let folder = modules_folder()
  let files = @fs.read_dir(folder).iter().collect()
  files.sort()
  let modules = []
  for file in files {
    guard file.has_prefix(module_prefix) && file.has_suffix(".wasm") else {
      continue
    }
    modules.push({
      name: file[module_prefix.length():file.length() - 5].to_owned(),
      bytes: @fs.read_file_to_bytes("\{folder}/\{file}"),
    })
  }
  guard !modules.is_empty() else {
    fail("\{folder} has no module \{module_prefix}<language>.wasm")
  }
  modules
}

///|
/// A guest of the extension host tests.
fn host_test_guest(name : String) -> Module raise {
  for entry in @guests.guest_modules {
    if entry.0 == name {
      let bytes = @base64.decode(entry.1, ignore_whitespace=true) catch {
        _ => fail("the module of the guest \{name} is not Base64")
      }
      return { name, bytes, }
    }
  }
  fail("no guest has the name \{name}")
}

///|
/// A new instance of the module, with the default limits of an extension.
fn Module::load(self : Module) -> &@extension.ExtensionPort raise {
  let name = @extension.ExtensionName("release-notes") catch {
    _ => fail("valid test extension name")
  }
  let host : &@extension.ExtensionHost = @host.ExtismHost()
  match host.load(@extension.ExtensionModule(name, self.bytes)) {
    Loaded(port) => port
    Unavailable(reason) =>
      fail("the module \{self.name} does not load: \{reason.describe()}")
  }
}

///|
/// Calls the cases in this order through one instance of the module. Gives
/// the result of each case with the name of the case.
fn Module::call_each(
  self : Module,
  cases : ArrayView[Case],
) -> Array[(String, Outcome)] raise {
  let port = self.load()
  let outcomes = []
  for item in cases {
    let export_name = @extension.ExportName(function=item.function, version=1) catch {
      _ => fail("\{item.name}: valid export name")
    }
    let request = @utf8.encode(item.request.stringify())
    let outcome = try port.call(export_name, request) catch {
      error => Failed(error)
    } noraise {
      reply => Replied(reply)
    }
    outcomes.push((item.name, outcome))
  }
  outcomes
}

///|
/// The problem of the result of a case, or `None` for the result that the
/// case expects. The text names the case and the module.
fn problem_of(
  module_name : String,
  item : Case,
  outcome : Outcome,
) -> String? raise {
  let place = "case \{item.name}, module \{module_name}"
  match (item.expected, outcome) {
    (Reply(expected), Replied(reply)) => {
      if item.read_reply(reply) is Err(message) {
        return Some(
          "\{place}: the reader of Mission Control refuses the reply: \{message}",
        )
      }
      let value = @json.parse(outcome.text()) catch {
        _ => return Some("\{place}: the reply is not a JSON document")
      }
      if value == expected {
        None
      } else {
        Some(
          "\{place}: the reply \{value.stringify()} is not the expected reply \{expected.stringify()}",
        )
      }
    }
    (Reply(_), Failed(error)) =>
      Some(
        "\{place}: the call failed with the cause \{cause_text(error)}: \{outcome.text()}",
      )
    (GuestError(expected), Failed(Guest(message))) =>
      if message.as_str().contains(expected) {
        None
      } else {
        Some(
          "\{place}: the error of the guest `\{message.as_str()}` does not have the text `\{expected}`",
        )
      }
    (GuestError(_), _) =>
      Some("\{place}: the call gave no error of the guest: \{outcome.text()}")
  }
}

///|
/// The first case whose results differ between the two orders, as a problem
/// that names the case and the module.
fn first_difference(
  module_name : String,
  forward : ArrayView[(String, Outcome)],
  backward : ArrayView[(String, Outcome)],
) -> String? {
  for entry in forward {
    for other in backward {
      if entry.0 == other.0 && entry.1.text() != other.1.text() {
        return Some(
          "case \{entry.0}, module \{module_name}: the reply `\{entry.1.text()}` in the order of the names is not the reply `\{other.1.text()}` in the opposite order",
        )
      }
    }
  }
  None
}

///|
/// The state of one scenario.
priv struct KitsWorld {
  /// The names of the scenarios that ran, for the count of the test.
  ran : Array[String]
  mut modules : Array[Module]
  mut cases : Array[Case]
  /// The problems that the last step of the test found.
  mut problems : Array[String]
}

///|
fn KitsWorld::KitsWorld(ran : Array[String]) -> KitsWorld {
  { ran, modules: [], cases: [], problems: [], }
}

///|
/// A case of an export of a guest of the host tests. Its request is a text,
/// and it expects no result: the scenario reads the problem.
fn guest_case(name : String, function : String, request : String) -> Case {
  {
    name,
    function,
    document: None,
    request: Json::string(request),
    expected: Reply(Json::null()),
  }
}

///|
impl @moonspec.World for KitsWorld with fn configure(self, setup) {
  setup.before_test_case(ctx => self.ran.push(ctx.scenario().scenario_name))
  setup.given0("the example modules of the kits", () => {
    self.modules = example_modules()
    self.cases = read_cases()
  })
  setup.given1(
    "the expected reply of the case {string} has 3 points for its first finding",
    (name : String) => {
      let item = case_named(self.cases, name)
      guard item.expected is Reply(reply) else {
        fail("\{name}: the case expects no reply")
      }
      let changed = @json.parse(
        reply
        .stringify()
        .replace(old="\"points\":\"2\"", new="\"points\":\"3\""),
      )
      guard changed != reply else { fail("\{name}: the reply has no 2 points") }
      self.cases = self.cases.map(other => {
        if other.name == name {
          { ..other, expected: Reply(changed), }
        } else {
          other
        }
      })
    },
  )
  setup.given0(
    "the module of the TypeScript kit that uses only the outline function",
    () => {
      self.modules = [
        {
          name: "outline-only",
          bytes: @fs.read_file_to_bytes(
            "\{modules_folder()}/\{outline_only_module}",
          ),
        },
      ]
      self.cases = read_cases()
    },
  )
  setup.given1(
    "the guest {string} of the host tests with two calls of its export that counts its calls",
    (name : String) => {
      self.modules = [host_test_guest(name)]
      self.cases = [
        guest_case("first", "count", "a"),
        guest_case("second", "count", "b"),
      ]
    },
  )
  setup.given1(
    "the guest {string} of the host tests with a call of its export that takes memory without an end",
    (name : String) => {
      self.modules = [host_test_guest(name)]
      self.cases = [guest_case("grow", "grow", "a")]
    },
  )
  setup.when1("the test calls the case {string} in each module", (name : String) => {
    let item = case_named(self.cases, name)
    self.problems = []
    for mod in self.modules {
      for entry in mod.call_each([item]) {
        if problem_of(mod.name, item, entry.1) is Some(problem) {
          self.problems.push(problem)
        }
      }
    }
  })
  setup.when0("the test calls each case in each module", () => {
    self.problems = []
    for mod in self.modules {
      let outcomes = mod.call_each(self.cases)
      for index, entry in outcomes {
        if problem_of(mod.name, self.cases[index], entry.1) is Some(problem) {
          self.problems.push(problem)
        }
      }
    }
  })
  setup.when0(
    "the test calls the cases of each module through one instance in the order of their names and through a second instance in the opposite order",
    () => {
      self.problems = []
      for mod in self.modules {
        let forward = mod.call_each(self.cases)
        let backward = mod.call_each(self.cases.rev())
        if first_difference(mod.name, forward, backward) is Some(problem) {
          self.problems.push(problem)
        }
      }
    },
  )
  setup.when2(
    "a module gives a reply with a fact object that has the key {string} for the case {string}",
    (key : String, name : String) => {
      let item = case_named(read_cases(), name)
      let reply = "{\"facts\":[{\"part\":\"0.0\",\"key\":\"type\",\"value\":\"Fix\",\"\{key}\":{\"start\":6,\"end\":14}}]}"
      // The same check as for the reply of a real module.
      self.problems = match
        problem_of("stand-in", item, Replied(@utf8.encode(reply))) {
        Some(problem) => [problem]
        None => []
      }
    },
  )
  setup.then0("each reply is equal to the expected reply of its case", () => {
    @expect.expect(self.problems).to_equal([])
  })
  setup.then0("the reply of each case is equal in the two orders", () => {
    @expect.expect(self.problems).to_equal([])
  })
  setup.then1(
    "the test fails for each module and names the case {string} and the module",
    (name : String) => {
      @expect.expect(self.problems.length()).to_equal(self.modules.length())
      for index, mod in self.modules {
        @expect.expect(
          self.problems[index].has_prefix("case \{name}, module \{mod.name}: "),
        ).to_equal(true)
        // A call that fails is a different problem.
        @expect.expect(
          self.problems[index].contains("is not the expected reply"),
        ).to_equal(true)
      }
    },
  )
  setup.then1("the test fails and names the case {string}", (name : String) => {
    @expect.expect(self.problems.length()).to_equal(1)
    @expect.expect(self.problems[0].has_prefix("case \{name}, ")).to_equal(true)
  })
  setup.then2("the test fails for the case {string} with the cause {string}", (
    name : String,
    cause : String,
  ) => {
    @expect.expect(self.problems.length()).to_equal(1)
    @expect.expect(self.problems[0].has_prefix("case \{name}, ")).to_equal(true)
    @expect.expect(self.problems[0].contains("the cause \{cause}")).to_equal(
      true,
    )
  })
  setup.then2(
    "the test fails for the case {string} with the error of the reader of Mission Control, which names the key {string}",
    (name : String, key : String) => {
      @expect.expect(self.problems.length()).to_equal(1)
      @expect.expect(self.problems[0].has_prefix("case \{name}, ")).to_equal(
        true,
      )
      @expect.expect(
        self.problems[0].contains(
          "the reader of Mission Control refuses the reply",
        ),
      ).to_equal(true)
      @expect.expect(self.problems[0].contains("`\{key}`")).to_equal(true)
    },
  )
  setup.then2(
    "each case of the export {string} has its expected result, and each other case fails with the cause {string}",
    (function : String, cause : String) => {
      let wrong : Array[String] = []
      for item in self.cases {
        let place = "case \{item.name}, "
        let problems = self.problems.filter(problem => problem.has_prefix(place))
        let right = if "\{item.function}_v1" == function {
          problems.is_empty()
        } else {
          problems.length() == 1 && problems[0].contains(cause)
        }
        if !right {
          wrong.push("\{item.name}: " + problems.join("; "))
        }
      }
      @expect.expect(wrong).to_equal([])
      // The folder has a case of the export and a case of a different one.
      @expect.expect(
        self.cases.iter().any(item => "\{item.function}_v1" == function),
      ).to_equal(true)
      @expect.expect(self.problems.is_empty()).to_equal(false)
    },
  )
}

///|
let kits_feature : String =
  #|Feature: Example extension of the guest kits
  #|
  #|  Scenario: Same outline in three languages
  #|    Given the example modules of the kits
  #|    When the test calls the case "outline-fixes" in each module
  #|    Then each reply is equal to the expected reply of its case
  #|
  #|  Scenario: Character outside the basic plane in a case
  #|    Given the example modules of the kits
  #|    When the test calls the case "outline-character-outside-the-bmp" in each module
  #|    Then each reply is equal to the expected reply of its case
  #|
  #|  Scenario: Each case in each module
  #|    Given the example modules of the kits
  #|    When the test calls each case in each module
  #|    Then each reply is equal to the expected reply of its case
  #|
  #|  Scenario: Module that gives a different finding
  #|    Given the example modules of the kits
  #|    And the expected reply of the case "check-open-ticket" has 3 points for its first finding
  #|    When the test calls the case "check-open-ticket" in each module
  #|    Then the test fails for each module and names the case "check-open-ticket" and the module
  #|
  #|  Scenario: Example calls in two orders
  #|    Given the example modules of the kits
  #|    When the test calls the cases of each module through one instance in the order of their names and through a second instance in the opposite order
  #|    Then the reply of each case is equal in the two orders
  #|
  #|  Scenario: Handler that keeps a count
  #|    Given the guest "notes" of the host tests with two calls of its export that counts its calls
  #|    When the test calls the cases of each module through one instance in the order of their names and through a second instance in the opposite order
  #|    Then the test fails and names the case "first"
  #|
  #|  Scenario: Reply that the reader refuses
  #|    When a module gives a reply with a fact object that has the key "range" for the case "classify-fixes"
  #|    Then the test fails for the case "classify-fixes" with the error of the reader of Mission Control, which names the key "range"
  #|
  #|  Scenario: Extension with one function
  #|    Given the module of the TypeScript kit that uses only the outline function
  #|    When the test calls each case in each module
  #|    Then each case of the export "outline_v1" has its expected result, and each other case fails with the cause "no export"
  #|
  #|  Scenario: Module above a default limit
  #|    Given the guest "notes" of the host tests with a call of its export that takes memory without an end
  #|    When the test calls each case in each module
  #|    Then the test fails for the case "grow" with the cause "memory limit of the guest"
  #|

///|
test "acceptance: example extension of the guest kits" {
  let options = @moonspec.RunOptions([
    @moonspec.FeatureSource::Text(
      "features/extension_kits.feature", kits_feature,
    ),
  ])
  // The count shows that the runner read each scenario of the feature.
  let ran : Array[String] = []
  @moonspec.run_or_fail_sync(() => KitsWorld(ran), options)
  @expect.expect(ran.length()).to_equal(9)
}
