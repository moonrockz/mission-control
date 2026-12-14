// The conformance fixtures of the check call, `kits/contract/v1/check`.
// `kits/contract/README.md` states the form of a fixture. A guest kit for a
// different language reads the same files.

///|
/// The folder of the fixtures, from the tests module.
let check_fixture_dir : String = "../kits/contract/v1/check"

///|
/// The file of each fixture, and the scenario of the capability
/// `okf/extension-checks` or `okf/rule-packs` that it has. A fixture without
/// a scenario of its own has the name of its requirement.
let check_fixture_cases : Array[(String, String)] = [
  ("empty-list.json", "Reply without a finding"),
  ("finding-on-a-document.json", "Finding on a document"),
  ("hint-with-an-escape-character.json", "Hint with an escape character"),
  ("key-two-times.json", "Extension check reply"),
  (
    "line-for-a-part-in-a-named-scheme.json", "Line for a part in a named scheme",
  ),
  ("line-inside-a-part.json", "Line inside a part"),
  ("line-outside-the-part.json", "Line outside the part"),
  ("message-with-a-line-break.json", "Message with a line break"),
  ("nesting-over-the-limit.json", "Reply that is nested too deep"),
  ("null-value.json", "Text of a finding object"),
  ("one-finding-not-valid.json", "One finding object that is not valid"),
  ("part-in-a-named-scheme.json", "Part with a selector in a named scheme"),
  ("part-that-is-absent.json", "Finding object that is not valid"),
  ("part-that-is-not-a-target.json", "Part that is not a target"),
  ("points-above-the-limit.json", "Points above the limit of a points value"),
  ("points-as-a-number.json", "Points as a number"),
  ("points-with-a-fraction.json", "Findings of an extension check"),
  ("reply-of-the-example.json", "Reply of the example"),
  ("second-key.json", "Second key in the reply"),
  ("severity-in-a-finding-object.json", "Severity in a reply"),
  (
    "two-findings-that-differ-in-the-hint.json", "Two findings that differ only in the hint",
  ),
]

///|
/// The rule pack of a fixture whose request has no targets: the rule of the
/// example without its part selector.
let check_fixture_document_pack : String =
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
  #|    select: { type: Release Note }
  #|    extension: team-checks
  #|

///|
/// The rule pack of a fixture whose request has a part without a range of
/// text. A provider gives the document one part of the kind `clause`, with a
/// selector in the scheme `office.selector/1`.
let check_fixture_scheme_pack : String =
  #|pack: team-notes
  #|classify:
  #|  - name: sheet-clause
  #|    in: { type: Sheet }
  #|    match: { kind: clause }
  #|    assert: { type: Clause }
  #|rules:
  #|  - name: release-note-fix-has-ticket
  #|    severity: warn
  #|    weight: "8"
  #|    select: { type: Sheet, part: { type: Clause } }
  #|    extension: team-checks
  #|

///|
/// The start of the message of the finding of a failure for the document of
/// the fixtures. The cause of the refusal comes after it.
let check_fixture_failure_start : String = "/releases/1.5.md in the bundle notes: extension team-checks: "

///|
/// The result that a fixture expects, or that the rule plan gave.
#derive(Eq, Debug)
priv enum CheckResult {
  /// The fixed text of each finding of the rule, in the order of the report.
  /// This is not the order of the reply.
  Findings(Array[String])
  /// The cause of the refusal.
  Fault(String)
}

///|
/// A conformance fixture of the check call, read from its JSON text.
priv struct CheckFixture {
  /// The text of the document that the request is for.
  document : String
  /// The request, as a JSON value.
  request : Json
  reply : Bytes
  expected : CheckResult
}

///|
fn CheckFixture::parse(file : String, text : String) -> CheckFixture raise {
  let json = @json.parse(text) catch {
    _ => fail("\{file}: the fixture is not a JSON document")
  }
  guard json is Object(fields) else {
    fail("\{file}: the fixture is not an object")
  }
  for key, _ in fields {
    guard key
      is ("document" | "request" | "reply" | "reply_base64" | "expected") else {
      fail("\{file}: the fixture has the key \{key}")
    }
  }
  guard fields.get("document") is Some(String(document)) else {
    fail("\{file}: the fixture has no text of a document")
  }
  guard fields.get("request") is Some(request) else {
    fail("\{file}: the fixture has no request")
  }
  let reply = match (fields.get("reply"), fields.get("reply_base64")) {
    (Some(value), None) => @utf8.encode(value.stringify())
    (None, Some(String(encoded))) =>
      @base64.decode(encoded) catch {
        _ => fail("\{file}: reply_base64 is not Base64")
      }
    _ =>
      fail("\{file}: the fixture needs reply or reply_base64, and not the two")
  }
  let expected = match fields.get("expected") {
    Some({ "Findings": Array(lines), .. }) => {
      let texts = []
      for line in lines {
        guard line is String(line) else {
          fail("\{file}: an expected finding is not a text")
        }
        texts.push(line)
      }
      Findings(texts)
    }
    Some({ "Error": String(cause), .. }) => Fault(cause)
    _ => fail("\{file}: expected has no Findings and no Error")
  }
  { document, request, reply, expected, }
}

///|
/// The fixed text of a finding: the part, the line and the points, with `-`
/// for a value that the finding does not have, then the message and the hint.
fn check_finding_line(finding : @knowledge.Finding) -> String {
  let part = match finding.part {
    Some(part) => part.as_str()
    None => "-"
  }
  let line = match finding.line {
    Some(line) => line.to_string()
    None => "-"
  }
  let points = match finding.points {
    Some(points) => points.to_string()
    None => "-"
  }
  let hint = match finding.hint {
    Some(hint) => " \"\{hint}\""
    None => ""
  }
  "\{part} \{line} \{points} \"\{finding.message}\"\{hint}"
}

///|
/// True when the view of a request has a part without a range of text, which
/// is a part with a selector in a named scheme.
fn check_request_has_scheme_part(request : Json) -> Bool {
  guard cw_field(cw_field(request, "view"), "parts") is Array(parts) else {
    return false
  }
  for part in parts {
    if !(cw_field(part, "start") is Number(_, ..)) {
      return true
    }
  }
  false
}

///|
/// The request that the extension gets for the document of the fixture, and
/// the result of the rule plan for the reply of the fixture.
///
/// The request of the fixture states its rule: with targets it is the rule of
/// the example, without targets it is that rule without its part selector,
/// and with a part without a range of text a provider gives the outline.
fn CheckFixture::run(
  self : CheckFixture,
  file : String,
) -> (Json, CheckResult) raise {
  let port : FixturePort = { reply: self.reply, requests: [], }
  let scheme = check_request_has_scheme_part(self.request)
  let pack = if scheme {
    check_fixture_scheme_pack
  } else if cw_field(self.request, "targets") is Array(_) {
    kw_example_pack
  } else {
    check_fixture_document_pack
  }
  let registry : @view.ProviderRegistry? = if scheme {
    Some(@view.ProviderRegistry::empty().with_provider(SchemePartProvider::{ }))
  } else {
    None
  }
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[cw_pack(kw_pack_path, pack)]),
    [],
    extensions=@packs.ExtensionSource(() => {
      @extension.ExtensionSet(name => {
        guard name.as_str() == "team-checks" else { return None }
        Some(Loaded(port))
      })
    }),
    registry?,
  )
  let knowledge = @okf.discover(
    @okf.DocumentSet::of_texts([
      ("notes/index.md", "---\nokf_version: \"0.3\"\n---\n"),
      ("notes/releases/1.5.md", self.document),
    ]),
  )
  let report = plan.validate_with_selections(knowledge, kw_clock()).report()
  guard port.requests is [request] else {
    fail(
      "\{file}: the extension got \{port.requests.length()} requests, not one",
    )
  }
  let request = @json.parse(request) catch {
    _ => fail("\{file}: the request is not a JSON document")
  }
  let findings = report.of_rule(
    @knowledge.RuleName("release-note-fix-has-ticket"),
  )
  let failures = findings.filter(finding => finding.subject is PackSubject(_))
  let result = match failures {
    [] => Findings(findings.map(check_finding_line))
    [failure] => {
      // A reply is all of its findings or none.
      guard findings.length() == 1 else {
        fail("\{file}: the report has a failure and a finding of the reply")
      }
      guard failure.message.strip_prefix(check_fixture_failure_start)
        is Some(cause) else {
        fail("\{file}: the failure has a different start: \{failure.message}")
      }
      Fault(cause.to_owned())
    }
    _ => fail("\{file}: the report has \{failures.length()} failures")
  }
  (request, result)
}

///|
test "check fixtures: the folder has one file for each case" {
  // A name that starts with `.` is a file of the system, such as `.DS_Store`
  // on macOS, and not a fixture. The script of the fixtures skips it too.
  let files = @fs.read_dir(check_fixture_dir)
    .iter()
    .filter(name => !name.has_prefix("."))
    .collect()
  files.sort_by((a, b) => @okf.lexical_compare(a, b))
  @expect.expect(files).to_equal(check_fixture_cases.map(pair => pair.0))
}

///|
test "check fixtures: the rule plan gives the request and the expected result of each fixture" {
  let found : Array[(String, CheckResult)] = []
  let expected : Array[(String, CheckResult)] = []
  let different_requests : Array[String] = []
  for pair in check_fixture_cases {
    let file = pair.0
    let fixture = CheckFixture::parse(
      file,
      @fs.read_file_to_string("\{check_fixture_dir}/\{file}"),
    )
    let (request, result) = fixture.run(file)
    if request != fixture.request {
      different_requests.push(file)
    }
    found.push((file, result))
    expected.push((file, fixture.expected))
  }
  @expect.expect_all(s => {
    s.expect(different_requests).to_equal([])
    for index, result in found {
      s.expect(result).to_equal(expected[index])
    }
  })
}
