// The classifier of release notes, which is the example of an extension
// classifier.
//
// A paragraph that starts with a ticket, such as `PAY-1042`, is a fix. The
// guest gives the fact `type: Fix` about the paragraph and the fact `ticket`
// about the range of the ticket. It reads only the view of its request, so
// its reply is a function of the request.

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
/// The view of the request, when the request is the JSON object of a
/// classifier request.
fn request_view() -> Json? {
  let text = @utf8.decode(@guest.request()) catch { _ => return None }
  let json = @json.parse(text) catch { _ => return None }
  field(json, "view")
}

///|
/// The facts of a paragraph: its first line is the line that starts where the
/// paragraph starts.
fn facts_of_paragraph(
  key : String,
  start : Double,
  lines : Array[Json],
) -> Array[Json] {
  for line in lines {
    guard field(line, "start") is Some(Number(line_start, ..)) &&
      line_start == start &&
      field(line, "text") is Some(String(text)) else {
      continue
    }
    guard ticket_length(text) is Some(length) else { return [] }
    return [
      { "part": Json::string(key), "key": "type", "value": "Fix" },
      {
        "part": Json::string(key),
        "start": Json::number(start),
        "end": Json::number(start + length.to_double()),
        "key": "ticket",
        "value": Json::string(text[:length].to_owned()),
      },
    ]
  }
  []
}

///|
/// The facts of a release note. A request without a view is an error that the
/// guest reports.
#export_name("classify_v1")
pub fn classify_v1() -> Int32 {
  guard request_view() is Some(view) else {
    @guest.report_error("the request has no view")
    return 1
  }
  guard field(view, "parts") is Some(Array(parts)) &&
    field(view, "lines") is Some(Array(lines)) else {
    @guest.report_error("the view has no parts or no lines")
    return 1
  }
  let facts : Array[Json] = []
  for part in parts {
    guard field(part, "kind") is Some(String("paragraph")) &&
      field(part, "key") is Some(String(key)) &&
      field(part, "start") is Some(Number(start, ..)) else {
      continue
    }
    facts.append(facts_of_paragraph(key, start, lines))
  }
  let reply : Json = { "facts": Json::array(facts) }
  @guest.reply_text(reply.stringify())
  0
}
