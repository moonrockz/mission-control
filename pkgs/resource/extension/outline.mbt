// The request and the reply for the outline of one resource. Pure, zero-I/O,
// four-target.

///|
/// Writes the request for the outline of one resource: a JSON object with the
/// key `media_type` and then the key `text`, in UTF-8.
///
/// The request has no path, no identifier and no time. Equal inputs give equal
/// bytes. A surrogate of the text that is not in a pair becomes U+FFFD, and
/// the number of code points does not change.
pub fn outline_request(
  media_type : @view.MediaType,
  text : @text.DocumentText,
) -> Bytes {
  let buf = StringBuilder()
  buf.write_string("{\"media_type\":")
  write_json_text(buf, media_type.as_str())
  buf.write_string(",\"text\":")
  write_json_text(buf, text.as_str())
  buf.write_char('}')
  @utf8.encode(buf.to_string())
}

///|
/// The place of a value in a reply, such as `$.parts[1].parts[0].kind`. The
/// reader makes it, and it is for a person who corrects an extension.
#derive(Eq, Debug)
pub struct ReplyPlace {
  priv text : String
}

///|
pub extend ReplyPlace with Eq::{equal, not_equal}

///|
pub extend ReplyPlace with @debug.Debug::{to_repr}

///|
fn ReplyPlace::root() -> ReplyPlace {
  { text: "$", }
}

///|
fn ReplyPlace::key(self : ReplyPlace, key : String) -> ReplyPlace {
  { text: "\{self.text}.\{key}", }
}

///|
fn ReplyPlace::index(self : ReplyPlace, index : Int32) -> ReplyPlace {
  { text: "\{self.text}[\{index}]", }
}

///|
/// The text of the place.
pub fn ReplyPlace::as_str(self : ReplyPlace) -> String {
  self.text
}

///|
pub impl Show for ReplyPlace with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// The kind of value that the contract has at a place of a reply.
#derive(Eq, Debug)
pub(all) enum ReplyValueKind {
  Object
  Array
  Text
  /// A number without a fraction that a 32-bit integer can hold.
  Integer
}

///|
pub extend ReplyValueKind with Eq::{equal, not_equal}

///|
pub extend ReplyValueKind with @debug.Debug::{to_repr}

///|
/// The cause for which the reply of an outline gives no outline.
///
/// A guest decides each byte of a reply. Thus each cause is a case of this
/// error, and the reader does not stop the program for a reply.
#derive(Eq, Debug)
pub(all) suberror OutlineReplyError {
  /// The bytes are not a JSON document that the contract allows.
  Document(ReplyError)
  /// A value is null. The contract has no null value.
  NullValue(place~ : ReplyPlace)
  /// A value is not of the kind that the contract has at its place.
  WrongValue(place~ : ReplyPlace, expected~ : ReplyValueKind)
  /// An object has a key that the contract version does not define.
  UnknownKey(place~ : ReplyPlace, key~ : GuestMessage)
  /// An object does not have a key that the contract requires.
  MissingKey(place~ : ReplyPlace, key~ : String)
  /// A case has a name that the contract version does not define.
  UnknownCase(place~ : ReplyPlace, name~ : GuestMessage)
  /// A case is not in the form of the contract: the text of its name for a
  /// case without values, and an object with the name as its one key for a
  /// case with values.
  WrongCaseForm(place~ : ReplyPlace)
  /// The reply has more parts than the limit.
  TooManyParts(limit~ : Int32)
  /// A part is deeper than the limit.
  PartsTooDeep(place~ : ReplyPlace, limit~ : Int32)
  /// A range has a negative start, or an end before its start.
  InvalidRange(
    place~ : ReplyPlace,
    start~ : Int32,
    end~ : Int32,
    rule~ : @text.RangeRule,
  )
  /// The name of a selector scheme is not valid.
  InvalidSchemeName(
    place~ : ReplyPlace,
    name~ : GuestMessage,
    rule~ : @view.SelectorSchemeRule,
  )
  /// The parts break an outline rule. The error names the rule and the key of
  /// the part.
  InvalidOutline(@view.OutlineError)
}

///|
pub extend OutlineReplyError with Eq::{equal, not_equal}

///|
pub extend OutlineReplyError with @debug.Debug::{to_repr}

///|
fn reply_object(
  json : Json,
  place : ReplyPlace,
) -> Map[String, Json] raise OutlineReplyError {
  match json {
    Object(fields) => fields
    Null => raise NullValue(place~)
    _ => raise WrongValue(place~, expected=Object)
  }
}

///|
fn reply_array(
  json : Json,
  place : ReplyPlace,
) -> Array[Json] raise OutlineReplyError {
  match json {
    Array(items) => items
    Null => raise NullValue(place~)
    _ => raise WrongValue(place~, expected=Array)
  }
}

///|
fn reply_text(
  json : Json,
  place : ReplyPlace,
) -> String raise OutlineReplyError {
  match json {
    String(text) => text
    Null => raise NullValue(place~)
    _ => raise WrongValue(place~, expected=Text)
  }
}

///|
fn reply_integer(
  json : Json,
  place : ReplyPlace,
) -> Int32 raise OutlineReplyError {
  match json {
    Number(value, ..) => {
      // A value that is not a number is not equal to its floor.
      if value != value.floor() || value < -2147483648.0 || value > 2147483647.0 {
        raise WrongValue(place~, expected=Integer)
      }
      value.to_int()
    }
    Null => raise NullValue(place~)
    _ => raise WrongValue(place~, expected=Integer)
  }
}

///|
/// Refuses the first key of `fields` that is not in `allowed`.
fn check_keys(
  fields : Map[String, Json],
  place : ReplyPlace,
  allowed : ArrayView[String],
) -> Unit raise OutlineReplyError {
  for key, _ in fields {
    if !allowed.contains(key) {
      raise UnknownKey(place~, key=GuestMessage(key))
    }
  }
}

///|
fn required_value(
  fields : Map[String, Json],
  place : ReplyPlace,
  key : String,
) -> Json raise OutlineReplyError {
  match fields.get(key) {
    Some(value) => value
    None => raise MissingKey(place~, key~)
  }
}

///|
/// Reads a case in the wrapper form: the name, and the value of a case that
/// has values.
///
/// The name is a text of the guest. The caller compares it with the names of
/// the contract before it reads the value, and it makes the place of the
/// value from the name of the contract. Thus a place has no text of a guest.
fn reply_case(
  json : Json,
  place : ReplyPlace,
) -> (String, Json?) raise OutlineReplyError {
  match json {
    String(name) => (name, None)
    Object(fields) => {
      if fields.length() != 1 {
        raise WrongCaseForm(place~)
      }
      for name, values in fields {
        return (name, Some(values))
      }
      raise WrongCaseForm(place~)
    }
    Null => raise NullValue(place~)
    _ => raise WrongCaseForm(place~)
  }
}

///|
fn reply_level(
  values : Json,
  place : ReplyPlace,
) -> Int32 raise OutlineReplyError {
  let fields = reply_object(values, place)
  check_keys(fields, place, ["level"])
  reply_integer(required_value(fields, place, "level"), place.key("level"))
}

///|
fn reply_kind(
  json : Json,
  place : ReplyPlace,
) -> @view.PartKind raise OutlineReplyError {
  let (name, values) = reply_case(json, place)
  match (name, values) {
    ("Paragraph", None) => Paragraph
    ("List", None) => List
    ("ListItem", None) => ListItem
    ("Table", None) => Table
    ("CodeBlock", None) => CodeBlock
    ("Quote", None) => Quote
    ("Section", Some(values)) =>
      Section(level=reply_level(values, place.key("Section")))
    ("Heading", Some(values)) =>
      Heading(level=reply_level(values, place.key("Heading")))
    ("Custom", Some(values)) => {
      let inner = place.key("Custom")
      let fields = reply_object(values, inner)
      check_keys(fields, inner, ["name"])
      Custom(
        reply_text(required_value(fields, inner, "name"), inner.key("name")),
      )
    }
    (
      "Paragraph"
      | "List"
      | "ListItem"
      | "Table"
      | "CodeBlock"
      | "Quote"
      | "Section"
      | "Heading"
      | "Custom",
      _,
    ) => raise WrongCaseForm(place~)
    _ => raise UnknownCase(place~, name=GuestMessage(name))
  }
}

///|
fn reply_selector(
  json : Json,
  place : ReplyPlace,
) -> @view.Selector raise OutlineReplyError {
  let (name, values) = reply_case(json, place)
  match (name, values) {
    ("TextSpan", Some(values)) => {
      let inner = place.key("TextSpan")
      let fields = reply_object(values, inner)
      check_keys(fields, inner, ["start", "end"])
      let start = reply_integer(
        required_value(fields, inner, "start"),
        inner.key("start"),
      )
      let end = reply_integer(
        required_value(fields, inner, "end"),
        inner.key("end"),
      )
      let range = @text.TextRange(start~, end~) catch {
        InvalidRange(rule~, ..) =>
          raise OutlineReplyError::InvalidRange(
            place=inner,
            start~,
            end~,
            rule~,
          )
      }
      TextSpan(range)
    }
    ("Scheme", Some(values)) => {
      let inner = place.key("Scheme")
      let fields = reply_object(values, inner)
      check_keys(fields, inner, ["scheme", "value"])
      let scheme_text = reply_text(
        required_value(fields, inner, "scheme"),
        inner.key("scheme"),
      )
      let value = reply_text(
        required_value(fields, inner, "value"),
        inner.key("value"),
      )
      let scheme = @view.SelectorScheme(scheme_text) catch {
        InvalidSelectorScheme(rule~, ..) =>
          raise InvalidSchemeName(
            place=inner.key("scheme"),
            name=GuestMessage(scheme_text),
            rule~,
          )
      }
      Scheme(scheme, value)
    }
    ("TextSpan" | "Scheme", None) => raise WrongCaseForm(place~)
    _ => raise UnknownCase(place~, name=GuestMessage(name))
  }
}

///|
/// The number of parts that the reader read so far. It is local to one call
/// of `read_outline_reply`.
priv struct PartCount {
  mut value : Int32
}

///|
/// Reads the parts of one array. `depth` is the depth of these parts: 1 for
/// the parts at the top of the outline.
fn reply_parts(
  json : Json,
  place : ReplyPlace,
  depth : Int32,
  limits : ReplyLimits,
  count : PartCount,
) -> Array[@view.PartDraft] raise OutlineReplyError {
  let items = reply_array(json, place)
  if !items.is_empty() && depth > limits.depth {
    raise PartsTooDeep(place~, limit=limits.depth)
  }
  let drafts : Array[@view.PartDraft] = []
  for index, item in items {
    let here = place.index(index)
    count.value += 1
    if count.value > limits.parts {
      raise TooManyParts(limit=limits.parts)
    }
    let fields = reply_object(item, here)
    check_keys(fields, here, ["kind", "title", "selector", "parts"])
    let kind = reply_kind(
      required_value(fields, here, "kind"),
      here.key("kind"),
    )
    let selector = reply_selector(
      required_value(fields, here, "selector"),
      here.key("selector"),
    )
    let children = match fields.get("parts") {
      Some(value) =>
        reply_parts(value, here.key("parts"), depth + 1, limits, count)
      None => []
    }
    let draft = match fields.get("title") {
      Some(value) =>
        @view.PartDraft(
          kind~,
          title=reply_text(value, here.key("title")),
          selector~,
          parts=children[:],
        )
      None => @view.PartDraft(kind~, selector~, parts=children[:])
    }
    drafts.push(draft)
  }
  drafts
}

///|
/// Reads the reply of an extension for the outline of `text`.
///
/// The reader is strict. It refuses a reply that is too large, is not valid
/// UTF-8, is not one JSON document, is nested too deep, has a key or a case
/// that the contract version does not define, has a null value, has too many
/// parts or parts that are too deep, or breaks an outline rule. It makes the
/// outline with `Outline::from_drafts`, so an extension and a provider in
/// MoonBit have the same outline rules. A caller gets a full outline or no
/// outline.
pub fn read_outline_reply(
  reply : BytesView,
  text : @text.DocumentText,
  limits~ : ReplyLimits = ReplyLimits::default(),
) -> @view.Outline raise OutlineReplyError {
  let document = read_reply_document(reply, limits.bytes) catch {
    error => raise Document(error)
  }
  let place = ReplyPlace::root()
  let fields = reply_object(document, place)
  check_keys(fields, place, ["parts"])
  let drafts = reply_parts(
    required_value(fields, place, "parts"),
    place.key("parts"),
    1,
    limits,
    { value: 0, },
  )
  @view.Outline::from_drafts(text_length=text.length(), drafts=drafts[:]) catch {
    error => raise InvalidOutline(error)
  }
}

///|
fn write_kind(buf : StringBuilder, kind : @view.PartKind) -> Unit {
  match kind {
    Section(level~) => buf.write_string("{\"Section\":{\"level\":\{level}}}")
    Heading(level~) => buf.write_string("{\"Heading\":{\"level\":\{level}}}")
    Paragraph => buf.write_string("\"Paragraph\"")
    List => buf.write_string("\"List\"")
    ListItem => buf.write_string("\"ListItem\"")
    Table => buf.write_string("\"Table\"")
    CodeBlock => buf.write_string("\"CodeBlock\"")
    Quote => buf.write_string("\"Quote\"")
    Custom(name) => {
      buf.write_string("{\"Custom\":{\"name\":")
      write_json_text(buf, name)
      buf.write_string("}}")
    }
  }
}

///|
fn write_selector(buf : StringBuilder, selector : @view.Selector) -> Unit {
  match selector {
    TextSpan(range) =>
      buf.write_string(
        "{\"TextSpan\":{\"start\":\{range.start()},\"end\":\{range.end()}}}",
      )
    Scheme(scheme, value) => {
      buf.write_string("{\"Scheme\":{\"scheme\":")
      write_json_text(buf, scheme.as_str())
      buf.write_string(",\"value\":")
      write_json_text(buf, value)
      buf.write_string("}}")
    }
  }
}

///|
fn write_parts(buf : StringBuilder, parts : ReadOnlyArray[@view.Part]) -> Unit {
  buf.write_char('[')
  for index, part in parts {
    if index > 0 {
      buf.write_char(',')
    }
    buf.write_string("{\"kind\":")
    write_kind(buf, part.kind())
    if part.title() is Some(title) {
      buf.write_string(",\"title\":")
      write_json_text(buf, title)
    }
    buf.write_string(",\"selector\":")
    write_selector(buf, part.selector())
    if !part.parts().is_empty() {
      buf.write_string(",\"parts\":")
      write_parts(buf, part.parts())
    }
    buf.write_char('}')
  }
  buf.write_char(']')
}

///|
/// Writes an outline as the reply of an extension, in UTF-8.
///
/// A guest in MoonBit and a test use it. The keys of a part are in the order
/// `kind`, `title`, `selector`, `parts`. A part without a title has no key
/// `title`, and a part without parts inside it has no key `parts`. Equal
/// outlines give equal bytes.
pub fn outline_reply(outline : @view.Outline) -> Bytes {
  let buf = StringBuilder()
  buf.write_string("{\"parts\":")
  write_parts(buf, outline.parts())
  buf.write_char('}')
  @utf8.encode(buf.to_string())
}

///|
/// The cause for which a reply gives no outline, as text for a person who
/// corrects an extension.
pub fn describe_outline_reply_error(error : OutlineReplyError) -> String {
  match error {
    Document(TooManyBytes(bytes~, limit~)) =>
      "the reply has \{bytes} bytes, and the limit is \{limit} bytes"
    Document(NotUtf8) => "the reply is not valid UTF-8"
    Document(NotJson(detail~)) =>
      "the reply is not one JSON document: \{detail}"
    Document(NestedTooDeep(limit~)) =>
      "the reply is nested more than \{limit} deep"
    NullValue(place~) => "the value at `\{place}` is null"
    WrongValue(place~, expected~) => {
      let kind = match expected {
        Object => "an object"
        Array => "an array"
        Text => "a text"
        Integer => "a whole number of 32 bits"
      }
      "the value at `\{place}` is not \{kind}"
    }
    UnknownKey(place~, key~) =>
      "the object at `\{place}` has the key `\{key}`, which the contract does not have"
    MissingKey(place~, key~) =>
      "the object at `\{place}` does not have the key `\{key}`"
    UnknownCase(place~, name~) =>
      "the case `\{name}` at `\{place}` is not a case of the contract"
    WrongCaseForm(place~) =>
      "the case at `\{place}` is not in the form of the contract"
    TooManyParts(limit~) => "the reply has more than \{limit} parts"
    PartsTooDeep(place~, limit~) =>
      "the part at `\{place}` is deeper than the limit of \{limit}"
    InvalidRange(place~, start~, end~, ..) =>
      "the range from \{start} to \{end} at `\{place}` is not a range"
    InvalidSchemeName(place~, name~, ..) =>
      "the name `\{name}` at `\{place}` is not the name of a selector scheme"
    InvalidOutline(error) =>
      "the parts break an outline rule: \{@debug.to_string(error)}"
  }
}

///|
/// The cause for which a call for an outline gives no outline.
#derive(Eq, Debug)
pub(all) suberror OutlineCallError {
  /// The call port gave a call error. The library read no reply.
  CallFailed(ExtensionCallError)
  /// The extension gave a reply that the reader refuses.
  ReplyRefused(OutlineReplyError)
}

///|
pub extend OutlineCallError with Eq::{equal, not_equal}

///|
pub extend OutlineCallError with @debug.Debug::{to_repr}

///|
/// Asks an extension for the outline of one resource.
///
/// It writes the request, calls the export `outline_v1` of the port one time
/// and reads the reply with `limits`. It calls no other export: for an
/// extension that does not have `outline_v1`, the caller gets the call error
/// of the port, which names that export.
pub fn request_outline(
  port : &ExtensionPort,
  media_type : @view.MediaType,
  text : @text.DocumentText,
  limits~ : ReplyLimits = ReplyLimits::default(),
) -> @view.Outline raise OutlineCallError {
  let request = outline_request(media_type, text)
  let reply = port.call(ExportName::outline(), request) catch {
    error => raise CallFailed(error)
  }
  read_outline_reply(reply, text, limits~) catch {
    error => raise ReplyRefused(error)
  }
}
