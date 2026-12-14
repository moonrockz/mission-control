// The extension check of a rule of a rule pack (the change
// `add-check-extensions`): the export, the request, the reply, and the run of
// the check through the call port of its rule layer.

///|
/// The most rules with an extension check that one rule plan admits (LIM-1).
pub let admission_max_extension_checks : Int32 = 64

///|
/// The most finding objects that one reply of an extension check can have
/// (LIM-1).
pub let check_reply_max_findings : Int32 = 10000

///|
/// The most code points that the message or the hint of a finding object can
/// have (LIM-1).
pub let check_text_max_code_points : Int32 = 2000

///|
/// The export that an extension check calls: `check_v1`.
pub fn check_export() -> @extension.ExportName {
  @extension.ExportName(function="check", version=1) catch {
    _ => abort("check_v1 is a valid export name")
  }
}

///|
/// Writes the request of an extension check (REQ-1): a JSON object with the
/// key `rule`, which has the name of the rule, then the key `view`, which has
/// the view document of an extension classifier, and then, for a rule with a
/// part selector, the key `targets`, which has the keys of the selected parts
/// in the order that the caller gives.
///
/// The caller gives the facts that the rule counts. The writer removes each
/// fact with the key `classifier-problem`, and it adds no path, no identifier
/// of the document, no weight, no origin and no time. Equal inputs give equal
/// bytes. A surrogate that is not in a pair becomes U+FFFD, so the bytes are
/// valid UTF-8 for each text.
pub fn check_request(
  rule : @knowledge.RuleName,
  input : @view.ClassifierInput,
  targets? : ArrayView[@view.PartKey],
) -> Bytes {
  let buf = StringBuilder()
  buf.write_string("{\"rule\":")
  @extension.write_json_text(buf, rule.to_string())
  buf.write_string(",\"view\":")
  buf.write_string(
    build_rego_classifier_input(input.without_key(classifier_problem_key())).to_json_string(),
  )
  if targets is Some(keys) {
    let values : Array[@value.Value] = []
    for key in keys {
      values.push(@value.Value::String(key.as_str()))
    }
    buf.write_string(",\"targets\":")
    buf.write_string(@value.Value::array(values).to_json_string())
  }
  buf.write_char('}')
  @utf8.encode(buf.to_string())
}

///|
/// A key of a finding object of the reply of an extension check.
#derive(Eq, Debug)
pub(all) enum CheckFindingKey {
  Message
  Hint
  Part
  Line
  Points
}

///|
pub extend CheckFindingKey with Eq::{equal, not_equal}

///|
pub extend CheckFindingKey with @debug.Debug::{to_repr}

///|
/// The key as the reply has it.
pub fn CheckFindingKey::name(self : CheckFindingKey) -> String {
  match self {
    Message => "message"
    Hint => "hint"
    Part => "part"
    Line => "line"
    Points => "points"
  }
}

///|
/// The cause for which one finding object of a reply is not valid (REP-1).
#derive(Eq, Debug)
pub(all) suberror CheckFindingProblem {
  /// The element of the list is not an object.
  NotObject
  /// The object has a key that the contract does not have.
  UnknownKey(@extension.GuestMessage)
  /// The object does not have the key `message`.
  NoMessage
  /// The rule has a part selector, and the object does not have the key
  /// `part`.
  NoPart
  /// The value of the key does not have the JSON type of the contract: a text
  /// for each key except `line`, and a number for `line`.
  WrongType(CheckFindingKey)
  /// The message or the hint is empty.
  EmptyText(CheckFindingKey)
  /// The message or the hint has more code points than the limit.
  TextTooLong(CheckFindingKey, limit~ : Int32)
  /// The message or the hint has a control character: a code point from
  /// U+0000 to U+001F or from U+007F to U+009F.
  ControlCharacter(CheckFindingKey)
  /// The value of `part` is not a part key.
  InvalidPartKey(@extension.GuestMessage)
  /// The outline of the document does not have the part.
  UnknownPart(@view.PartKey)
  /// The part is not a target of the request.
  NotTarget(@view.PartKey)
  /// The value of `line` is not a whole number of 1 or more.
  InvalidLine
  /// The document does not have the line.
  LineOutsideDocument(line~ : Int32, lines~ : Int32)
  /// The line is outside the part of the finding object.
  LineOutsidePart(
    line~ : Int32,
    part~ : @view.PartKey,
    first~ : Int32,
    last~ : Int32,
  )
  /// The part has a selector in a named scheme, so the library knows no line
  /// of it.
  LineOfSchemePart(@view.PartKey)
  /// The value of `points` is not the text of a points value.
  InvalidPoints(@extension.GuestMessage)
}

///|
pub extend CheckFindingProblem with Eq::{equal, not_equal}

///|
pub extend CheckFindingProblem with @debug.Debug::{to_repr}

///|
/// The cause, as text for a person who corrects an extension. It names the
/// key of the finding object.
pub fn CheckFindingProblem::message(self : CheckFindingProblem) -> String {
  match self {
    NotObject => "it is not an object"
    UnknownKey(key) =>
      "it has the key `\{key}`, which the contract does not have"
    NoMessage => "it does not have the key `message`"
    NoPart =>
      "it does not have the key `part`, and the rule has a part selector"
    WrongType(Line) => "the value of `line` is not a number"
    WrongType(key) => "the value of `\{key.name()}` is not a text"
    EmptyText(key) => "the value of `\{key.name()}` is empty"
    TextTooLong(key, limit~) =>
      "the value of `\{key.name()}` has more than \{limit} code points"
    ControlCharacter(key) =>
      "the value of `\{key.name()}` has a control character"
    InvalidPartKey(value) => "the value of `part` is not a part key: `\{value}`"
    UnknownPart(part) =>
      "the value of `part` is `\{part}`, and the outline has no such part"
    NotTarget(part) =>
      "the value of `part` is `\{part}`, which is not a target of the request"
    InvalidLine => "the value of `line` is not a whole number of 1 or more"
    LineOutsideDocument(line~, lines~) =>
      "the value of `line` is \{line}, and the document has \{lines} lines"
    LineOutsidePart(line~, part~, first~, last~) =>
      "the value of `line` is \{line}, and the part `\{part}` has the lines \{first} to \{last}"
    LineOfSchemePart(part) =>
      "it has the key `line`, and the part `\{part}` has a selector in a named scheme, so it has no lines"
    InvalidPoints(value) =>
      "the value of `points` is not a points value: `\{value}`"
  }
}

///|
/// The cause for which the library refuses the reply of an extension check
/// (REP-1, LIM-1).
#derive(Eq, Debug)
pub(all) suberror CheckReplyError {
  /// The bytes are not one JSON document of the contract.
  Document(@extension.ReplyError)
  /// The document is not an object.
  NotObject
  /// The object has a key that is not `findings`.
  UnknownKey(@extension.GuestMessage)
  /// The object does not have the key `findings`.
  NoFindings
  /// The value of `findings` is not a list.
  FindingsNotList
  /// The list has more finding objects than the limit.
  TooManyFindings(count~ : Int32, limit~ : Int32)
  /// The finding object at `index`, from 0, is not valid.
  Finding(index~ : Int32, problem~ : CheckFindingProblem)
}

///|
pub extend CheckReplyError with Eq::{equal, not_equal}

///|
pub extend CheckReplyError with @debug.Debug::{to_repr}

///|
/// The cause, as text for a person who corrects an extension.
pub fn CheckReplyError::message(self : CheckReplyError) -> String {
  match self {
    Document(error) => @extension.describe_outline_reply_error(Document(error))
    NotObject => "the reply is not an object"
    UnknownKey(key) =>
      "the reply has the key `\{key}`, which the contract does not have"
    NoFindings => "the reply does not have the key `findings`"
    FindingsNotList => "the value of `findings` is not a list"
    TooManyFindings(count~, limit~) =>
      "the reply has \{count} findings, which exceeds the limit of \{limit} findings"
    Finding(index~, problem~) =>
      "the finding object at index \{index} is not valid: \{problem.message()}"
  }
}

///|
/// One finding object of a valid reply of an extension check (REP-1). The
/// library adds the rule, the severity and the document: a reply has no one of
/// them.
#derive(Eq, Debug)
pub struct CheckFinding {
  /// One line of 1 to 2000 code points, with no control character.
  message : String
  /// A part of the outline of the document. It is a target of the request
  /// for a rule with a part selector.
  part : @view.PartKey?
  /// A line of the document, from 1, inside the part when the object has one.
  line : Int32?
  hint : String?
  points : @knowledge.Points?
}

///|
pub extend CheckFinding with Eq::{equal, not_equal}

///|
pub extend CheckFinding with @debug.Debug::{to_repr}

///|
/// The lines of a document, which the reader of a reply makes only for the
/// first finding object with a line.
priv struct CheckLines {
  text : @text.DocumentText
  mut spans : Array[LineSpan]?
}

///|
fn CheckLines::spans(self : CheckLines) -> Array[LineSpan] {
  match self.spans {
    Some(spans) => spans
    None => {
      let spans = extract_line_spans(self.text)
      self.spans = Some(spans)
      spans
    }
  }
}

///|
/// Checks the message or the hint of a finding object (REP-1): 1 to 2000 code
/// points, and no control character. It stops at the first code point above
/// the limit, so a long text costs a bounded time.
fn checked_finding_text(
  key : CheckFindingKey,
  text : String,
) -> String raise CheckFindingProblem {
  let length = text.length()
  if length == 0 {
    raise EmptyText(key)
  }
  let mut index = 0
  let mut code_points = 0
  while index < length {
    let unit = text.code_unit_at(index).to_int()
    if @extension.is_control_unit(unit) {
      raise ControlCharacter(key)
    }
    let pair = unit >= 0xD800 &&
      unit <= 0xDBFF &&
      index + 1 < length &&
      ({
        let next = text.code_unit_at(index + 1).to_int()
        next >= 0xDC00 && next <= 0xDFFF
      })
    index += if pair { 2 } else { 1 }
    code_points += 1
    if code_points > check_text_max_code_points {
      raise TextTooLong(key, limit=check_text_max_code_points)
    }
  }
  text
}

///|
/// Reads one finding object. `targets` has the targets of the request for a
/// rule with a part selector.
fn read_check_finding(
  item : Json,
  outline : @view.Outline,
  lines : CheckLines,
  targets : ArrayView[@view.PartKey]?,
) -> CheckFinding raise CheckFindingProblem {
  guard item is Object(fields) else { raise NotObject }
  for key, _ in fields {
    match key {
      "message" | "part" | "line" | "hint" | "points" => ()
      _ => raise UnknownKey(@extension.GuestMessage(key))
    }
  }
  let message = match fields.get("message") {
    None => raise NoMessage
    Some(String(text)) => checked_finding_text(Message, text)
    Some(_) => raise WrongType(Message)
  }
  let part : @view.Part? = match fields.get("part") {
    None => {
      if targets is Some(_) {
        raise NoPart
      }
      None
    }
    Some(String(text)) => {
      let key = @view.PartKey(text) catch {
        _ => raise InvalidPartKey(@extension.GuestMessage(text))
      }
      guard outline.part(key) is Some(part) else { raise UnknownPart(key) }
      if targets is Some(keys) && !keys.contains(key) {
        raise NotTarget(key)
      }
      Some(part)
    }
    Some(_) => raise WrongType(Part)
  }
  let line : Int32? = match fields.get("line") {
    None => None
    Some(Number(number, ..)) => {
      guard number >= 1.0 && number <= 2147483647.0 && number == number.floor() else {
        raise InvalidLine
      }
      let line = number.to_int()
      match part {
        None => {
          let count = lines.spans().length()
          if line > count {
            raise LineOutsideDocument(line~, lines=count)
          }
        }
        Some(part) =>
          match part.selector() {
            Scheme(_, _) => raise LineOfSchemePart(part.key())
            TextSpan(range) => {
              let (first, last) = range_line_bounds(lines.spans(), range)
              if line < first || line > last {
                raise LineOutsidePart(line~, part=part.key(), first~, last~)
              }
            }
          }
      }
      Some(line)
    }
    Some(_) => raise WrongType(Line)
  }
  let hint = match fields.get("hint") {
    None => None
    Some(String(text)) => Some(checked_finding_text(Hint, text))
    Some(_) => raise WrongType(Hint)
  }
  let points = match fields.get("points") {
    None => None
    Some(String(text)) =>
      Some(
        @knowledge.Points(text) catch {
          _ => raise InvalidPoints(@extension.GuestMessage(text))
        },
      )
    Some(_) => raise WrongType(Points)
  }
  { message, part: part.map(p => p.key()), line, hint, points, }
}

///|
/// Reads the reply of `check_v1` (REP-1, LIM-1): an object with only the key
/// `findings`, which has a list of at most 10000 finding objects.
///
/// `targets` has the targets of the request for a rule with a part selector:
/// each finding object then names one of them. The reader of the contract
/// checks the bytes, the encoding and the nesting before this function reads a
/// value, so a reply that is nested deep does not stop the program. The result
/// is all of the findings, in the order of the reply, or none.
pub fn read_check_reply(
  reply : BytesView,
  outline : @view.Outline,
  text : @text.DocumentText,
  targets? : ArrayView[@view.PartKey],
) -> ReadOnlyArray[CheckFinding] raise CheckReplyError {
  let document = @extension.read_reply_document(
    reply,
    @extension.ByteLimit::default(),
  ) catch {
    error => raise Document(error)
  }
  guard document is Object(fields) else { raise NotObject }
  for key, _ in fields {
    if key != "findings" {
      raise UnknownKey(@extension.GuestMessage(key))
    }
  }
  guard fields.get("findings") is Some(list) else { raise NoFindings }
  guard list is Array(items) else { raise FindingsNotList }
  if items.length() > check_reply_max_findings {
    raise TooManyFindings(count=items.length(), limit=check_reply_max_findings)
  }
  let lines : CheckLines = { text, spans: None, }
  let findings : Array[CheckFinding] = []
  for index, item in items {
    let finding = read_check_finding(item, outline, lines, targets) catch {
      problem => raise Finding(index~, problem~)
    }
    findings.push(finding)
  }
  ReadOnlyArray::from_array(findings)
}

///|
/// The finding of a failed call or of a reply that is not valid (FAIL-1): an
/// error on the rule pack of the rule, with a message that names the
/// document, the extension and the cause.
fn extension_check_failure(
  origin_path : String,
  name : @extension.ExtensionName,
  bundle : @okf.Bundle,
  doc : @okf.Document,
  cause : String,
) -> Array[@knowledge.Issue] {
  let bounded = @extension.GuestMessage(cause)
  [
    @knowledge.Issue::pack(
      origin_path,
      "\{doc.path()} in the bundle \{bundle.label()}: extension \{name}: \{bounded}",
      severity=Error,
    ),
  ]
}

///|
/// Runs the extension check of `rule` for one document that the rule selects
/// (CALL-1): at most one call of `check_v1`, through the call port that `plan`
/// has for `name` and the rule layer `layer`.
///
/// `counted` has the facts that the rule counts. A document with no selected
/// part, a document outside the scope of the plan, an extension without a
/// call port and a call port that its host stopped give no call and no
/// finding. A failed call and a reply that is not valid give one error
/// finding on the rule pack and no other finding.
fn run_extension_check(
  plan : RulePlan,
  rule : PackRule,
  name : @extension.ExtensionName,
  layer : LayerOrigin,
  origin_path : String,
  bundle : @okf.Bundle,
  doc : @okf.Document,
  counted : @view.ResourceView,
) -> Array[@knowledge.Issue] {
  let targets : Array[@view.PartKey]? = match rule.selector.part {
    None => None
    Some(part_facts) => {
      let keys : Array[@view.PartKey] = []
      for part in counted.parts_matching(part_facts[:]) {
        keys.push(part.key())
      }
      // A document without a selected part costs no call.
      if keys.is_empty() {
        return []
      }
      Some(keys)
    }
  }
  guard plan.ready_port(name, layer, Some(bundle.label())) is Ok(port) else {
    return []
  }
  let text = @text.document_text(doc.text())
  let outline = counted.outline()
  let input = @view.ClassifierInput(
    subject=counted.subject(),
    text~,
    outline~,
    classification=counted.classification(),
  ) catch {
    _ =>
      return extension_check_failure(
        origin_path, name, bundle, doc, "the view of the document is not the view of its text",
      )
  }
  let target_keys = targets.map(keys => keys[:])
  let request = check_request(rule.name, input, targets?=target_keys)
  match call_ready_port(port, check_export(), request) {
    // The plan reports each of these causes one time, and not for each
    // document.
    OutOfScope | NoPort | Stopped => []
    Failed(error) =>
      extension_check_failure(
        origin_path,
        name,
        bundle,
        doc,
        @extension.describe_call_error(error),
      )
    Replied(reply) => {
      let findings = read_check_reply(
        reply,
        outline,
        text,
        targets?=target_keys,
      ) catch {
        error =>
          return extension_check_failure(
            origin_path,
            name,
            bundle,
            doc,
            error.message(),
          )
      }
      let issues : Array[@knowledge.Issue] = []
      // A report has a finding one time, so two finding objects that give
      // equal findings are one finding. The text of a finding object has no
      // control character, so U+0000 keeps the texts of the key apart.
      let seen : Map[(String, @knowledge.Points?), Unit] = Map([])
      for finding in findings {
        // A finding on a part with a range of text and no line has the line
        // where the part starts.
        let line = match (finding.line, finding.part) {
          (Some(line), _) => Some(line)
          (None, Some(key)) =>
            match outline.part(key) {
              Some(part) => part_start_line_in(text, part)
              None => None
            }
          (None, None) => None
        }
        let place = [
          finding.part.map(key => key.as_str()).unwrap_or(""),
          line.map(line => line.to_string()).unwrap_or(""),
          finding.message,
          finding.hint.unwrap_or(""),
        ].join("\u{0}")
        guard !seen.contains((place, finding.points)) else { continue }
        seen[(place, finding.points)] = ()
        issues.push(
          @knowledge.Issue::at(
            bundle,
            doc,
            finding.message,
            line?,
            part?=finding.part,
            hint?=finding.hint,
            points?=finding.points,
          ),
        )
      }
      issues
    }
  }
}
