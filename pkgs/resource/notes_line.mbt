// The mapping of a line of the v0.9.0 notes log to the comment log (CONV-2 of
// the change `rename-notes-to-comments`). The conversion of the server and the
// comment log reader use it. The writer never writes the old names.

///|
/// The identifier prefix of a comment of v0.9.0.
let notes_urn_prefix : String = "urn:mc:note:"

///|
/// The identifier prefix of a comment.
let comments_urn_prefix : String = "urn:mc:comment:"

///|
/// The value with the comment prefix, when it is a string with the v0.9.0
/// prefix.
fn renamed_note_urn(value : Json) -> Json? {
  guard value is String(text) else { return None }
  guard text.strip_prefix(notes_urn_prefix) is Some(rest) else { return None }
  Some(Json::string(comments_urn_prefix + rest.to_owned()))
}

///|
/// Maps a line of a v0.9.0 notes log to a line of the comment log.
///
/// A `NoteAdded` event with an object field `note` and no field `comment`
/// becomes `CommentAdded` with the field `comment`, and the prefix
/// `urn:mc:note:` of `comment.id` and of a string `comment.target` becomes
/// `urn:mc:comment:`. A `ThreadStateSet` event whose `thread` has the old
/// prefix gets the new prefix. Each other field and value stays, in its order,
/// also a field that the typed event does not keep. Each other line comes back
/// unchanged: a line in the new format, a damaged line, and a line that the
/// mapping cannot change without a loss.
pub fn convert_notes_line(line : String) -> String {
  // Only a line with one of the old names can change. A JSON escape can spell
  // a name with other characters, such as `NoteAdded`, so a line with an
  // escape is parsed too.
  guard line.contains("NoteAdded") ||
    line.contains(notes_urn_prefix) ||
    line.contains("\\u") else {
    return line
  }
  let json = @json.parse(line[:]) catch { _ => return line }
  guard json is Object(outer) && outer.length() == 1 else { return line }
  let (name, value) = outer.iter().collect()[0]
  guard value is Object(fields) else { return line }
  match name {
    "NoteAdded" => {
      guard fields.get("note") is Some(Object(note)) &&
        !fields.contains("comment") else {
        return line
      }
      let comment : Map[String, Json] = Map([])
      for key, item in note {
        comment[key] = if key == "id" || key == "target" {
          renamed_note_urn(item).unwrap_or(item)
        } else {
          item
        }
      }
      let event : Map[String, Json] = Map([])
      for key, item in fields {
        if key == "note" {
          event["comment"] = Json::object(comment)
        } else {
          event[key] = item
        }
      }
      Json::object({ "CommentAdded": Json::object(event) }).stringify()
    }
    "ThreadStateSet" => {
      guard fields.get("thread") is Some(thread) &&
        renamed_note_urn(thread) is Some(renamed) else {
        return line
      }
      let event : Map[String, Json] = Map([])
      for key, item in fields {
        event[key] = if key == "thread" { renamed } else { item }
      }
      Json::object({ "ThreadStateSet": Json::object(event) }).stringify()
    }
    _ => line
  }
}
