// The steps of the scenarios of `kb rules test` for a rule pack that names an extension (the
// change `run-extensions-in-rule-tests`).

///|
/// The rule pack of the example of the extension checks, without its tests: the Background of
/// `extension-checks.feature` has the same text.
let example_check_pack : String =
  #|pack: team-notes
  #|classify:
  #|  - name: release-note-fixes
  #|    in: { type: Release Note }
  #|    match: { kind: paragraph }
  #|    assert: { type: Fix }
  #|rules:
  #|  - name: release-note-fix-has-ticket
  #|    severity: warn
  #|    weight: "8"
  #|    select: { type: Release Note, part: { type: Fix } }
  #|    extension: team-checks
  #|

///|
/// The lines of the text output of a command, also the lines of an entry with several lines.
fn output_lines(o : @command.Outcome) -> Array[String] {
  stdout_lines(o)
  .iter()
  .flat_map(entry => entry.split("\n").map(line => line.to_owned()))
  .collect()
}

///|
fn configure_rule_test_steps(world : CliWorld, setup : @moonspec.Setup) -> Unit {
  setup.given3(
    "the pack {string} of the example has {int} test cases of the fixture {string}",
    (path : String, count : Int32, fixture : String) => {
      let buf = StringBuilder()
      buf.write_string(example_check_pack)
      buf.write_string("tests:\n")
      for _ in 0..<count {
        buf.write_string("  - fixture: \{fixture}\n    expect: []\n")
      }
      world.files.push(("w/" + path, buf.to_string()))
    },
  )
  setup.given3(
    "the bundle {string} has {int} release notes that start with {string}",
    (bundle : String, count : Int32, first_words : String) => {
      world.files.push(("w/\{bundle}/index.md", bundle_index(bundle)))
      for index in 1..<=count {
        let name = if index < 10 { "1.0\{index}" } else { "1.\{index}" }
        world.files.push(
          ("w/\{bundle}/releases/\{name}.md", release_note(first_words)),
        )
      }
    },
  )
  setup.then2("standard output has {int} lines that start with {string}", (
    count : Int32,
    text : String,
  ) => {
    guard world.result() is Some(o) else { return }
    let found = output_lines(o).filter(line => line.has_prefix(text))
    @expect.expect(found.length(), label=found.join(" | ")).to_equal(count)
  })
  setup.then2("standard output has {int} lines {string}", (
    count : Int32,
    text : String,
  ) => {
    guard world.result() is Some(o) else { return }
    let found = output_lines(o).filter(line => line == text)
    @expect.expect(found.length(), label=output_lines(o).join(" | ")).to_equal(
      count,
    )
  })
  setup.then1("standard output has a line that starts with {string}", (
    text : String,
  ) => {
    guard world.result() is Some(o) else { return }
    let lines = output_lines(o)
    @expect.expect(
      lines.iter().any(line => line.has_prefix(text)),
      label=lines.join(" | "),
    ).to_equal(true)
  })
  setup.then2(
    "the test record of the fixture {string} has the error {string}",
    (fixture : String, text : String) => {
      guard world.result() is Some(o) else { return }
      let errors = records_of(o).filter_map(record => {
        match record {
          Test(test_record) if test_record.fixture == fixture =>
            Some(test_record.error)
          _ => None
        }
      })
      @expect.expect(errors).to_equal([Some(text)])
    },
  )
}
