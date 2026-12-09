// The fixed text forms of an outline and of an error of the reply reader,
// and the test double of the call port. The scenarios and the conformance
// fixtures use them.

///|
/// The text of the example of the capability `resource/extensions`.
let example_text : String = "Fixes\nNo crash on start."

///|
/// The reply of the extension `team-notes` for the text of the example.
let example_reply : String =
  #|{
  #|  "parts": [
  #|    {
  #|      "kind": { "Section": { "level": 1 } },
  #|      "title": "Fixes",
  #|      "selector": { "TextSpan": { "start": 0, "end": 24 } },
  #|      "parts": [
  #|        { "kind": "Paragraph", "selector": { "TextSpan": { "start": 6, "end": 24 } } }
  #|      ]
  #|    }
  #|  ]
  #|}

///|
fn repeat(text : String, count : Int32) -> String {
  let buf = StringBuilder()
  for _ in 0..<count {
    buf.write_string(text)
  }
  buf.to_string()
}

///|
/// A text with one UTF-16 code unit that is a surrogate with no partner.
fn lone_surrogate(unit : Int32) -> String {
  let buf = StringBuilder()
  buf.write_char(unit.unsafe_to_char())
  buf.to_string()
}

///|
fn kind_text(kind : @view.PartKind) -> String {
  match kind {
    Section(level~) => "Section \{level}"
    Heading(level~) => "Heading \{level}"
    Custom(name) => "Custom \{name}"
    Paragraph => "Paragraph"
    List => "List"
    ListItem => "ListItem"
    Table => "Table"
    CodeBlock => "CodeBlock"
    Quote => "Quote"
  }
}

///|
/// One text for each part, in the order of the outline: the key, the kind,
/// the selector, and the title in quotation marks for a part that has one.
/// `kits/contract/README.md` states this form.
fn outline_lines(outline : @view.Outline) -> Array[String] {
  let lines = []
  for part in outline.all_parts() {
    let buf = StringBuilder()
    buf.write_string("\{part.key()} \{kind_text(part.kind())}")
    match part.selector() {
      TextSpan(range) => buf.write_string(" \{range.start()}-\{range.end()}")
      Scheme(scheme, value) => buf.write_string(" \{scheme}:\{value}")
    }
    if part.title() is Some(title) {
      buf.write_string(" \"\{title}\"")
    }
    lines.push(buf.to_string())
  }
  lines
}

///|
/// The name of an error of the reply reader and then its values, with a
/// space before each value. `kits/contract/README.md` states this form.
fn error_text(error : @extension.OutlineReplyError) -> String {
  match error {
    Document(TooManyBytes(bytes~, limit~)) => "TooManyBytes \{bytes} \{limit}"
    Document(NotUtf8) => "NotUtf8"
    Document(NotJson(..)) => "NotJson"
    Document(NestedTooDeep(limit~)) => "NestedTooDeep \{limit}"
    NullValue(place~) => "NullValue \{place}"
    WrongValue(place~, expected~) =>
      "WrongValue \{place} " +
      (match expected {
        Object => "Object"
        Array => "Array"
        Text => "Text"
        Integer => "Integer"
      })
    UnknownKey(place~, key~) => "UnknownKey \{place} \{key}"
    MissingKey(place~, key~) => "MissingKey \{place} \{key}"
    UnknownCase(place~, name~) => "UnknownCase \{place} \{name}"
    WrongCaseForm(place~) => "WrongCaseForm \{place}"
    TooManyParts(limit~) => "TooManyParts \{limit}"
    PartsTooDeep(place~, limit~) => "PartsTooDeep \{place} \{limit}"
    InvalidRange(place~, start~, end~, rule~) =>
      "InvalidRange \{place} \{start} \{end} " +
      (match rule {
        NegativeStart => "NegativeStart"
        EndBeforeStart => "EndBeforeStart"
        OutsideText => "OutsideText"
        InsideSurrogatePair => "InsideSurrogatePair"
      })
    InvalidSchemeName(place~, name~, rule~) =>
      "InvalidSchemeName \{place} \{name} " +
      (match rule {
        Empty => "Empty"
        InvalidCharacter => "InvalidCharacter"
      })
    InvalidOutline(rule) =>
      "InvalidOutline " +
      (match rule {
        NegativeTextLength(..) => "NegativeTextLength"
        InvalidLevel(key~, level~) => "InvalidLevel \{key} \{level}"
        EmptyCustomKind(key~) => "EmptyCustomKind \{key}"
        MissingSectionTitle(key~) => "MissingSectionTitle \{key}"
        UnexpectedTitle(key~) => "UnexpectedTitle \{key}"
        UnexpectedPartKey(..) => "UnexpectedPartKey"
        RangePastTextEnd(key~, ..) => "RangePastTextEnd \{key}"
        RangeOutsideParent(key~, ..) => "RangeOutsideParent \{key}"
        RangeOutOfOrder(key~, ..) => "RangeOutOfOrder \{key}"
      })
  }
}

///|
/// The result of a read of a reply: the outline, or the fixed text of the
/// error.
priv enum ReadResult {
  Read(@view.Outline)
  Refused(String)
}

///|
fn read_reply(
  reply : BytesView,
  text : String,
  limits : @extension.ReplyLimits,
) -> ReadResult {
  let outline = @extension.read_outline_reply(
    reply,
    @text.DocumentText::of_document_text(text),
    limits~,
  ) catch {
    error => return Refused(error_text(error))
  }
  Read(outline)
}

///|
/// A reply with sections that are nested `depth` deep, each with the range 0
/// to 1 and the title `s`.
fn nested_sections(depth : Int32) -> String {
  let buf = StringBuilder()
  buf.write_string("{\"parts\":[")
  for _ in 0..<depth {
    buf.write_string(
      "{\"kind\":{\"Section\":{\"level\":1}},\"title\":\"s\",\"selector\":{\"TextSpan\":{\"start\":0,\"end\":1}},\"parts\":[",
    )
  }
  for _ in 0..<depth {
    buf.write_string("]}")
  }
  buf.write_string("]}")
  buf.to_string()
}

///|
fn team_notes_media_type() -> @view.MediaType {
  @view.MediaType("text/x-team-notes") catch {
    _ => abort("valid test media type")
  }
}

///|
fn extension_name(text : String) -> @extension.ExtensionName raise {
  @extension.ExtensionName(text) catch {
    _ => fail("the scenario needs a valid extension name: \{text}")
  }
}

///|
/// A test double of the call port. It has an answer for each export that the
/// extension has, and it keeps the name of each export that a caller asked
/// for.
priv struct ScriptedPort {
  exports : Map[String, Result[Bytes, @extension.ExtensionCallError]]
  stopped : @extension.StopReason?
  asked : Array[String]
}

///|
fn ScriptedPort::ScriptedPort(
  exports : Map[String, Result[Bytes, @extension.ExtensionCallError]],
  stopped? : @extension.StopReason,
) -> ScriptedPort {
  { exports, stopped, asked: [], }
}

///|
/// A port of an extension whose outline export gives `answer`.
fn ScriptedPort::for_outline(
  answer : Result[Bytes, @extension.ExtensionCallError],
) -> ScriptedPort {
  ScriptedPort({ "outline_v1": answer })
}

///|
impl @extension.ExtensionPort for ScriptedPort with fn call(
  self,
  export_name,
  _request,
) {
  self.asked.push(export_name.as_str())
  if self.stopped is Some(reason) {
    raise Stopped(reason)
  }
  match self.exports.get(export_name.as_str()) {
    Some(Ok(reply)) => reply
    Some(Err(error)) => raise error
    None => raise NoExport(export_name)
  }
}

///|
impl @extension.ExtensionPort for ScriptedPort with fn stop_reason(self) {
  self.stopped
}

///|
/// The cause of a call error, in the words of the scenarios.
fn cause_text(error : @extension.ExtensionCallError) -> String {
  match error {
    NoExport(export_name) => "no export \{export_name}"
    Guest(_) => "guest error"
    Denied(_) => "refused capability"
    MemoryLimit(GuestMemory) => "limit of the memory of the guest"
    MemoryLimit(TransferMemory) => "limit of the memory of the transfer"
    InstructionLimit => "limit of instructions"
    TimeLimit => "limit of time"
    Engine(_) => "failure of the engine"
    Stopped(FailedCalls) => "stop for the failed calls"
    Stopped(TotalTime) => "stop for the total time"
  }
}

///|
/// The message of a call error, or `None` for a cause without a message.
fn message_text(error : @extension.ExtensionCallError) -> String? {
  match error {
    Guest(message) | Denied(message) | Engine(message) => Some(message.as_str())
    _ => None
  }
}

///|
fn state_text(state : @extension.ExtensionState?) -> String {
  match state {
    None => "no extension"
    Some(Loaded(_)) => "loaded"
    Some(Unavailable(NoHost)) => "unavailable: no host"
    Some(Unavailable(NoPermit(detail))) => "unavailable: no permit: \{detail}"
    Some(Unavailable(FileRefused(detail))) =>
      "unavailable: file refused: \{detail}"
    Some(Unavailable(DigestDifferent(detail))) =>
      "unavailable: digest different: \{detail}"
    Some(Unavailable(LoadFailed(detail))) =>
      "unavailable: load failed: \{detail}"
  }
}

///|
/// What an adapter of a later change does: it writes the request, calls the
/// outline export of the port and reads the reply.
priv enum OutlineCall {
  Outline(@view.Outline)
  CallFailed(@extension.ExtensionCallError)
  ReplyRefused(String)
}

///|
fn outline_through(
  port : &@extension.ExtensionPort,
  text : String,
) -> OutlineCall {
  let document = @text.DocumentText::of_document_text(text)
  let request = @extension.outline_request(team_notes_media_type(), document)
  let reply = port.call(@extension.ExportName::outline(), request) catch {
    error => return CallFailed(error)
  }
  let outline = @extension.read_outline_reply(reply, document) catch {
    error => return ReplyRefused(error_text(error))
  }
  Outline(outline)
}
