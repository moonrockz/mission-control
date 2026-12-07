// Tests of the mapping of a v0.9.0 notes log line that spells its names with
// JSON escapes (CONV-2 of the change `rename-notes-to-comments`).

///|
/// Ana's comment as a line of a v0.9.0 notes log.
fn ana_notes_line() -> String raise {
  @resource.CommentEvent::CommentAdded(
    @resource.Envelope(
      event=@resource.EventId("urn:mc:event:01jf2m00000000000000000002"),
      at=@resource.Timestamp("2026-12-06T14:03:11.250Z"),
      by=@resource.Actor("human:ana@example.org"),
    ),
    @resource.Comment(
      id=@resource.CommentId("urn:mc:comment:01jf2m00000000000000000003"),
      target=OnResource(
        @resource.ResourceId("urn:mc:res:01jf2m00000000000000000000"),
      ),
      body=@resource.CommentBody("Is this step still needed?"),
    ),
  )
  .to_line()
  .replace(old="{\"CommentAdded\":", new="{\"NoteAdded\":")
  .replace(old="\"comment\":{", new="\"note\":{")
  .replace_all(old="urn:mc:comment:", new="urn:mc:note:")
}

///|
test "a v0.9.0 line that spells its names with JSON escapes is mapped" {
  let plain = ana_notes_line()
  let escaped = plain
    .replace(old="\"NoteAdded\"", new="\"\\u004eoteAdded\"")
    .replace_all(old="urn:mc:note:", new="urn\\u003amc:note:")
  assert_false(escaped.contains("NoteAdded"))
  assert_false(escaped.contains("urn:mc:note:"))
  let mapped = @resource.convert_notes_line(escaped)
  assert_eq(mapped, @resource.convert_notes_line(plain))
  assert_true(mapped.contains("\"CommentAdded\""))
  // The reader reads the escaped line as the one event of the plain line.
  let events = @resource.read_comment_log(escaped + "\n").events()
  assert_eq(events.length(), 1)
  assert_eq(events, @resource.read_comment_log(plain + "\n").events())
}

///|
test "a line in the new format with a JSON escape comes back unchanged" {
  let line = "{\"ThreadStateSet\":{\"thread\":\"urn:mc:comment:01jf2m00000000000000000003\",\"note\":\"caf\\u00e9\"}}"
  assert_eq(@resource.convert_notes_line(line), line)
}
