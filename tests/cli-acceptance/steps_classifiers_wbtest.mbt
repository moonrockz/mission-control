// The steps of the scenarios of extension classifiers in `kb validate`, and the guests of
// the test double for the extension host of the program.

///|
/// The length of the ticket at the start of a line, or `None` for a line that starts with no
/// ticket. A ticket is two to ten capital letters, a hyphen and one to nine digits, before a
/// space or the end of the line.
fn ticket_length(line : String) -> Int32? {
  let length = line.length()
  let mut index = 0
  while index < length &&
        line.code_unit_at(index) >= 'A' &&
        line.code_unit_at(index) <= 'Z' {
    index += 1
  }
  guard index >= 2 &&
    index <= 10 &&
    index < length &&
    line.code_unit_at(index) == '-' else {
    return None
  }
  index += 1
  let first_digit = index
  while index < length &&
        line.code_unit_at(index) >= '0' &&
        line.code_unit_at(index) <= '9' {
    index += 1
  }
  let digits = index - first_digit
  guard digits >= 1 && digits <= 9 else { return None }
  guard index == length || line.code_unit_at(index) == ' ' else { return None }
  Some(index)
}

///|
/// The reply of the guest of the example, `tests/extension-guests/team_facts`: a paragraph
/// that starts with a ticket gets the fact `type: Fix`, and the range of the ticket gets the
/// fact `ticket`.
fn example_guest_reply(request : String) -> String {
  let facts : Array[Json] = []
  let parsed = @json.parse(request) catch { _ => Json::null() }
  guard parsed is Object(fields) &&
    fields.get("view") is Some(Object(view)) &&
    view.get("parts") is Some(Array(parts)) &&
    view.get("lines") is Some(Array(lines)) else {
    return "{\"facts\":[]}"
  }
  for part in parts {
    guard part is Object(part_fields) &&
      part_fields.get("kind") is Some(String("paragraph")) &&
      part_fields.get("key") is Some(String(key)) &&
      part_fields.get("start") is Some(Number(start, ..)) else {
      continue
    }
    for line in lines {
      guard line is Object(line_fields) &&
        line_fields.get("start") is Some(Number(line_start, ..)) &&
        line_start == start &&
        line_fields.get("text") is Some(String(text)) else {
        continue
      }
      if ticket_length(text) is Some(length) {
        facts.push({ "part": Json::string(key), "key": "type", "value": "Fix" })
        facts.push({
          "part": Json::string(key),
          "start": Json::number(start),
          "end": Json::number(start + length.to_double()),
          "key": "ticket",
          "value": Json::string(text[:length].to_owned()),
        })
      }
      break
    }
  }
  let reply : Json = { "facts": Json::array(facts) }
  reply.stringify()
}

///|
/// The reply of a guest to a classifier request. The text of the module file names the guest.
///
/// - A text that starts with `counting` is a guest that keeps a count in its memory. It gives
///   one fact about the part `call-N`, where N is the number of its earlier requests. A view
///   has no such part, so the message of the finding for the reply has the number.
/// - Each other text is the guest of the example.
///
/// Each guest reaches the instruction limit for a document with the text `instruction-limit`.
fn classifier_guest_reply(
  guest : String,
  earlier : Int32,
  request : String,
) -> String raise @extension.ExtensionCallError {
  if request.contains("instruction-limit") {
    raise InstructionLimit
  }
  if guest.has_prefix("counting") {
    return "{\"facts\":[{\"part\":\"call-\{earlier}\",\"key\":\"type\",\"value\":\"Fix\"}]}"
  }
  example_guest_reply(request)
}

///|
/// The index of a bundle of these scenarios.
fn bundle_index(name : String) -> String {
  "---\nokf_version: \"0.3\"\ntitle: \{name}\ndescription: The release notes of \{name}\n---\n"
}

///|
/// A release note with one paragraph under `Fixes`, which starts with the words that the
/// scenario gives.
fn release_note(first_words : String) -> String {
  "---\ntype: Release Note\ntitle: Release\ndescription: A release\n---\n## Fixes\n\n\{first_words} No crash on start.\n"
}

///|
/// The message of each finding of a command, by the text of the finding.
fn finding_messages(o : @command.Outcome) -> Array[(String, String)] raise {
  let texts = finding_texts(o)
  let messages = records_of(o).filter_map(record => {
    match record {
      Finding(finding) => Some(finding.message)
      _ => None
    }
  })
  texts.mapi((index, text) => (text, messages[index]))
}

///|
fn configure_classifier_steps(
  world : CliWorld,
  setup : @moonspec.Setup,
) -> Unit {
  setup.given1("the bundle {string}", (bundle : String) => {
    world.files.push(("w/\{bundle}/index.md", bundle_index(bundle)))
  })
  setup.given3(
    "the release note {string} of the bundle {string} starts with {string}",
    (name : String, bundle : String, first_words : String) => {
      world.files.push(
        ("w/\{bundle}/releases/\{name}.md", release_note(first_words)),
      )
    },
  )
  setup.then2(
    "the command reads the content of the file {string} {int} times",
    (path : String, times : Int32) => {
      guard world.side_effects() is Some(found) else { return }
      @expect.expect(found.reads.get(path).unwrap_or(0), label=path).to_equal(
        times,
      )
    },
  )
  setup.then1("the extension host of the program gets {int} modules", (
    count : Int32,
  ) => {
    guard world.side_effects() is Some(found) else { return }
    @expect.expect(found.loads).to_equal(count)
  })
  setup.then0("the extension gets no classifier request", () => {
    guard world.side_effects() is Some(found) else { return }
    @expect.expect(found.requests).to_equal([])
  })
  // Each request has the text of its document, so the first words of a release note name
  // its request. The list is in the order of the calls.
  setup.then1(
    "the extension gets one classifier request for each of the release notes {string}",
    (list : String) => {
      guard world.side_effects() is Some(found) else { return }
      let notes = items(list)
      let asked = found.requests.map(request => {
        notes
        .iter()
        .find_first(first_words => request.contains(first_words + " "))
        .unwrap_or("a different document")
      })
      @expect.expect(asked).to_equal(notes)
    },
  )
  setup.then1("the extension gets the classifier requests:", (
    doc : @moonspec.DocString,
  ) => {
    guard world.side_effects() is Some(found) else { return }
    let expected = doc.content
      .split("\n")
      .map(line => line.to_owned())
      .filter(line => !line.is_empty())
      .collect()
    @expect.expect(found.requests).to_equal(expected)
  })
  setup.then2("the finding {string} has the message {string}", (
    finding : String,
    text : String,
  ) => {
    guard world.result() is Some(o) else { return }
    let messages = finding_messages(o)
      .filter(pair => pair.0 == finding)
      .map(pair => pair.1)
    @expect.expect(messages).to_equal([text])
  })
  setup.then2("the finding {string} mentions {string}", (
    finding : String,
    text : String,
  ) => {
    guard world.result() is Some(o) else { return }
    let messages = finding_messages(o)
      .filter(pair => pair.0 == finding)
      .map(pair => pair.1)
    guard messages is [message] else {
      fail("the report has \{messages.length()} findings `\{finding}`")
    }
    @expect.expect(message.contains(text), label=message).to_equal(true)
  })
  setup.then2("the report has {int} findings of the rule {string}", (
    count : Int32,
    rule : String,
  ) => {
    guard world.result() is Some(o) else { return }
    let found = finding_texts(o).filter(text => {
      text.split(" ").map(word => word.to_owned()).collect() is [_, name, ..] &&
      name == rule
    })
    @expect.expect(found.length(), label=found.join(" | ")).to_equal(count)
  })
}
