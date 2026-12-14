// The extension classifier of a rule pack (the change
// `add-classifier-extensions`): the export, the request, the reply, and the
// classifier that calls the call port of its rule layer.

///|
/// The most extension classifiers that one rule plan admits (LIM-1).
pub let admission_max_extension_classifiers : Int32 = 32

///|
/// The export that an extension classifier calls: `classify_v1`.
pub fn classify_export() -> @extension.ExportName {
  @extension.ExportName(function="classify", version=1) catch {
    _ => abort("classify_v1 is a valid export name")
  }
}

///|
/// Writes the request of an extension classifier (REQ-1): a JSON object with
/// the key `classifier`, which has the name of the rule, and then the key
/// `view`, which has the input of a Rego classifier at the same place.
///
/// The writer adds no path, no identifier of the document, no origin and no
/// time. A fact of the caller is in the view with its value, and that value
/// can be an identifier: the containment fact `member-of` of a document of a
/// live OpenSpec change. Equal inputs give equal bytes. A surrogate that is not in a pair becomes U+FFFD,
/// so the bytes are valid UTF-8 for each text.
pub fn classify_request(
  classifier : @knowledge.RuleName,
  input : @view.ClassifierInput,
) -> Bytes {
  let buf = StringBuilder()
  buf.write_string("{\"classifier\":")
  @extension.write_json_text(buf, classifier.to_string())
  buf.write_string(",\"view\":")
  buf.write_string(build_rego_classifier_input(input).to_json_string())
  buf.write_char('}')
  @utf8.encode(buf.to_string())
}

///|
/// The cause for which the library refuses the reply of an extension
/// classifier (REP-1).
#derive(Eq, Debug)
pub(all) suberror ClassifyReplyError {
  /// The bytes are not one JSON document of the contract.
  Document(@extension.ReplyError)
  /// The document is not an object.
  NotObject
  /// The object has a key that is not `facts`.
  UnknownKey(@extension.GuestMessage)
  /// The object does not have the key `facts`.
  NoFacts
  /// The value of `facts` is not a list.
  FactsNotList
  /// A number of the reply is not a number that the library can read.
  InvalidNumber
  /// A fact object breaks a rule of the output of a Rego classifier, or the
  /// list breaks an output limit.
  Facts(RegoClassifierDecodeError)
}

///|
pub extend ClassifyReplyError with Eq::{equal, not_equal}

///|
pub extend ClassifyReplyError with @debug.Debug::{to_repr}

///|
/// The cause, as text for a person who corrects an extension.
pub fn ClassifyReplyError::message(self : ClassifyReplyError) -> String {
  match self {
    Document(error) => @extension.describe_outline_reply_error(Document(error))
    NotObject => "the reply is not an object"
    UnknownKey(key) =>
      "the reply has the key `\{key}`, which the contract does not have"
    NoFacts => "the reply does not have the key `facts`"
    FactsNotList => "the value of `facts` is not a list"
    InvalidNumber => "the reply has a number that is not valid"
    Facts(error) => error.message()
  }
}

///|
/// Reads the reply of `classify_v1` (REP-1, LIM-1): an object with only the
/// key `facts`, which has a list of the fact objects of a Rego classifier.
///
/// The reader of the contract checks the bytes, the encoding and the nesting
/// before this function reads a value, so a reply that is nested deep does
/// not stop the program. The result is all of the facts or none.
pub fn read_classify_reply(
  reply : BytesView,
  outline : @view.Outline,
  text : @text.DocumentText,
  limits : RegoClassifierLimits,
) -> ReadOnlyArray[@view.Fact] raise ClassifyReplyError {
  let document = @extension.read_reply_document(
    reply,
    @extension.ByteLimit::default(),
  ) catch {
    error => raise Document(error)
  }
  guard document is Object(fields) else { raise NotObject }
  for key, _ in fields {
    if key != "facts" {
      raise UnknownKey(@extension.GuestMessage(key))
    }
  }
  guard fields.get("facts") is Some(facts) else { raise NoFacts }
  guard facts is Array(_) else { raise FactsNotList }
  let raw = @value.Value::from_json(facts) catch { _ => raise InvalidNumber }
  decode_rego_classifier_output(raw, outline, text, limits) catch {
    error => raise Facts(error)
  }
}

///|
/// The way from a classifier of a rule plan to an extension: the plan, the
/// rule layer of the rule source, and the bundle of the document.
priv struct ExtensionCall {
  plan : RulePlan
  layer : LayerOrigin
  bundle : @okf.BundleLabel?
}

///|
/// Runtime `@view.Classifier` of one classifier rule that names an extension.
priv struct ExtensionClassifier {
  name : @knowledge.RuleName
  in_selector : Selector?
  body : ExtensionClassifierBody
  doc_context : (@okf.Bundle, @okf.Document)?
  limits : RegoClassifierLimits
  /// `None` for a classifier that no rule plan made: it gives no fact.
  call : ExtensionCall?
}

///|
/// The fact of a failed call (FAIL-1), with the value form of a failed Rego
/// classifier and a cause that names the extension.
fn ExtensionClassifier::problem_fact(
  self : ExtensionClassifier,
  cause : String,
) -> ReadOnlyArray[@view.Fact] {
  let bounded = @extension.GuestMessage(cause)
  let message = "\{self.name} in \{self.body.source.label()}: extension \{self.body.extension}: \{bounded}"
  [@view.Fact(target=Whole, key=classifier_problem_key(), value=message)]
}

///|
impl @view.Classifier for ExtensionClassifier with fn name(self) {
  self.name.to_string()
}

///|
impl @view.Classifier for ExtensionClassifier with fn classify(self, input) {
  if self.in_selector is Some(selector) &&
    !selector_matches_for_classifier(selector, self.doc_context, input) {
    return []
  }
  guard self.call is Some(call) else { return [] }
  let outcome = call.plan.call_extension_for(
    self.body.extension,
    call.layer,
    call.bundle,
    classify_export(),
    () => classify_request(self.name, input),
  )
  match outcome {
    // The plan reports each of these causes one time, and not for each
    // document.
    OutOfScope | NoPort | Stopped => []
    Failed(error) => self.problem_fact(@extension.describe_call_error(error))
    Replied(reply) =>
      read_classify_reply(reply, input.outline(), input.text(), self.limits) catch {
        error => self.problem_fact(error.message())
      }
  }
}
