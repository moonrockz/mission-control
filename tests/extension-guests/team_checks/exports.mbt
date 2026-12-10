// The check of the fixes of a release note, which is the example of an
// extension check.
//
// The rule `release-note-fix-has-ticket` selects the fixes of a release note,
// and the request has their part keys as its targets. The guest reads the
// first line of each target. A fix that names no ticket gets a finding. A fix
// that names a ticket that is still open gets a finding with a hint and 2
// points, which is less than the weight of the rule. The guest reads only its
// request, so its reply is a function of the request.

///|
/// The tickets that are still open. An extension of a team asks its ticket
/// system. The guest of the example has a fixed list, so its reply does not
/// change with the time or the network.
let open_tickets : ReadOnlyArray[String] = ["PAY-1042"]

///|
fn field(json : Json, key : String) -> Json? {
  match json {
    Object(fields) => fields.get(key)
    _ => None
  }
}

///|
/// The length of the ticket at the start of a line, or `None` for a line that
/// starts with no ticket. A ticket is two to ten capital letters, a hyphen
/// and one to nine digits, before a space or the end of the line.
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
/// The request, when it is a JSON document.
fn request_json() -> Json? {
  let text = @utf8.decode(@guest.request()) catch { _ => return None }
  let json = @json.parse(text) catch { _ => return None }
  Some(json)
}

///|
/// The text of each line of the view, by the place where the line starts. The
/// guest reads the lines one time, so the work of a request grows with its
/// size, and not with the number of its targets times the number of its
/// lines.
fn line_texts(lines : Array[Json]) -> Map[Double, String] {
  let texts : Map[Double, String] = Map([])
  for line in lines {
    guard field(line, "start") is Some(Number(start, ..)) &&
      field(line, "text") is Some(String(text)) &&
      !texts.contains(start) else {
      continue
    }
    texts[start] = text
  }
  texts
}

///|
/// The place where each part with a range of text starts, by the key of the
/// part. A part with a selector in a named scheme has no place.
fn part_starts(parts : Array[Json]) -> Map[String, Double] {
  let starts : Map[String, Double] = Map([])
  for part in parts {
    guard field(part, "key") is Some(String(key)) &&
      field(part, "start") is Some(Number(start, ..)) else {
      continue
    }
    starts[key] = start
  }
  starts
}

///|
/// The finding of a target, from its first line: `None` for a fix that names
/// a ticket that is not open.
fn finding_of_target(key : String, first_line : String) -> Json? {
  guard ticket_length(first_line) is Some(length) else {
    return Some({
      "part": Json::string(key),
      "message": "the fix names no ticket",
    })
  }
  let ticket = first_line[:length].to_owned()
  guard open_tickets.contains(ticket) else { return None }
  Some({
    "part": Json::string(key),
    "message": Json::string("\{ticket} is still open"),
    "hint": "Close the ticket or move the fix.",
    "points": "2",
  })
}

///|
/// The findings for the targets of a request. A request without a view or
/// without targets is an error that the guest reports: the rule of the
/// example has a part selector, so each of its requests has targets.
#export_name("check_v1")
pub fn check_v1() -> Int32 {
  guard request_json() is Some(request) else {
    @guest.report_error("the request is not a JSON document")
    return 1
  }
  guard field(request, "view") is Some(view) else {
    @guest.report_error("the request has no view")
    return 1
  }
  guard field(request, "targets") is Some(Array(targets)) else {
    @guest.report_error("the request has no targets")
    return 1
  }
  guard field(view, "parts") is Some(Array(parts)) &&
    field(view, "lines") is Some(Array(lines)) else {
    @guest.report_error("the view has no parts or no lines")
    return 1
  }
  let texts = line_texts(lines)
  let starts = part_starts(parts)
  let findings : Array[Json] = []
  for target in targets {
    guard target is String(key) &&
      starts.get(key) is Some(start) &&
      texts.get(start) is Some(first_line) else {
      continue
    }
    if finding_of_target(key, first_line) is Some(finding) {
      findings.push(finding)
    }
  }
  let reply : Json = { "findings": Json::array(findings) }
  @guest.reply_text(reply.stringify())
  0
}
