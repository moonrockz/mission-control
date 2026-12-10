///|
/// The text after `prefix` on each line of `text` that starts with it, up to the closing quote
/// when `quoted` is true.
fn names_after(text : String, prefix : String, quoted~ : Bool) -> Array[String] {
  let names = []
  for line in text.split("\n") {
    let line = line.to_owned()
    guard line.has_prefix(prefix) else { continue }
    let rest = line[prefix.length():].to_owned()
    if quoted {
      match rest.find("\"") {
        Some(end) => names.push(rest[:end].to_owned())
        None => ()
      }
    } else {
      names.push(rest.trim().to_owned())
    }
  }
  names
}

///|
/// The scenarios of the capability `tools/factory-bundle`: the main spec after the archive, else
/// the delta of the change that adds it.
fn factory_bundle_scenarios() -> Array[String] raise {
  let main = "../openspec/specs/tools/factory-bundle/spec.md"
  let delta = "../openspec/changes/add-tools-bundle-install/specs/tools/factory-bundle/spec.md"
  let path = if @fs.path_exists(main) { main } else { delta }
  names_after(@fs.read_file_to_string(path), "#### Scenario: ", quoted=false)
}

///|
test "each scenario of tools/factory-bundle has one test of the tools CLI with its name" {
  let scenarios = factory_bundle_scenarios()
  assert_true(scenarios.length() > 20)
  let tests = names_after(
    @fs.read_file_to_string("../apps/tools/factory_bundle_scenarios_wbtest.mbt"),
    "async test \"",
    quoted=true,
  )
  assert_eq(tests, scenarios)
}
