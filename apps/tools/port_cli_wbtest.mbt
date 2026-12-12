///|
fn port_usage_outcome_of(args : Array[String]) -> Outcome? {
  try {
    ignore(parse(args[:]))
    None
  } catch {
    error => Some(usage_outcome(error))
  }
}

///|
fn sample_port_report(ok : Bool) -> @port.PortReport raise {
  let manifest = @port.parse_manifest(
    (
      #|format: 1
      #|source:
      #|  repository: https://github.com/moonrockz/eventing
      #|  tag: v0.5.0
      #|  commit: 1b9a565a75929469951b1a0e41ad7e5273023b37
      #|capabilities:
      #|  - source: event-primitives
      #|    target: event-primitives
      #|    status: ported
      #|  - source: sqlite-event-store
      #|    status: not-started
    ),
  )
  let present : ReadOnlyArray[@port.CapabilityId] = if ok {
    ReadOnlyArray::from_array([@port.CapabilityId("event-primitives")])
  } else {
    ReadOnlyArray::from_array([])
  }
  @port.evaluate_status(
    repository=".",
    manifest_path=@port.ManifestPath::default(),
    manifest~,
    present_target_specs=present,
  )
}

///|
test "port help lists status and check and exits with 0" {
  for args in [["port", "help"], ["port", "--help"], ["port", "-h"]] {
    assert_true(parse(args[:]) is PortHelp)
  }
  let outcome = port_help_outcome()
  assert_true(outcome.exit_code() is Success)
  assert_eq(outcome.stderr(), [])
  assert_true(outcome.stdout()[0].contains("status [--repo PATH]"))
  assert_true(outcome.stdout()[0].contains("check [--source PATH]"))
}

///|
test "port usage errors print usage to stderr and exit with 2 before I/O" {
  let cases : Array[(Array[String], String)] = [
    (["port"], "port needs a command: status or check"),
    (["port", "unknown"], "unknown command 'port unknown'"),
    (["port", "check"], "missing required option '--source'"),
    (["port", "status", "--source", "../src"], "unknown option '--source'"),
    (["port", "status", "--bogus"], "unknown option '--bogus'"),
    (["port", "status", "extra"], "unexpected argument 'extra'"),
    (["port", "status", "--repo"], "option '--repo' requires a value"),
    (
      ["port", "status", "--json", "--json"],
      "option '--json' is given more than one time",
    ),
    (["port", "status", "--manifest", "../outside.yaml"], "invalid --manifest:"),
    (
      ["port", "check", "--source", "../src", "--compare", "--exec=evil"],
      "invalid --compare: not a compare revision: --exec=evil",
    ),
    (
      ["port", "check", "--source", "../src", "--compare", "-x"],
      "invalid --compare: not a compare revision: -x",
    ),
    (
      ["port", "check", "--source", "../src", "--source", "../other"],
      "option '--source' is given more than one time",
    ),
  ]
  for case in cases {
    let (args, snippet) = case
    guard port_usage_outcome_of(args) is Some(outcome) else {
      fail("expected usage error for: \{args.join(" ")}")
    }
    assert_eq(outcome.exit_code().to_int(), 2, msg=args.join(" "))
    assert_eq(outcome.stdout(), [], msg=args.join(" "))
    assert_true(
      outcome.stderr()[0].contains(snippet),
      msg="\{args.join(" ")}: got '\{outcome.stderr()[0]}', expected '\{snippet}'",
    )
    assert_eq(outcome.stderr()[1], usage(), msg=args.join(" "))
  }
}

///|
async test "execute_port renders text and JSON reports without starting Git" {
  let ok_report = sample_port_report(true)
  let fail_report = sample_port_report(false)
  guard parse(["port", "status"][:]) is Port(cmd_text) else {
    fail("expected Port")
  }
  let ok_text = execute_port(cmd_text, _ => ok_report)
  assert_true(ok_text.exit_code() is Success)
  assert_eq(ok_text.stderr(), [])
  assert_true(ok_text.stdout()[0].contains("total: 2"))
  assert_true(ok_text.stdout()[0].contains("ported: 1"))

  let fail_text = execute_port(cmd_text, _ => fail_report)
  assert_eq(fail_text.exit_code().to_int(), 1)
  assert_true(fail_text.stdout()[0].contains("total: 2"))
  assert_eq(fail_text.stderr().length(), 1)
  assert_true(
    fail_text.stderr()[0].contains("mission-control-tools port:") &&
    fail_text.stderr()[0].contains("event-primitives"),
  )

  guard parse(["port", "status", "--json"][:]) is Port(cmd_json) else {
    fail("expected Port")
  }
  let fail_json = execute_port(cmd_json, _ => fail_report)
  assert_eq(fail_json.exit_code().to_int(), 1)
  assert_eq(fail_json.stderr(), [])
  assert_eq(fail_json.stdout().length(), 1)
  assert_true(
    fail_json.stdout()[0].contains("\"ok\":false") &&
    fail_json.stdout()[0].contains("\"code\":\"missing-target-spec\""),
  )
}

///|
async test "execute_port prints empty stdout and stderr error with exit 1 on schema, I/O, symlink, or Git errors under --json" {
  let bad_schema_opt : @port.ManifestError? = try {
    ignore(@port.parse_manifest("format: 2\n"))
    None
  } catch {
    err => Some(err)
  }
  guard bad_schema_opt is Some(bad_schema) else {
    fail("expected parse_manifest to fail on format: 2")
  }
  let errors : Array[@port_git.PortReadError] = [
    ManifestNotFound("/repo/openspec/port.yaml"),
    ManifestInvalid(bad_schema),
    Symlink("/repo/openspec/port.yaml"),
    SourceNotGitRoot("/src/subdir"),
    CompareNotDescendant(
      rev="old-commit",
      commit="1b9a565a75929469951b1a0e41ad7e5273023b37",
    ),
    GitFailed("fatal: Needed a single revision"),
  ]
  for error in errors {
    for
      raw_args in [
        ["port", "status"],
        ["port", "status", "--json"],
        ["port", "check", "--source", "../src"],
        ["port", "check", "--source", "../src", "--json"],
      ] {
      guard parse(raw_args[:]) is Port(cmd) else { fail("expected Port") }
      let outcome = execute_port(cmd, _ => raise error)
      let label = "\{error.message()} | \{raw_args.join(" ")}"
      assert_eq(outcome.exit_code().to_int(), 1, msg=label)
      assert_eq(outcome.stdout(), [], msg=label)
      assert_eq(
        outcome.stderr(),
        ["mission-control-tools port: \{error.message()}"],
        msg=label,
      )
    }
  }
}
