// Laws of `convert_notes_line`, the mapping of a v0.9.0 notes log line to the
// comment log (CONV-2 and CONV-3 of the change `rename-notes-to-comments`).

///|
/// The value with the v0.9.0 prefix, when it is a string with the comment
/// prefix.
fn old_urn(value : Json) -> Json {
  match value {
    String(text) =>
      match text.strip_prefix("urn:mc:comment:") {
        Some(rest) => Json::string("urn:mc:note:" + rest.to_owned())
        None => value
      }
    _ => value
  }
}

///|
/// The v0.9.0 JSON of a comment log line: the reverse of the mapping, with an
/// extra field in the event and in the payload that the typed event does not
/// keep.
fn notes_json(line : String) -> Json {
  let json = @json.parse(line[:]) catch { _ => abort("a canonical line") }
  guard json is Object(outer) else { abort("an event object") }
  let (name, value) = outer.iter().collect()[0]
  guard value is Object(fields) else { abort("event fields") }
  let event : Map[String, Json] = Map([])
  for key, item in fields {
    match (name, key, item) {
      ("CommentAdded", "comment", Object(comment)) => {
        let note : Map[String, Json] = Map([])
        for field, value in comment {
          note[field] = if field == "id" || field == "target" {
            old_urn(value)
          } else {
            value
          }
        }
        note["x-extension"] = Json::string("kept")
        event["note"] = Json::object(note)
      }
      ("ThreadStateSet", "thread", _) => event[key] = old_urn(item)
      _ => event[key] = item
    }
  }
  event["x-extension"] = Json::boolean(true)
  let old_name = if name == "CommentAdded" { "NoteAdded" } else { name }
  Json::object(Map([(old_name, Json::object(event))]))
}

///|
/// The JSON of a mapped line, with the two extra fields of `notes_json`.
fn expected_json(line : String) -> Json {
  let json = @json.parse(line[:]) catch { _ => abort("a canonical line") }
  guard json is Object(outer) else { abort("an event object") }
  let (name, value) = outer.iter().collect()[0]
  guard value is Object(fields) else { abort("event fields") }
  let event : Map[String, Json] = Map([])
  for key, item in fields {
    match (key, item) {
      ("comment", Object(comment)) => {
        let copy : Map[String, Json] = Map([])
        for field, value in comment {
          copy[field] = value
        }
        copy["x-extension"] = Json::string("kept")
        event[key] = Json::object(copy)
      }
      _ => event[key] = item
    }
  }
  event["x-extension"] = Json::boolean(true)
  Json::object(Map([(name, Json::object(event))]))
}

///|
/// The events of one seed: a range comment whose body contains an old
/// identifier, a reply, and a state of the thread.
fn notes_line_events(seed : UInt32) -> Array[@resource.CommentEvent] {
  let resource = resource_id(seed, 0)
  let root = comment_id(seed, 0)
  let quote = @text.select(@text.document_text("A🚀B\nnote"), range(1, 3)) catch {
    _ => abort("a valid range")
  }
  [
    comment_event(
      seed,
      0,
      OnRange(source=resource, selectors=quote),
      comment=root,
      body="See urn:mc:note:01jf2m00000000000000000009 and \"urn:mc:comment:x\".",
    ),
    comment_event(seed, 1, OnComment(root), comment=comment_id(seed, 1)),
    comment_event(seed, 2, OnResource(resource), comment=comment_id(seed, 2)),
    @resource.CommentEvent::ThreadStateSet(
      envelope(seed, 3),
      thread=root,
      state=Resolved,
    ),
  ]
}

///|
test "law: a v0.9.0 line maps to the comment line with only the names changed" {
  @expect.for_all(
    (seed : UInt32) => {
      for event in notes_line_events(seed) {
        let line = event.to_line()
        let old = notes_json(line).stringify()
        let mapped = @resource.convert_notes_line(old)
        let parsed = @json.parse(mapped[:]) catch { _ => abort("mapped JSON") }
        @expect.expect_all(s => {
          // Each field stays, also the extensions, and the body text with an old
          // identifier does not change.
          s.expect(parsed).to_equal(expected_json(line))
          // The mapping of a mapped line is the mapped line.
          s.expect(@resource.convert_notes_line(mapped)).to_equal(mapped)
          // The reader reads the old line as the event.
          s
          .expect(@resource.read_comment_log(old + "\n").events())
          .to_equal(@resource.read_comment_log(line + "\n").events())
        })
      }
    },
    count=200,
    max_size=20,
    max_shrinks=20,
    seed=0xa226_0011UL,
  )
}

///|
test "law: a line that is not a v0.9.0 event comes back unchanged" {
  @expect.for_all(
    (seed : UInt32) => {
      let lines : Array[String] = []
      for event in notes_line_events(seed) {
        let line = event.to_line()
        lines.push(line)
        let old = notes_json(line).stringify()
        // Each cut of an old line is damaged JSON.
        lines.push(old[:pick(seed, old.length() - 1)].to_owned())
      }
      let first = notes_json(notes_line_events(seed)[0].to_line())
      guard first is Object(outer) &&
        outer.get("NoteAdded") is Some(Object(fields)) else {
        abort("a NoteAdded line")
      }
      // A `comment` field next to `note` would collide with the new name.
      let collision = fields.copy()
      collision["comment"] = Json::string("an extension of v0.9.0")
      lines.push(
        Json::object(Map([("NoteAdded", Json::object(collision))])).stringify(),
      )
      // A `NoteAdded` with no `note` object is damaged.
      lines.push("{\"NoteAdded\":{}}")
      lines.push(
        "{\"NoteAdded\":{\"note\":\"urn:mc:note:01jf2m00000000000000000003\"}}",
      )
      lines.push("[\"NoteAdded\",\"urn:mc:note:01jf2m00000000000000000003\"}]")
      lines.push(
        "{\"NoteAdded\":{\"note\":{}},\"ThreadStateSet\":{\"thread\":\"urn:mc:note:a\"}}",
      )
      @expect.expect_all(s => {
        for line in lines {
          s.expect(@resource.convert_notes_line(line)).to_equal(line)
        }
      })
    },
    count=200,
    max_size=20,
    max_shrinks=20,
    seed=0xa226_0012UL,
  )
}

///|
test "law: a raw v0.9.0 line and its mapped line read as one event with no problem" {
  @expect.for_all(
    (seed : (UInt32, UInt32)) => {
      let events = notes_line_events(seed.0)
      let lines : Array[String] = []
      for event in events {
        let line = event.to_line()
        lines.push(line)
        lines.push(notes_json(line).stringify())
      }
      let text = permute(lines, seed.1).join("\n") + "\n"
      let read = @resource.read_comment_log(text)
      let sorted = events.copy()
      sorted.sort_by_key(event => event.event_id())
      @expect.expect_all(s => {
        s.expect(read.events()).to_equal(ReadOnlyArray::from_array(sorted))
        s.expect(read.problems().length()).to_equal(0)
      })
    },
    count=200,
    max_size=20,
    max_shrinks=20,
    seed=0xa226_0013UL,
  )
}
