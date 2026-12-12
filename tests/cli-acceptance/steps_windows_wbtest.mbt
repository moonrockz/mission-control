// The steps of the scenarios of the `kb` commands on Windows, and of the paths of the
// machine on Linux (the change `run-kb-on-windows`).

///|
/// The path of a scenario for the files of the world: a relative path is in the working
/// folder, and a path with a drive or a root is absolute.
fn scenario_path(text : String) -> String {
  let slashed = text.replace_all(old="\\", new="/")
  if slashed.has_prefix("/") || slashed.find(":") is Some(1) {
    slashed
  } else {
    "w/" + slashed
  }
}

///|
/// The project file of the scenarios of an extension. A literal string of TOML keeps each `\`.
fn extension_project(name : String, file : String) -> String {
  "[kb]\nuse = [\"rules/notes.yaml\"]\n\n[kb.extensions.\{name}]\nfile = '\{file}'\n"
}

///|
/// The records of a JSONL output with the record key.
fn keyed_lines(o : @command.Outcome, key : String) -> Array[String] {
  stdout_lines(o).filter(line => {
    let record = Some(@output.Line::parse(line).record()) catch { _ => None }
    record is Some(r) && r.record_type().key() == key
  })
}

///|
fn configure_windows_steps(world : CliWorld, setup : @moonspec.Setup) -> Unit {
  setup.given1("the command runs on Windows in {string}", (folder : String) => {
    world.machine = { ..world.machine, windows: true, working: folder, }
  })
  setup.given1("the command runs on Linux in {string}", (folder : String) => {
    world.machine = { ..world.machine, windows: false, working: folder, }
  })
  setup.given0("the folders of the machine ignore the case of letters", () => {
    world.machine = { ..world.machine, folding: true, }
  })
  setup.given1("the entry {string} cannot be read", (path : String) => {
    world.machine = { ..world.machine, locked: Some(path), }
  })
  setup.given2("the bundle {string} has the concept {string} without a type", (
    bundle : String,
    concept : String,
  ) => {
    let root = scenario_path(bundle)
    world.files.push(("\{root}/index.md", "---\nokf_version: \"0.2\"\n---\n"))
    let file = concept.replace_all(old="\\", new="/")
    world.files.push(("\{root}/\{file}", "---\ntype: \"\"\n---\n"))
  })
  setup.given2(
    "the project declares the extension {string} with the file {string}",
    (name : String, file : String) => {
      world.env_vars.push(("MISSION_CONTROL__EXTENSIONS__PROJECT", "allow"))
      world.files.push(
        ("w/mission-control.toml", extension_project(name, file)),
      )
    },
  )
  setup.given1("the module file {string} of the extension", (file : String) => {
    world.files.push((scenario_path(file), "team-checks\n"))
  })
  setup.given1("the rule pack {string} of the example", (file : String) => {
    world.files.push((scenario_path(file), example_check_pack))
  })
  setup.then2(
    "the command reads the content of the Windows file {string} {int} times",
    (path : String, times : Int32) => {
      guard world.side_effects() is Some(found) else { return }
      let key = "/" + path.replace_all(old="\\", new="/")
      @expect.expect(found.reads.get(key).unwrap_or(0), label=key).to_equal(
        times,
      )
    },
  )
  setup.then1("the {string} records of the two runs are equal", (key : String) => {
    guard world.result() is Some(last) else { return }
    guard world.previous is Some(first) else {
      fail("the scenario ran one command")
    }
    let records = keyed_lines(last, key)
    @expect.expect(records.length() > 0, label=key).to_equal(true)
    @expect.expect(records).to_equal(keyed_lines(first, key))
  })
  setup.then1("the previous run has the line {string}", (text : String) => {
    guard world.result() is Some(_) else { return }
    guard world.previous is Some(first) else {
      fail("the scenario ran one command")
    }
    let lines = output_lines(first)
    @expect.expect(lines.contains(text), label=lines.join(" | ")).to_equal(true)
  })
  setup.then0("the two runs write the same standard output", () => {
    guard world.result() is Some(last) else { return }
    guard world.previous is Some(first) else {
      fail("the scenario ran one command")
    }
    @expect.expect(stdout_lines(last)).to_equal(stdout_lines(first))
  })
}
