///|
fn finding_texts(o : @command.Outcome) -> Array[String] raise {
  records_of(o).filter_map(r => {
    match r {
      Finding(f) => {
        let place = match f.subject {
          Document(_, path) => path.to_string()
          Stray(path) => path.to_string()
          Pack(p) => p
          Profile(p) => "profile " + p
          Config => "config"
        }
        Some("\{f.severity.to_string()} \{f.rule} \{place}")
      }
      _ => None
    }
  })
}

///|
fn configure_steps(world : CliWorld, setup : @moonspec.Setup) -> Unit {
  setup.given2("the file {string}:", (path : String, doc : @moonspec.DocString) => {
    world.files.push(("w/" + path, doc.content))
  })
  setup.given2("the absolute file {string}:", (
    path : String,
    doc : @moonspec.DocString,
  ) => {
    let store_path = match path.strip_prefix("/") {
      Some(rest) => rest.to_owned()
      None => path
    }
    world.files.push((store_path, doc.content))
  })
  setup.given1("the folder {string} exists", (path : String) => {
    world.folders.push(path)
  })
  setup.given2("the environment variable {string} is {string}", (
    name : String,
    value : String,
  ) => world.env_vars.push((name, value)))
  setup.given1("standard input:", (doc : @moonspec.DocString) => {
    world.stdin = doc.content
  })
  setup.given1("the server gives the runs:", (doc : @moonspec.DocString) => {
    world.runs = Some(doc.content)
  })
  setup.given1("the server gives the products:", (doc : @moonspec.DocString) => {
    world.products = Some(doc.content)
  })
  setup.given1("the server workflows are unavailable: {string}", (
    reason : String,
  ) => world.workflows_unavailable = Some(reason))
  setup.given1("the server contract version is {string}", (version : String) => {
    world.server_version = Some(version)
  })
  setup.given0("the server omits workflow_contract_version", () => {
    world.server_workflow_version = Some("none")
  })
  setup.given1("the server workflow contract version is {int}", (v : Int32) => {
    world.server_workflow_version = Some(v.to_string())
  })
  setup.given2("the server replies to {string} with:", (
    cmd_name : String,
    doc : @moonspec.DocString,
  ) => world.intent_replies.push((cmd_name, doc.content)))
  setup.given1("the time is {string}", (text : String) => {
    guard @okf.Instant::parse(text) is Some(instant) else {
      fail("not an RFC 3339 time: \{text}")
    }
    world.now = instant.millis()
  })
  setup.when1("I run {string}", (command : String) => {
    let words = command
      .split(" ")
      .filter(w => w.length() > 0)
      .map(w => w.to_owned())
      .collect()
    guard words is ["mission-control", .. rest] else {
      fail("a command starts with mission-control")
    }
    let inputs : Inputs = {
      files: world.files.copy(),
      folders: world.folders.copy(),
      env_vars: world.env_vars.copy(),
      stdin: world.stdin,
      runs: world.runs,
      products: world.products,
      workflows_unavailable: world.workflows_unavailable,
      server_version: world.server_version,
      server_workflow_version: world.server_workflow_version,
      intent_replies: world.intent_replies.copy(),
      now: world.now,
      args: rest.to_owned(),
      machine: world.machine,
    }
    let key = inputs.key()
    match phase.val {
      Record => recorded[key] = inputs
      Check => {
        world.previous = world.outcome
        world.outcome = outcomes.get(key)
        world.effects = effects.get(key)
      }
    }
  })
  setup.then1("the exit code is {int}", (code : Int32) => {
    guard world.result() is Some(o) else { return }
    @expect.expect(o.exit.to_int()).to_equal(code)
  })
  setup.then1("the findings are {string}", (list : String) => {
    guard world.result() is Some(o) else { return }
    @expect.expect(finding_texts(o)).to_equal(items(list))
  })
  setup.then1("the findings include {string}", (text : String) => {
    guard world.result() is Some(o) else { return }
    @expect.expect(finding_texts(o).contains(text)).to_equal(true)
  })
  setup.then1("the findings do not include {string}", (text : String) => {
    guard world.result() is Some(o) else { return }
    @expect.expect(finding_texts(o).contains(text)).to_equal(false)
  })
  setup.then4(
    "the summary has {int} errors and {int} warnings for {int} documents, and {string}",
    (errors : Int32, warnings : Int32, checked : Int32, result : String) => {
      guard world.result() is Some(o) else { return }
      guard records_of(o).last() is Some(Summary(s)) else {
        fail("the last record is not a summary")
      }
      @expect.expect(
        (s.errors.to_int(), s.warnings.to_int(), s.checked.to_int(), s.fails),
      ).to_equal((errors, warnings, checked, result == "fails"))
    },
  )
  setup.then1("standard error mentions {string}", (text : String) => {
    guard world.result() is Some(o) else { return }
    @expect.expect(stderr_text(o).contains(text), label=stderr_text(o)).to_equal(
      true,
    )
  })
  setup.then1("standard error does not mention {string}", (text : String) => {
    guard world.result() is Some(o) else { return }
    @expect.expect(stderr_text(o).contains(text), label=stderr_text(o)).to_equal(
      false,
    )
  })
  setup.then1("standard output has the line {string}", (text : String) => {
    guard world.result() is Some(o) else { return }
    // An output entry can hold several lines.
    let lines = stdout_lines(o)
      .iter()
      .flat_map(entry => entry.split("\n").map(l => l.to_owned()))
      .collect()
    @expect.expect(lines.contains(text), label=text).to_equal(true)
  })
  setup.then2("line {int} of standard output is {string}", (
    number : Int32,
    text : String,
  ) => {
    guard world.result() is Some(o) else { return }
    let lines = stdout_lines(o)
      .iter()
      .flat_map(entry => entry.split("\n").map(l => l.to_owned()))
      .collect()
    @expect.expect(lines.get(number - 1), label="line \{number}").to_equal(
      Some(text),
    )
  })
  setup.then2("standard output has {int} {string} records", (
    count : Int32,
    key : String,
  ) => {
    guard world.result() is Some(o) else { return }
    let found = records_of(o).filter(r => r.record_type().key() == key)
    @expect.expect(found.length(), label=key).to_equal(count)
  })
  setup.then0("standard output is empty", () => {
    guard world.result() is Some(o) else { return }
    @expect.expect(stdout_lines(o)).to_equal([])
  })
  setup.then1("the last line is a {string} record", (key : String) => {
    guard world.result() is Some(o) else { return }
    guard stdout_lines(o).last() is Some(last) else { fail("no output") }
    @expect.expect(@output.Line::parse(last).record().record_type().key()).to_equal(
      key,
    )
  })
  setup.then0("each line has the key v and one record key", () => {
    guard world.result() is Some(o) else { return }
    for line in stdout_lines(o) {
      guard @json.parse(line) is Object(fields) else { fail("not an object") }
      let keys = fields.keys().collect()
      @expect.expect(keys.length()).to_equal(2)
      @expect.expect(keys[0]).to_equal("v")
    }
  })
  setup.then2("the {string} records have the version {string}", (
    key : String,
    version : String,
  ) => {
    guard world.result() is Some(o) else { return }
    for line in stdout_lines(o) {
      let parsed = @output.Line::parse(line)
      if parsed.record().record_type().key() == key {
        @expect.expect(parsed.version().to_string()).to_equal(version)
      }
    }
  })
  setup.then2("the setting {string} comes from {string}", (
    key : String,
    origin : String,
  ) => {
    guard world.result() is Some(o) else { return }
    let found = records_of(o)
      .iter()
      .any(r => r is Setting(s) && s.key == key && s.origin == origin)
    @expect.expect(found).to_equal(true)
  })
  setup.then1("standard output mentions {string}", (text : String) => {
    guard world.result() is Some(o) else { return }
    @expect.expect(stdout_lines(o).join("\n").contains(text), label=text).to_equal(
      true,
    )
  })
  setup.then1("standard output does not mention {string}", (text : String) => {
    guard world.result() is Some(o) else { return }
    @expect.expect(stdout_lines(o).join("\n").contains(text), label=text).to_equal(
      false,
    )
  })
  setup.then1("the command reads no content of the file {string}", (
    path : String,
  ) => {
    guard world.side_effects() is Some(found) else { return }
    @expect.expect(found.reads.get(path).unwrap_or(0), label=path).to_equal(0)
  })
  setup.then0("the extension host of the program gets no module", () => {
    guard world.side_effects() is Some(found) else { return }
    @expect.expect(found.loads).to_equal(0)
  })
  setup.then1("JSONL records include a {string} record", (key : String) => {
    guard world.result() is Some(o) else { return }
    let found = records_of(o).iter().any(r => r.record_type().key() == key)
    @expect.expect(found, label=key).to_equal(true)
  })
}
