// The JSON lines of the two logs. Each line is one event in the union
// encoding: an object with one key, the name of the event. The `comment` value is
// a W3C Web Annotation, which has its own `type` fields; that format requires
// them, so it is the one exception to the union encoding rule.

///|
priv suberror DecodeFault {
  Fault(LineFault)
}

///|
fn rule_broken(detail : String) -> DecodeFault {
  Fault(RuleBroken(detail))
}

///|
fn field(object : Map[String, Json], key : String) -> Json raise DecodeFault {
  match object.get(key) {
    Some(value) => value
    None => raise rule_broken("the field \{key} is missing")
  }
}

///|
fn string_field(
  object : Map[String, Json],
  key : String,
) -> String raise DecodeFault {
  match field(object, key) {
    String(text) => text
    _ => raise rule_broken("the field \{key} is not a string")
  }
}

///|
fn optional_string_field(
  object : Map[String, Json],
  key : String,
) -> String raise DecodeFault {
  match object.get(key) {
    None => ""
    Some(String(text)) => text
    Some(_) => raise rule_broken("the field \{key} is not a string")
  }
}

///|
fn int_field(
  object : Map[String, Json],
  key : String,
) -> Int32 raise DecodeFault {
  match field(object, key) {
    Number(value, ..) if value == value.floor() &&
      value >= -2147483648.0 &&
      value <= 2147483647.0 => value.to_int()
    _ => raise rule_broken("the field \{key} is not an integer")
  }
}

///|
fn object_field(
  object : Map[String, Json],
  key : String,
) -> Map[String, Json] raise DecodeFault {
  match field(object, key) {
    Object(value) => value
    _ => raise rule_broken("the field \{key} is not an object")
  }
}

///|
fn[T] parsed(what : String, parse : () -> T raise) -> T raise DecodeFault {
  parse() catch {
    _ => raise rule_broken("the value of \{what} is not valid")
  }
}

///|
fn json_int(value : Int32) -> Json {
  Json::number(value.to_double())
}

///|
fn envelope_fields(envelope : Envelope) -> Map[String, Json] {
  {
    "event": Json::string(envelope.event.to_text()),
    "v": json_int(record_version),
    "at": Json::string(envelope.at.to_text()),
    "by": Json::string(envelope.by.to_text()),
  }
}

///|
fn decode_envelope(object : Map[String, Json]) -> Envelope raise DecodeFault {
  let event = parsed("event", () => EventId(string_field(object, "event")))
  {
    event,
    at: parsed("at", () => Timestamp(string_field(object, "at"))),
    by: parsed("by", () => Actor(string_field(object, "by"))),
  }
}

///|
fn state_json(state : ThreadState) -> Json {
  match state {
    Open => Json::string("Open")
    Resolved => Json::string("Resolved")
  }
}

///|
fn target_json(target : CommentTarget) -> Json {
  match target {
    OnResource(resource) => Json::string(resource.to_text())
    OnComment(comment) => Json::string(comment.to_text())
    OnPreview(source~, preview~, selectors~) => {
      let fields : Map[String, Json] = {
        "type": Json::string("SpecificResource"),
        "source": Json::string(source.to_text()),
        "preview": preview.json(),
      }
      if selectors is Some(range) {
        fields["selector"] = selector_json(range)
      }
      Json::object(fields)
    }
    OnRange(source~, selectors~) =>
      Json::object({
        "type": Json::string("SpecificResource"),
        "source": Json::string(source.to_text()),
        "selector": selector_json(selectors),
      })
  }
}

///|
fn selector_json(selectors : @text.RangeSelectors) -> Json {
  let quote = selectors.quote()
  let selector_list : Array[Json] = [
    Json::object({
      "type": Json::string("TextQuoteSelector"),
      "exact": Json::string(quote.exact()),
      "prefix": Json::string(quote.prefix()),
      "suffix": Json::string(quote.suffix()),
    }),
  ]
  if selectors.position() is Some(position) {
    selector_list.push(
      Json::object({
        "type": Json::string("TextPositionSelector"),
        "start": json_int(position.start()),
        "end": json_int(position.end()),
      }),
    )
  }
  Json::array(selector_list)
}

///|
/// The W3C Web Annotation JSON of a comment, without a `@context`.
pub fn comment_json(comment : Comment) -> Json {
  let motivation = match comment.target {
    OnComment(_) => "replying"
    _ => "commenting"
  }
  Json::object({
    "type": Json::string("Annotation"),
    "id": Json::string(comment.id.to_text()),
    "motivation": Json::string(motivation),
    "target": target_json(comment.target),
    "body": Json::object({
      "type": Json::string("TextualBody"),
      "format": Json::string("text/markdown"),
      "value": Json::string(comment.body.to_text()),
    }),
  })
}

///|
fn decode_selectors(
  target : Map[String, Json],
) -> @text.RangeSelectors raise DecodeFault {
  let selectors = match field(target, "selector") {
    Array(items) => items
    Object(_) as one => [one]
    _ => raise rule_broken("the field selector is not a list")
  }
  let mut quote : @text.TextQuote? = None
  let mut position : @text.TextRange? = None
  for selector in selectors {
    guard selector is Object(selector) else {
      raise rule_broken("a selector is not an object")
    }
    match selector.get("type") {
      Some(String("TextQuoteSelector")) if quote is None =>
        quote = Some(
          parsed("the text quote selector", () => {
            @text.TextQuote(
              exact=string_field(selector, "exact"),
              prefix=optional_string_field(selector, "prefix"),
              suffix=optional_string_field(selector, "suffix"),
            )
          }),
        )
      Some(String("TextPositionSelector")) if position is None =>
        position = Some(
          parsed("the text position selector", () => {
            @text.TextRange(
              start=int_field(selector, "start"),
              end=int_field(selector, "end"),
            )
          }),
        )
      // The reader ignores a selector of a type that it does not know.
      _ => ()
    }
  }
  guard quote is Some(quote) else {
    raise rule_broken("the target has no TextQuoteSelector")
  }
  match position {
    Some(position) => @text.RangeSelectors(quote~, position~)
    None => @text.RangeSelectors(quote~)
  }
}

///|
fn decode_comment(object : Map[String, Json]) -> Comment raise DecodeFault {
  guard object.get("type") is Some(String("Annotation")) else {
    raise rule_broken("the comment is not of type Annotation")
  }
  let id = parsed("id", () => CommentId(string_field(object, "id")))
  let motivation = string_field(object, "motivation")
  let target = match field(object, "target") {
    String(text) if motivation == "commenting" =>
      OnResource(parsed("target", () => ResourceId(text)))
    String(text) if motivation == "replying" =>
      OnComment(parsed("target", () => CommentId(text)))
    Object(target) if motivation == "commenting" => {
      guard target.get("type") is Some(String("SpecificResource")) else {
        raise rule_broken("the target is not of type SpecificResource")
      }
      let source = parsed("source", () => {
        ResourceId(string_field(target, "source"))
      })
      if target.contains("preview") {
        let preview = decode_preview(object_field(target, "preview"))
        let selectors = if target.contains("selector") {
          Some(decode_selectors(target))
        } else {
          None
        }
        OnPreview(source~, preview~, selectors~)
      } else {
        OnRange(source~, selectors=decode_selectors(target))
      }
    }
    _ => raise rule_broken("the target does not agree with the motivation")
  }
  let body = object_field(object, "body")
  guard body.get("type") is Some(String("TextualBody")) else {
    raise rule_broken("the body is not of type TextualBody")
  }
  // NOTE-1: the body of a comment is Markdown.
  guard body.get("format") is Some(String("text/markdown")) else {
    raise rule_broken("the body is not of format text/markdown")
  }
  let text = parsed("body", () => CommentBody(string_field(body, "value")))
  { id, target, body: text, }
}

///|
/// The JSON of a comment event, as the writer writes it in its line.
pub fn CommentEvent::to_json(self : CommentEvent) -> Json {
  match self {
    CommentAdded(envelope, comment) => {
      let fields = envelope_fields(envelope)
      fields["comment"] = comment_json(comment)
      Json::object({ "CommentAdded": Json::object(fields) })
    }
    ThreadStateSet(envelope, thread~, state~) => {
      let fields = envelope_fields(envelope)
      fields["thread"] = Json::string(thread.to_text())
      fields["state"] = state_json(state)
      Json::object({ "ThreadStateSet": Json::object(fields) })
    }
  }
}

///|
/// The line that the writer writes for the event, without its line feed. It
/// is also the canonical encoding of the event.
pub fn CommentEvent::to_line(self : CommentEvent) -> String {
  self.to_json().stringify()
}

///|
/// The JSON of a binding event, as the writer writes it in its line.
pub fn ResourceBound::to_json(self : ResourceBound) -> Json {
  let fields = envelope_fields(self.envelope)
  fields["resource"] = Json::string(self.resource.to_text())
  fields["location"] = match self.location {
    InWorkspace(path) =>
      Json::object({
        "InWorkspace": Json::object({ "path": Json::string(path.to_text()) }),
      })
  }
  fields["fingerprint"] = Json::string(self.fingerprint.as_str())
  if !self.excluded.is_empty() {
    fields["excluded"] = Json::array(
      self.excluded.iter().map(path => Json::string(path.to_text())).to_array(),
    )
  }
  Json::object({ "ResourceBound": Json::object(fields) })
}

///|
/// The line that the writer writes for the event, without its line feed. It
/// is also the canonical encoding of the event.
pub fn ResourceBound::to_line(self : ResourceBound) -> String {
  self.to_json().stringify()
}

///|
/// The name and the fields of an event line, after the check of its version.
fn decode_event_object(
  line : String,
) -> (String, Map[String, Json]) raise DecodeFault {
  let json = @json.parse(line[:]) catch { _ => raise Fault(InvalidJson) }
  guard json is Object(outer) && outer.length() == 1 else {
    raise Fault(NotAnEvent)
  }
  let (name, value) = outer.iter().collect()[0]
  guard value is Object(fields) else { raise Fault(NotAnEvent) }
  (name, fields)
}

///|
fn check_version(
  name : String,
  fields : Map[String, Json],
) -> Unit raise DecodeFault {
  let v = int_field(fields, "v")
  if v > record_version {
    raise Fault(NewerVersion(v))
  }
  if v < 1 {
    raise rule_broken("the version of \{name} is less than 1")
  }
}

///|
fn decode_comment_event(line : String) -> CommentEvent raise DecodeFault {
  let (name, fields) = decode_event_object(line)
  match name {
    "CommentAdded" => {
      check_version(name, fields)
      CommentAdded(
        decode_envelope(fields),
        decode_comment(object_field(fields, "comment")),
      )
    }
    "ThreadStateSet" => {
      check_version(name, fields)
      let state = match field(fields, "state") {
        String("Open") => Open
        String("Resolved") => Resolved
        _ => raise rule_broken("the state is not Open or Resolved")
      }
      ThreadStateSet(
        decode_envelope(fields),
        thread=parsed("thread", () => CommentId(string_field(fields, "thread"))),
        state~,
      )
    }
    _ => raise Fault(UnknownEvent(name))
  }
}

///|
fn decode_binding_event(line : String) -> ResourceBound raise DecodeFault {
  let (name, fields) = decode_event_object(line)
  guard name == "ResourceBound" else { raise Fault(UnknownEvent(name)) }
  check_version(name, fields)
  let location = object_field(fields, "location")
  guard location.length() == 1 else {
    raise rule_broken("the location is not one case")
  }
  let location = match location.get("InWorkspace") {
    Some(Object(in_workspace)) =>
      InWorkspace(
        parsed("location.path", () => {
          WorkspacePath(string_field(in_workspace, "path"))
        }),
      )
    _ => raise rule_broken("the location is not InWorkspace")
  }
  let excluded = match fields.get("excluded") {
    None => []
    Some(Array(items)) =>
      items.map(item => {
        match item {
          String(text) => parsed("excluded", () => WorkspacePath(text))
          _ => raise rule_broken("an excluded path is not a string")
        }
      })
    Some(_) => raise rule_broken("the field excluded is not a list")
  }
  {
    envelope: decode_envelope(fields),
    resource: parsed("resource", () => {
      ResourceId(string_field(fields, "resource"))
    }),
    location,
    fingerprint: parsed("fingerprint", () => {
      @text.Fingerprint(string_field(fields, "fingerprint"))
    }),
    excluded: ReadOnlyArray::from_array(excluded),
  }
}

///|
/// The events of a log, the problems of its read, and the largest identifier of
/// its records.
#derive(Eq, Debug)
pub struct LogRead[E] {
  priv events : ReadOnlyArray[E]
  priv problems : ReadOnlyArray[Problem]
  priv largest_id : Ulid?
}

///|
/// Makes the result of a read. `largest_id` is the largest ULID of each valid
/// record of the log (LOG-2), also of a record that the removal of events with
/// the same identifier dropped.
pub fn[E] LogRead::LogRead(
  events~ : ArrayView[E],
  problems~ : ArrayView[Problem] = [],
  largest_id? : Ulid,
) -> LogRead[E] {
  {
    events: ReadOnlyArray::from_array(events),
    problems: problem_set(problems),
    largest_id,
  }
}

///|
/// The events, in the order of their identifiers, each identifier one time.
pub fn[E] LogRead::events(self : LogRead[E]) -> ReadOnlyArray[E] {
  self.events
}

///|
/// The problems of the read, as a set.
pub fn[E] LogRead::problems(self : LogRead[E]) -> ReadOnlyArray[Problem] {
  self.problems
}

///|
/// The largest event, comment or resource identifier of each valid record of the
/// log, before the removal of events with the same identifier, or `None` for a
/// log with no valid record. A last line without a line feed that holds a valid
/// record counts too: it is not an event, but an append makes it one.
///
/// A record that the removal dropped can hold a larger identifier than each
/// event that stays. The identifier source of the server starts after this
/// identifier, so a new identifier is never one of the log (LOG-2).
pub fn[E] LogRead::largest_id(self : LogRead[E]) -> Ulid? {
  self.largest_id
}

///|
/// Each identifier of a comment event: the event, the comment and its target, or the
/// thread of a state.
fn comment_event_ulids(event : CommentEvent) -> Array[Ulid] {
  match event {
    CommentAdded(envelope, comment) => {
      let target = match comment.target() {
        OnResource(resource) => resource.ulid()
        OnRange(source~, ..) | OnPreview(source~, ..) => source.ulid()
        OnComment(parent) => parent.ulid()
      }
      [envelope.event().ulid(), comment.id().ulid(), target]
    }
    ThreadStateSet(envelope, thread~, ..) =>
      [envelope.event().ulid(), thread.ulid()]
  }
}

///|
/// Each identifier of a binding event: the event and the resource.
fn binding_ulids(event : ResourceBound) -> Array[Ulid] {
  [event.event_id().ulid(), event.resource.ulid()]
}

///|
/// The largest identifier of `events`, as `ulids` gives them.
fn[E] largest_ulid(events : ArrayView[E], ulids : (E) -> Array[Ulid]) -> Ulid? {
  let mut largest : Ulid? = None
  for event in events {
    for id in ulids(event) {
      match largest {
        Some(found) if found >= id => ()
        _ => largest = Some(id)
      }
    }
  }
  largest
}

///|
/// Removes events with the same identifier and sorts by identifier. Two equal
/// events with one identifier are one event. For events that are not equal,
/// the event whose line sorts first stays, with one problem for the
/// identifier.
fn[E : Eq] dedupe_events(
  events : ArrayView[E],
  id : (E) -> EventId,
  line : (E) -> String,
) -> (Array[E], Array[Problem]) {
  let by_id : Map[EventId, E] = Map([])
  let conflicts : Array[Problem] = []
  for event in events {
    let key = id(event)
    match by_id.get(key) {
      None => by_id[key] = event
      Some(kept) if kept == event => ()
      Some(kept) => {
        conflicts.push(ConflictingEvent(event=key))
        if line(event).lexical_compare(line(kept)) < 0 {
          by_id[key] = event
        }
      }
    }
  }
  let kept = by_id.iter().collect()
  kept.sort_by((a, b) => a.0.compare(b.0))
  (kept.map(pair => pair.1), conflicts)
}

///|
/// Reads the lines of a log: each line one event, with a line feed after it.
/// One byte order mark at the start of the log is not part of its first line:
/// an editor can add it, and the lossy UTF-8 decoding of the shell keeps it.
fn[E : Eq] read_log(
  text : String,
  log : LogKind,
  decode : (String) -> E raise DecodeFault,
  id : (E) -> EventId,
  line : (E) -> String,
  ulids : (E) -> Array[Ulid],
) -> LogRead[E] {
  let events : Array[E] = []
  // A last line without a line feed is not an event, but the next append puts
  // a line feed after it, and then it is one. Its identifiers count for the
  // largest identifier, so that a new identifier sorts after it (LOG-2).
  let unterminated : Array[E] = []
  let problems : Array[Problem] = []
  let text = match text.strip_prefix("\u{FEFF}") {
    Some(rest) => rest
    None => text[:]
  }
  let parts = text.split("\n").collect()
  for index, part in parts {
    let number = index + 1
    let is_last = index == parts.length() - 1
    let part = if part.has_suffix("\r") {
      part[:part.length() - 1]
    } else {
      part
    }
    if part.iter().all(ch => ch == ' ' || ch == '\t') {
      continue
    }
    if is_last {
      problems.push(UnreadableLine(log~, line=number, fault=IncompleteLine))
      try decode(part.to_owned()) catch {
        Fault(_) => ()
      } noraise {
        event => unterminated.push(event)
      }
      continue
    }
    try decode(part.to_owned()) catch {
      Fault(fault) => problems.push(UnreadableLine(log~, line=number, fault~))
    } noraise {
      event => events.push(event)
    }
  }
  let (deduped, conflicts) = dedupe_events(events, id, line)
  {
    events: ReadOnlyArray::from_array(deduped),
    problems: problem_set(problems + conflicts),
    largest_id: largest_ulid(events + unterminated, ulids),
  }
}

///|
/// Reads the comment log, `.mission-control/comments.jsonl`.
///
/// The reader accepts `LF` and `CRLF` and any order of the lines. It skips a
/// line with a problem when the line is not valid JSON, has an unknown event
/// name, has a newer version, breaks a rule of a type, or is the last line
/// without a line feed. It removes events with the same identifier (equal
/// typed events are one event; for events that are not equal, the event whose
/// canonical encoding sorts first stays, with one problem) and sorts the
/// events by identifier.
///
/// The reader decodes each line after `convert_notes_line`, so a v0.9.0 line
/// that a Git merge put into the log reads as its comment (CONV-3).
pub fn read_comment_log(text : String) -> LogRead[CommentEvent] {
  read_log(
    text,
    CommentLog,
    line => decode_comment_event(convert_notes_line(line)),
    event => event.event_id(),
    event => event.to_line(),
    comment_event_ulids,
  )
}

///|
/// Reads the binding log, `.mission-control/resources.jsonl`, with the rules
/// of `read_comment_log`.
pub fn read_binding_log(text : String) -> LogRead[ResourceBound] {
  read_log(
    text,
    BindingLog,
    decode_binding_event,
    event => event.event_id(),
    event => event.to_line(),
    binding_ulids,
  )
}

///|
/// The comment events in `events`, without events with the same identifier, in
/// the order of their identifiers, with a problem for each identifier of two
/// events that are not equal (the rule of `read_comment_log`). The largest
/// identifier is of each event of `events`.
pub fn dedupe_comment_events(
  events : ArrayView[CommentEvent],
) -> LogRead[CommentEvent] {
  let (deduped, conflicts) = dedupe_events(events, event => event.event_id(), event => {
    event.to_line()
  })
  {
    events: ReadOnlyArray::from_array(deduped),
    problems: problem_set(conflicts),
    largest_id: largest_ulid(events, comment_event_ulids),
  }
}

///|
/// The text to append to a log that ends with `last_byte` so that each event
/// of `lines` is one line: a line feed first when the log is not empty and does
/// not end with one, then each line with its line feed.
pub fn append_text(last_byte~ : Byte?, lines : ArrayView[String]) -> String {
  let buf = StringBuilder()
  if last_byte is Some(byte) && byte != b'\n' {
    buf.write_char('\n')
  }
  for line in lines {
    buf.write_string(line)
    buf.write_char('\n')
  }
  buf.to_string()
}
