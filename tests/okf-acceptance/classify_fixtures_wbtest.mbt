// The conformance fixtures of the classify call, `kits/contract/v1/classify`.
// `kits/contract/README.md` states the form of a fixture. A guest kit for a
// different language reads the same files.

///|
/// The folder of the fixtures, from the tests module.
let classify_fixture_dir : String = "../kits/contract/v1/classify"

///|
/// The file of each fixture, and the scenario of the capability
/// `okf/extension-classifiers` that it has. A fixture without a scenario of
/// its own has the name of its requirement.
let classify_fixture_cases : Array[(String, String)] = [
  ("empty-list.json", "Reply without a fact"),
  ("key-two-times.json", "Extension classifier reply"),
  ("nesting-over-the-limit.json", "Value that is nested too deep"),
  ("null-value.json", "Extension classifier reply that is not valid"),
  ("origin-in-a-fact-object.json", "Origin in the reply"),
  ("part-that-is-absent.json", "Part that the outline does not have"),
  ("range-outside-its-part.json", "One fact object that is not valid"),
  ("reply-of-the-example.json", "Reply of the example"),
  ("unknown-key.json", "Extension classifier reply that is not valid"),
]

///|
/// The rule pack of each fixture: the classifier of the example, for each
/// document.
let classify_fixture_pack : String =
  #|pack: team-notes
  #|classify:
  #|  - name: release-note-fixes
  #|    extension: team-facts
  #|

///|
/// The start of the value of the fact `classifier-problem` for the rule pack
/// of the fixtures. The cause of the refusal comes after it.
let classify_fixture_problem_start : String = "release-note-fixes in rules/notes.yaml: extension team-facts: "

///|
/// A call port that records each request and gives the reply of a fixture.
priv struct FixturePort {
  reply : Bytes
  requests : Array[String]
}

///|
impl @extension.ExtensionPort for FixturePort with fn call(
  self,
  _export_name,
  request,
) {
  self.requests.push(@utf8.decode_lossy(request))
  self.reply
}

///|
impl @extension.ExtensionPort for FixturePort with fn stop_reason(_self) {
  None
}

///|
/// The result that a fixture expects, or that the rule plan gave.
#derive(Eq, Debug)
priv enum ClassifyResult {
  /// The fixed text of each fact of the classifier, in the order of the view.
  /// A view has its facts as a set, so this is not the order of the reply.
  Facts(Array[String])
  /// The cause of the refusal.
  Fault(String)
}

///|
/// A conformance fixture of the classify call, read from its JSON text.
priv struct ClassifyFixture {
  /// The text of the document that the request is for.
  document : String
  /// The request, as a JSON value.
  request : Json
  reply : Bytes
  expected : ClassifyResult
}

///|
fn ClassifyFixture::parse(
  file : String,
  text : String,
) -> ClassifyFixture raise {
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
    Some({ "Facts": Array(lines), .. }) => {
      let texts = []
      for line in lines {
        guard line is String(line) else {
          fail("\{file}: an expected fact is not a text")
        }
        texts.push(line)
      }
      Facts(texts)
    }
    Some({ "Error": String(cause), .. }) => Fault(cause)
    _ => fail("\{file}: expected has no Facts and no Error")
  }
  { document, request, reply, expected, }
}

///|
/// The fixed text of each fact of a view that is not the fact of a problem.
fn classify_fact_lines(view : @view.ResourceView) -> Array[String] {
  let lines = []
  for fact in view.facts() {
    guard fact.key().as_str() != "classifier-problem" else { continue }
    let target = match fact.target() {
      Whole => "whole"
      Part(key) => key.as_str()
      Within(key, range) => "\{key.as_str()} \{range.start()}-\{range.end()}"
    }
    lines.push("\{target} \{fact.key().as_str()} \"\{fact.value()}\"")
  }
  lines
}

///|
/// The request that the extension gets for the document of the fixture, and
/// the result of the rule plan for the reply of the fixture.
fn ClassifyFixture::run(
  self : ClassifyFixture,
  file : String,
) -> (Json, ClassifyResult) raise {
  let port : FixturePort = { reply: self.reply, requests: [], }
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[
      PackSource(
        @packs.PackLoad::read(
          @packs.PackOrigin("rules/notes.yaml"),
          classify_fixture_pack,
        ),
      ),
    ]),
    [],
    extensions=@packs.ExtensionSource(() => {
      @extension.ExtensionSet(name => {
        guard name.as_str() == "team-facts" else { return None }
        Some(Loaded(port))
      })
    }),
  )
  let knowledge = @okf.discover(
    @okf.DocumentSet::of_texts([
      ("notes/index.md", "---\nokf_version: \"0.3\"\n---\n"),
      ("notes/releases/1.4.md", self.document),
    ]),
  )
  guard knowledge.bundles().iter().head() is Some(bundle) else {
    fail("\{file}: the knowledge has no bundle")
  }
  guard bundle.document(@okf.BundlePath("/releases/1.4.md")) is Some(doc) else {
    fail("\{file}: the bundle does not have the document")
  }
  let view = plan.view_of(bundle, doc).view()
  guard port.requests is [request] else {
    fail(
      "\{file}: the extension got \{port.requests.length()} requests, not one",
    )
  }
  let request = @json.parse(request) catch {
    _ => fail("\{file}: the request is not a JSON document")
  }
  let problems = @packs.classifier_problems_of_view(view)
    .iter()
    .map(pair => pair.0)
    .collect()
  let result = match problems {
    [] => Facts(classify_fact_lines(view))
    [problem] => {
      guard problem.strip_prefix(classify_fixture_problem_start) is Some(cause) else {
        fail("\{file}: the problem has a different start: \{problem}")
      }
      Fault(cause.to_owned())
    }
    _ => fail("\{file}: the view has \{problems.length()} problems")
  }
  (request, result)
}

///|
test "classify fixtures: the folder has one file for each case" {
  // A name that starts with `.` is a file of the system, such as `.DS_Store`
  // on macOS, and not a fixture. The script of the fixtures skips it too.
  let files = @fs.read_dir(classify_fixture_dir)
    .iter()
    .filter(name => !name.has_prefix("."))
    .collect()
  files.sort_by((a, b) => @okf.lexical_compare(a, b))
  @expect.expect(files).to_equal(classify_fixture_cases.map(pair => pair.0))
}

///|
test "classify fixtures: the rule plan gives the request and the expected result of each fixture" {
  let found : Array[(String, ClassifyResult)] = []
  let expected : Array[(String, ClassifyResult)] = []
  let different_requests : Array[String] = []
  for pair in classify_fixture_cases {
    let file = pair.0
    let fixture = ClassifyFixture::parse(
      file,
      @fs.read_file_to_string("\{classify_fixture_dir}/\{file}"),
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
