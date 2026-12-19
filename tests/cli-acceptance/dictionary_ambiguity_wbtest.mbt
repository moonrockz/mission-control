// Acceptance test for Task 2.1: same-label ambiguity between local `roles.ttl`
// and another loaded vocabulary graph is non-fatal so `dictionary show`,
// `dictionary add`, and `dictionary format` all exit 0.

///|
async test "dictionary show, add, and format exit 0 when roles.ttl and governance vocabulary share Reviewer label" {
  let machine : DictionaryMachine = {
    files: @command.MemoryFiles::new(),
    env_vars: Map([]),
    platform: Linux,
    working_dir: "/w",
  }
  machine.files.add_folder(machine.path("/w"))
  machine.files.add_file(
    machine.path("/w/.mission-control/dictionary/roles.ttl"),
    (
      #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      #|@prefix role: <https://mission-control.local/ns/role#> .
      #|
      #|role:reviewer a skos:Concept ;
      #|    skos:prefLabel "Reviewer"@en ;
      #|    skos:definition "Workflow role assigned to perform review."@en .
      #|
    ),
  )
  machine.files.add_file(
    machine.path("/w/kb/governance/index.md"),
    "---\nokf_version: \"0.3\"\ntitle: Governance\n---\n\n# Governance\n",
  )
  machine.files.add_file(
    machine.path("/w/kb/governance/terms.ttl"),
    (
      #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      #|@prefix governance: <https://moonrockz.github.io/standards/governance#> .
      #|
      #|governance:reviewer a skos:Concept ;
      #|    skos:prefLabel "Reviewer"@en ;
      #|    skos:definition "Review assignment in governance standards."@en .
      #|
    ),
  )

  let show_out = run_project_command(machine, [
    "dictionary", "show", "Reviewer", "--format", "jsonl",
  ])
  assert_eq(show_out.exit.to_int(), 0)
  let show_text = output_lines(show_out).join("\n")
  assert_true(show_text.contains("role#reviewer"))
  assert_true(show_text.contains("governance#reviewer"))

  // Text mode shows non-fatal ambiguity on stderr when standards graph shares label.
  let show_plain = run_project_command(machine, ["dictionary", "show"])
  assert_eq(show_plain.exit.to_int(), 0)

  let add_out = run_project_command(machine, [
    "dictionary", "add", "Capability", "--definition", "Product outcome.",
  ])
  assert_eq(add_out.exit.to_int(), 0)

  let fmt_out = run_project_command(machine, ["dictionary", "format"])
  assert_eq(fmt_out.exit.to_int(), 0)
}
