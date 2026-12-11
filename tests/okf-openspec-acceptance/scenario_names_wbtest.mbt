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
/// A requirement heading and its ordered scenario names.
priv struct RequirementScenarios {
  name : String
  scenarios : Array[String]
}

///|
/// The section of a delta spec currently being read.
priv enum DeltaSection {
  Other
  Added
  Modified
  Removed
}

///|
/// Parse a main spec file into its ordered requirement blocks and scenario names.
fn parse_main_requirements(text : String) -> Array[RequirementScenarios] {
  let reqs : Array[RequirementScenarios] = []
  let req_prefix = "### Requirement: "
  let scen_prefix = "#### Scenario: "
  for raw_line in text.split("\n") {
    let line = raw_line.trim_end(chars="\r").to_owned()
    if line.has_prefix(req_prefix) {
      reqs.push({
        name: line[req_prefix.length():].trim().to_owned(),
        scenarios: [],
      })
    } else if line.has_prefix(scen_prefix) && reqs.length() > 0 {
      reqs[reqs.length() - 1].scenarios.push(
        line[scen_prefix.length():].trim().to_owned(),
      )
    }
  }
  reqs
}

///|
/// Apply one OpenSpec 2.3.0 delta spec to `reqs` in archive order: `REMOVED` drops matching
/// requirements, `MODIFIED` replaces matching requirements in place, and `ADDED` appends new
/// requirements in delta order.
fn apply_spec_delta(
  reqs : Array[RequirementScenarios],
  delta_text : String,
) -> Array[RequirementScenarios] {
  let added : Array[RequirementScenarios] = []
  let modified : Array[RequirementScenarios] = []
  let removed : Array[String] = []
  let req_prefix = "### Requirement: "
  let scen_prefix = "#### Scenario: "
  let mut section : DeltaSection = Other
  for raw_line in delta_text.split("\n") {
    let line = raw_line.trim_end(chars="\r").to_owned()
    if line == "## ADDED Requirements" {
      section = Added
    } else if line == "## MODIFIED Requirements" {
      section = Modified
    } else if line == "## REMOVED Requirements" {
      section = Removed
    } else if line.has_prefix("## ") {
      section = Other
    } else if line.has_prefix(req_prefix) {
      let name = line[req_prefix.length():].trim().to_owned()
      match section {
        Added => added.push({ name, scenarios: [], })
        Modified => modified.push({ name, scenarios: [], })
        Removed => removed.push(name)
        Other => ()
      }
    } else if line.has_prefix(scen_prefix) {
      let scenario = line[scen_prefix.length():].trim().to_owned()
      match section {
        Added if added.length() > 0 =>
          added[added.length() - 1].scenarios.push(scenario)
        Modified if modified.length() > 0 =>
          modified[modified.length() - 1].scenarios.push(scenario)
        _ => ()
      }
    }
  }
  let merged : Array[RequirementScenarios] = []
  for req in reqs {
    if removed.contains(req.name) {
      continue
    }
    match modified.iter().find_first(m => m.name == req.name) {
      Some(replacement) => merged.push(replacement)
      None => merged.push(req)
    }
  }
  for req in added {
    merged.push(req)
  }
  merged
}

///|
/// Merge a main spec text with zero or more active change deltas in OpenSpec 2.3.0 archive order
/// and return the ordered scenario names.
fn merge_spec_scenarios(
  main_text : String,
  deltas : Array[String],
) -> Array[String] {
  let mut reqs = parse_main_requirements(main_text)
  for delta in deltas {
    reqs = apply_spec_delta(reqs, delta)
  }
  let scenarios = []
  for req in reqs {
    for scenario in req.scenarios {
      scenarios.push(scenario)
    }
  }
  scenarios
}

///|
/// Active change delta texts for `capability` under `../openspec/changes/` (excluding `archive`),
/// sorted by change directory name.
fn active_change_deltas(capability : String) -> Array[String] raise {
  let changes_dir = "../openspec/changes"
  guard @fs.path_exists(changes_dir) else { return [] }
  let entries = @fs.read_dir(changes_dir).to_owned()
  entries.sort_by((a, b) => a.lexical_compare(b))
  let deltas = []
  for entry in entries {
    if entry == "archive" {
      continue
    }
    let delta_path = "\{changes_dir}/\{entry}/specs/\{capability}/spec.md"
    if @fs.path_exists(delta_path) {
      deltas.push(@fs.read_file_to_string(delta_path))
    }
  }
  deltas
}

///|
/// The scenarios of the capability `tools/factory-bundle`: the main spec merged with any active
/// change delta in OpenSpec 2.3.0 archive order.
fn factory_bundle_scenarios() -> Array[String] raise {
  let main_path = "../openspec/specs/tools/factory-bundle/spec.md"
  let main_text = if @fs.path_exists(main_path) {
    @fs.read_file_to_string(main_path)
  } else {
    ""
  }
  merge_spec_scenarios(main_text, active_change_deltas("tools/factory-bundle"))
}

///|
test "merge_spec_scenarios preserves main order with no delta and applies MODIFIED in place and ADDED at the end" {
  let main_spec =
    #|## Requirements
    #|
    #|### Requirement: First
    #|#### Scenario: Alpha
    #|#### Scenario: Beta
    #|
    #|### Requirement: Second
    #|#### Scenario: Gamma
    #|
  assert_eq(merge_spec_scenarios(main_spec, []), ["Alpha", "Beta", "Gamma"])
  let delta =
    #|## MODIFIED Requirements
    #|
    #|### Requirement: First
    #|#### Scenario: Alpha
    #|#### Scenario: Inserted
    #|#### Scenario: Beta
    #|
    #|## ADDED Requirements
    #|
    #|### Requirement: Third
    #|#### Scenario: DeltaOne
    #|#### Scenario: DeltaTwo
    #|
  assert_eq(merge_spec_scenarios(main_spec, [delta]), [
    "Alpha", "Inserted", "Beta", "Gamma", "DeltaOne", "DeltaTwo",
  ])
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
