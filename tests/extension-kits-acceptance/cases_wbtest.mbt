// The cases of the example extension `release-notes`,
// `kits/examples/release-notes/cases`. One set of cases tests the module of
// each language. `kits/examples/release-notes/cases/README.md` states the
// form of a case.

///|
/// The folder of the cases, from the tests module.
let cases_dir : String = "../kits/examples/release-notes/cases"

///|
/// What a case expects from its call.
priv enum Expected {
  /// The reply, as a JSON value.
  Reply(Json)
  /// A text that the message of the error of the guest has.
  GuestError(String)
}

///|
/// One call of an export of the example, with the result that each module
/// gives.
priv struct Case {
  /// The name of the file without its ending.
  name : String
  /// The function of the export: `outline`, `classify` or `check`.
  function : String
  /// The Markdown text of the document of a classify or check request.
  document : String?
  request : Json
  expected : Expected
}

///|
fn Case::parse(name : String, text : String) -> Case raise {
  let json = @json.parse(text) catch {
    _ => fail("\{name}: the case is not a JSON document")
  }
  guard json is Object(fields) else {
    fail("\{name}: the case is not an object")
  }
  for key, _ in fields {
    guard key is ("export" | "document" | "request" | "reply" | "error") else {
      fail("\{name}: the case has the key \{key}")
    }
  }
  let function = match fields.get("export") {
    Some(String("outline_v1")) => "outline"
    Some(String("classify_v1")) => "classify"
    Some(String("check_v1")) => "check"
    _ => fail("\{name}: the case names no export of the contract")
  }
  let document = match (function, fields.get("document")) {
    ("outline", None) => None
    ("outline", Some(_)) =>
      fail("\{name}: an outline case has its text in the request")
    (_, Some(String(document))) => Some(document)
    _ => fail("\{name}: the case has no text of a document")
  }
  guard fields.get("request") is Some(request) else {
    fail("\{name}: the case has no request")
  }
  let expected = match (fields.get("reply"), fields.get("error")) {
    (Some(reply), None) => Reply(reply)
    (None, Some(String(message))) => GuestError(message)
    _ => fail("\{name}: the case needs reply or error, and not the two")
  }
  { name, function, document, request, expected, }
}

///|
/// The cases of the folder, in the order of their names.
fn read_cases() -> Array[Case] raise {
  // A name that starts with `.` is a file of the system, and not a case.
  let files = @fs.read_dir(cases_dir)
    .iter()
    .filter(name => !name.has_prefix("."))
    .collect()
  files.sort()
  let cases = []
  for file in files {
    guard file.has_suffix(".json") else { continue }
    let name = file[:file.length() - 5].to_owned()
    cases.push(
      Case::parse(name, @fs.read_file_to_string("\{cases_dir}/\{file}")),
    )
  }
  cases
}

///|
/// The case with this name.
fn case_named(cases : ArrayView[Case], name : String) -> Case raise {
  for item in cases {
    if item.name == name {
      return item
    }
  }
  fail("no case has the name \{name}")
}

///|
/// The outline and the text of the Markdown document of a classify or check
/// case.
fn Case::document_outline(
  self : Case,
) -> (@view.Outline, @text.DocumentText) raise {
  guard self.document is Some(document) else {
    fail("\{self.name}: the case has no text of a document")
  }
  let text = @text.document_text(document)
  let outline = @markdown.MarkdownProvider().outline(text) catch {
    _ => fail("\{self.name}: the document has no outline")
  }
  (outline, text)
}

///|
/// Reads a reply with the reader of Mission Control for the export of the
/// case. `Err` has the message of the reader.
fn Case::read_reply(
  self : Case,
  reply : BytesView,
) -> Result[Unit, String] raise {
  match self.function {
    "outline" => {
      guard self.request is { "text": String(text), .. } else {
        fail("\{self.name}: the request has no text")
      }
      try
        @extension.read_outline_reply(reply, @text.document_text(text))
      catch {
        error => Err(@extension.describe_outline_reply_error(error))
      } noraise {
        _ => Ok(())
      }
    }
    "classify" => {
      let (outline, text) = self.document_outline()
      let limits = @packs.RegoClassifierLimits() catch {
        _ => fail("the default limits of a classifier are valid")
      }
      try @packs.read_classify_reply(reply, outline, text, limits) catch {
        error => Err(error.message())
      } noraise {
        _ => Ok(())
      }
    }
    _ => {
      let (outline, text) = self.document_outline()
      let targets : Array[@view.PartKey]? = match self.request {
        { "targets": Array(keys), .. } => {
          let targets = []
          for key in keys {
            guard key is String(key) else {
              fail("\{self.name}: a target is not a text")
            }
            targets.push(
              @view.PartKey(key) catch {
                _ => fail("\{self.name}: a target is not a part key")
              },
            )
          }
          Some(targets)
        }
        _ => None
      }
      try
        @packs.read_check_reply(
          reply,
          outline,
          text,
          targets?=targets.map(keys => keys[:]),
        )
      catch {
        error => Err(error.message())
      } noraise {
        _ => Ok(())
      }
    }
  }
}

///|
test "Example cases: the folder has a case for each export, for a character outside the basic plane, for an empty text and for an error of a handler" {
  let cases = read_cases()
  for function in ["outline", "classify", "check"] {
    @expect.expect(cases.iter().any(item => item.function == function)).to_equal(
      true,
    )
  }
  @expect.expect(
    cases
    .iter()
    .any(item => {
      item.request is { "text": String(text), .. } && text.contains("😀")
    }),
  ).to_equal(true)
  @expect.expect(
    cases.iter().any(item => item.request is { "text": String(""), .. }),
  ).to_equal(true)
  @expect.expect(cases.iter().any(item => item.expected is GuestError(_))).to_equal(
    true,
  )
}

///|
test "Example cases: each expected reply passes the reader of Mission Control for its export" {
  // One list of the refused replies, so that a failure names each bad case.
  let refused : Array[String] = []
  for item in read_cases() {
    guard item.expected is Reply(reply) else { continue }
    if item.read_reply(@utf8.encode(reply.stringify())) is Err(message) {
      refused.push("\{item.name}: \{message}")
    }
  }
  @expect.expect(refused).to_equal([])
}

///|
test "Example cases: two JSON values with a different order of their keys are equal" {
  let first : Json = @json.parse(
    "{\"a\": 1, \"b\": [{\"c\": \"x\", \"d\": 2}]}",
  )
  let second : Json = @json.parse(
    "{\"b\": [{\"d\": 2, \"c\": \"x\"}], \"a\": 1}",
  )
  @expect.expect(first == second).to_equal(true)
}
