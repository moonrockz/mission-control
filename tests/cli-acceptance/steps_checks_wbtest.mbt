// The steps of the scenarios of extension checks in `kb validate`, and the guests of the
// test double for the extension host of the program.

///|
/// The reply of the guest of the example, `tests/extension-guests/team_checks`: a target
/// that starts with the open ticket `PAY-1042` gets a finding with 2 points, a target that
/// starts with a different ticket gets no finding, and a target that starts with no ticket
/// gets a finding without points.
fn example_check_reply(request : String) -> String {
  let findings : Array[Json] = []
  let parsed = @json.parse(request) catch { _ => Json::null() }
  guard parsed is Object(fields) &&
    fields.get("targets") is Some(Array(targets)) &&
    fields.get("view") is Some(Object(view)) &&
    view.get("parts") is Some(Array(parts)) &&
    view.get("lines") is Some(Array(lines)) else {
    return "{\"findings\":[]}"
  }
  for target in targets {
    guard target is String(key) else { continue }
    for part in parts {
      guard part is Object(part_fields) &&
        part_fields.get("key") is Some(String(part_key)) &&
        part_key == key &&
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
        match ticket_length(text) {
          None =>
            findings.push({
              "part": Json::string(key),
              "message": "the fix names no ticket",
            })
          Some(length) =>
            if text[:length].to_owned() == "PAY-1042" {
              findings.push({
                "part": Json::string(key),
                "message": "PAY-1042 is still open",
                "hint": "Close the ticket or move the fix.",
                "points": "2",
              })
            }
        }
        break
      }
      break
    }
  }
  let reply : Json = { "findings": Json::array(findings) }
  reply.stringify()
}

///|
/// The first target of a check request, or `None` for a request without targets.
fn first_target(request : String) -> String? {
  let parsed = @json.parse(request) catch { _ => Json::null() }
  guard parsed is Object(fields) &&
    fields.get("targets") is Some(Array([String(key), ..])) else {
    return None
  }
  Some(key)
}

///|
/// The reply of a guest to a check request. The text of the module file names the guest.
///
/// - A text that starts with `counting` is a guest that keeps a count in its memory. It gives
///   one finding on the first target, whose message is `call N`, where N is the number of its
///   earlier requests.
/// - Each other text is the guest of the example.
///
/// Each guest reaches the instruction limit for a document with the text `instruction-limit`,
/// and reports the error `ticket table is absent` for a document with the text `guest-error`.
fn check_guest_reply(
  guest : String,
  earlier : Int32,
  request : String,
) -> String raise @extension.ExtensionCallError {
  if request.contains("instruction-limit") {
    raise InstructionLimit
  }
  if request.contains("guest-error") {
    raise Guest(@extension.GuestMessage("ticket table is absent"))
  }
  if guest.has_prefix("counting") {
    return match first_target(request) {
      Some(key) =>
        "{\"findings\":[{\"part\":\"\{key}\",\"message\":\"call \{earlier}\"}]}"
      None => "{\"findings\":[{\"message\":\"call \{earlier}\"}]}"
    }
  }
  example_check_reply(request)
}

///|
/// The finding records of a command, by the text of the finding.
fn finding_records(
  o : @command.Outcome,
) -> Array[(String, @output.FindingRecord)] raise {
  let texts = finding_texts(o)
  let found = records_of(o).filter_map(record => {
    match record {
      Finding(finding) => Some(finding)
      _ => None
    }
  })
  texts.mapi((index, text) => (text, found[index]))
}

///|
fn configure_check_steps(world : CliWorld, setup : @moonspec.Setup) -> Unit {
  setup.then0("the extension gets no check request", () => {
    guard world.side_effects() is Some(found) else { return }
    @expect.expect(found.check_requests).to_equal([])
  })
  // Each request has the text of its document, so the first words of a release note name
  // its request. The list is in the order of the calls.
  setup.then1(
    "the extension gets one check request for each of the release notes {string}",
    (list : String) => {
      guard world.side_effects() is Some(found) else { return }
      let notes = items(list)
      let asked = found.check_requests.map(request => {
        notes
        .iter()
        .find_first(first_words => request.contains(first_words + " "))
        .unwrap_or("a different document")
      })
      @expect.expect(asked).to_equal(notes)
    },
  )
  setup.then2("the finding {string} has the hint {string}", (
    finding : String,
    text : String,
  ) => {
    guard world.result() is Some(o) else { return }
    let hints = finding_records(o)
      .filter(pair => pair.0 == finding)
      .map(pair => pair.1.hint)
    @expect.expect(hints).to_equal([Some(text)])
  })
  setup.then2("the finding {string} has the line {int}", (
    finding : String,
    line : Int32,
  ) => {
    guard world.result() is Some(o) else { return }
    let lines = finding_records(o)
      .filter(pair => pair.0 == finding)
      .map(pair => pair.1.line)
    @expect.expect(lines).to_equal([Some(line)])
  })
}
