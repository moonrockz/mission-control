// ResourceView, ViewIdentity, Classifier, ClassifierInput, and build_view.

///|
/// The identity of a resource view: its subject and the fingerprint of the
/// text snapshot it was built from.
#derive(Eq, Compare, Hash, Debug)
pub struct ViewIdentity {
  priv subject : Subject
  priv fingerprint : @text.Fingerprint
}

///|
pub extend ViewIdentity with Eq::{equal, not_equal}

///|
pub extend ViewIdentity with Compare::{compare}

///|
pub extend ViewIdentity with Hash::{hash_combine}

///|
pub extend ViewIdentity with @debug.Debug::{to_repr}

///|
/// The subject of this view identity.
pub fn ViewIdentity::subject(self : ViewIdentity) -> Subject {
  self.subject
}

///|
/// The text fingerprint of this view identity.
pub fn ViewIdentity::fingerprint(self : ViewIdentity) -> @text.Fingerprint {
  self.fingerprint
}

///|
/// Raised when constructing a `ResourceView` breaks an invariant between the
/// view, its outline, and its classification.
#derive(Eq, Debug)
pub(all) suberror ViewError {
  /// The classification's subject does not match the view's subject.
  SubjectMismatch(expected~ : Subject, actual~ : Subject)
  /// The classification's fingerprint does not match the view's fingerprint.
  FingerprintMismatch(
    expected~ : @text.Fingerprint,
    actual~ : @text.Fingerprint,
  )
  /// The classification's outline digest does not match the outline's digest.
  OutlineDigestMismatch(expected~ : OutlineDigest, actual~ : OutlineDigest)
  /// The outline's text length does not match the text passed to `build_view`.
  TextLengthMismatch(expected~ : Int32, actual~ : Int32)
  /// A fact refers to a part key that does not exist in the outline.
  UnknownPart(target~ : Target)
  /// A `Within` fact has a range outside the text range of its part, or the
  /// part does not have a `TextSpan` selector.
  RangeOutsidePart(target~ : Target)
}

///|
pub extend ViewError with Eq::{equal, not_equal}

///|
pub extend ViewError with @debug.Debug::{to_repr}

///|
/// The one read model: the subject, text fingerprint, validated outline, and
/// classification of one text snapshot of a resource.
pub struct ResourceView {
  priv subject : Subject
  priv fingerprint : @text.Fingerprint
  priv outline : Outline
  priv classification : Classification
  /// The views that `ResourceView::trusted_by` made from this view, with the
  /// origin of each one. A second call with the same origin gives the view of
  /// the first call. The list has no effect on the result of a function, so it
  /// is not a part of `Eq` or `Debug`.
  priv trusted : Array[(FactOrigin, ResourceView)]
}

///|
/// Two views are equal when their subjects, fingerprints, outlines and
/// classifications are equal. A view is equal to itself without a comparison
/// of these parts.
pub impl Eq for ResourceView with fn equal(self, other) {
  physical_equal(self, other) ||
  (
    self.subject == other.subject &&
    self.fingerprint == other.fingerprint &&
    self.outline == other.outline &&
    self.classification == other.classification
  )
}

///|
pub impl @debug.Debug for ResourceView with fn to_repr(self) {
  @debug.Repr::record({
    "subject": @debug.Repr(self.subject),
    "fingerprint": @debug.Repr(self.fingerprint),
    "outline": @debug.Repr(self.outline),
    "classification": @debug.Repr(self.classification),
  })
}

///|
pub extend ResourceView with Eq::{equal, not_equal}

///|
pub extend ResourceView with @debug.Debug::{to_repr}

///|
fn validate_target_in_outline(
  outline : Outline,
  target : Target,
) -> Unit raise ViewError {
  match target {
    Whole => ()
    Part(key) => if outline.part(key) is None { raise UnknownPart(target~) }
    Within(key, range) =>
      match outline.part(key) {
        None => raise UnknownPart(target~)
        Some(part) =>
          match part.selector() {
            TextSpan(part_range) =>
              if range.start() < part_range.start() ||
                range.end() > part_range.end() {
                raise RangeOutsidePart(target~)
              }
            Scheme(_, _) => raise RangeOutsidePart(target~)
          }
      }
  }
}

///|
/// Constructs a validated `ResourceView`, verifying that the classification
/// matches `subject`, `fingerprint`, and `outline.digest()`, and that every
/// fact target exists within `outline`.
pub fn ResourceView::ResourceView(
  subject~ : Subject,
  fingerprint~ : @text.Fingerprint,
  outline~ : Outline,
  classification~ : Classification,
) -> ResourceView raise ViewError {
  if classification.subject() != subject {
    raise SubjectMismatch(expected=subject, actual=classification.subject())
  }
  if classification.fingerprint() != fingerprint {
    raise FingerprintMismatch(
      expected=fingerprint,
      actual=classification.fingerprint(),
    )
  }
  let digest = outline.digest()
  if classification.outline() != digest {
    raise OutlineDigestMismatch(
      expected=digest,
      actual=classification.outline(),
    )
  }
  let subject_iri = subject.iri().as_str()
  for q in classification.dataset().quads() {
    if decode_quad(subject_iri, q) is Some((fact, _)) {
      validate_target_in_outline(outline, fact.target())
    }
  }
  { subject, fingerprint, outline, classification, trusted: [], }
}

///|
/// The subject of this view.
pub fn ResourceView::subject(self : ResourceView) -> Subject {
  self.subject
}

///|
/// The fingerprint of the resource text this view was built from.
pub fn ResourceView::fingerprint(self : ResourceView) -> @text.Fingerprint {
  self.fingerprint
}

///|
/// The view identity `(subject, fingerprint)`.
pub fn ResourceView::identity(self : ResourceView) -> ViewIdentity {
  { subject: self.subject, fingerprint: self.fingerprint, }
}

///|
/// True when `fingerprint` equals this view's fingerprint.
pub fn ResourceView::is_current(
  self : ResourceView,
  fingerprint : @text.Fingerprint,
) -> Bool {
  self.fingerprint == fingerprint
}

///|
/// The bound resource identifier, or `None` when the subject is unbound.
pub fn ResourceView::resource_id(self : ResourceView) -> @resource.ResourceId? {
  self.subject.resource_id()
}

///|
/// The validated outline of the resource.
pub fn ResourceView::outline(self : ResourceView) -> Outline {
  self.outline
}

///|
/// The classification of the resource.
pub fn ResourceView::classification(self : ResourceView) -> Classification {
  self.classification
}

///|
/// Returns a view with the same subject, fingerprint, and outline, containing
/// only the origin statements that `origin` trusts.
///
/// The view keeps the result. A second call with the same origin gives the
/// same view and does not filter the statements again.
pub fn ResourceView::trusted_by(
  self : ResourceView,
  origin : FactOrigin,
) -> ResourceView {
  for entry in self.trusted {
    if entry.0 == origin {
      return entry.1
    }
  }
  let view : ResourceView = {
    subject: self.subject,
    fingerprint: self.fingerprint,
    outline: self.outline,
    classification: self.classification.trusted_by(origin),
    trusted: [],
  }
  self.trusted.push((origin, view))
  view
}

///|
/// All parts in outline order that have `type: type_`, each returned once even
/// when the fact has multiple origins.
pub fn ResourceView::parts_with(
  self : ResourceView,
  type_~ : String,
) -> ReadOnlyArray[Part] {
  let type_key = FactKey::type_key()
  let out : Array[Part] = []
  for part in self.outline.all_parts() {
    if self.classification.has_fact(Part(part.key()), type_key, type_) {
      out.push(part)
    }
  }
  ReadOnlyArray::from_array(out[:])
}

///|
/// All parts in outline order that have every `(key, value)` fact.
pub fn ResourceView::parts_matching(
  self : ResourceView,
  facts : ArrayView[(FactKey, String)],
) -> ReadOnlyArray[Part] {
  let out : Array[Part] = []
  for part in self.outline.all_parts() {
    let target = Target::Part(part.key())
    let mut all_match = true
    for pair in facts {
      if !self.classification.has_fact(target, pair.0, pair.1) {
        all_match = false
        break
      }
    }
    if all_match {
      out.push(part)
    }
  }
  ReadOnlyArray::from_array(out[:])
}

///|
/// All distinct values of `key` for `target`.
pub fn ResourceView::values_of(
  self : ResourceView,
  target : Target,
  key : FactKey,
) -> ReadOnlyArray[String] {
  self.classification.values_of(target, key)
}

///|
/// The first value of `key` for `target`, if any.
pub fn ResourceView::value_of(
  self : ResourceView,
  target : Target,
  key : FactKey,
) -> String? {
  self.classification.value_of(target, key)
}

///|
/// True when `(target, key, value)` is present under at least one origin.
pub fn ResourceView::has_fact(
  self : ResourceView,
  target : Target,
  key : FactKey,
  value : String,
) -> Bool {
  self.classification.has_fact(target, key, value)
}

///|
/// All `(range, value)` pairs for `key` within `part_key`, in text order.
pub fn ResourceView::ranges_in(
  self : ResourceView,
  part_key : PartKey,
  key : FactKey,
) -> ReadOnlyArray[(@text.TextRange, String)] {
  self.classification.ranges_in(part_key, key)
}

///|
/// All origins of `(target, key, value)`, in `FactOrigin` order.
pub fn ResourceView::origins_of(
  self : ResourceView,
  target : Target,
  key : FactKey,
  value : String,
) -> ReadOnlyArray[FactOrigin] {
  self.classification.origins_of(target, key, value)
}

///|
/// All values of `key` in the asserted facts about the full resource
/// (excluding metadata-only facts).
pub fn ResourceView::asserted_values(
  self : ResourceView,
  key : FactKey,
) -> ReadOnlyArray[String] {
  self.classification.asserted_values(key)
}

///|
/// Every distinct fact in the view, one time each.
pub fn ResourceView::facts(self : ResourceView) -> ReadOnlyArray[Fact] {
  self.classification.facts()
}

///|
/// Every distinct fact in the view together with its origins and asserted
/// origins.
pub fn ResourceView::fact_entries(
  self : ResourceView,
) -> ReadOnlyArray[FactEntry] {
  self.classification.fact_entries()
}

///|
/// The read-only input passed to a `Classifier`, holding the subject, text,
/// outline, and only the facts so far that the classifier's origin trusts.
#derive(Eq, Debug)
pub struct ClassifierInput {
  priv subject : Subject
  priv text : @text.DocumentText
  priv outline : Outline
  priv classification : Classification
}

///|
pub extend ClassifierInput with Eq::{equal, not_equal}

///|
pub extend ClassifierInput with @debug.Debug::{to_repr}

///|
/// Constructs a validated `ClassifierInput` (useful for wrapper classifiers
/// and unit tests), refusing mismatched subject, fingerprint, text length, or
/// outline digest.
pub fn ClassifierInput::ClassifierInput(
  subject~ : Subject,
  text~ : @text.DocumentText,
  outline~ : Outline,
  classification~ : Classification,
) -> ClassifierInput raise ViewError {
  let text_len = text.length()
  if outline.text_length() != text_len {
    raise TextLengthMismatch(expected=text_len, actual=outline.text_length())
  }
  let fp = @text.fingerprint(text)
  if classification.subject() != subject {
    raise SubjectMismatch(expected=subject, actual=classification.subject())
  }
  if classification.fingerprint() != fp {
    raise FingerprintMismatch(expected=fp, actual=classification.fingerprint())
  }
  let digest = outline.digest()
  if classification.outline() != digest {
    raise OutlineDigestMismatch(
      expected=digest,
      actual=classification.outline(),
    )
  }
  { subject, text, outline, classification, }
}

///|
/// The subject being classified.
pub fn ClassifierInput::subject(self : ClassifierInput) -> Subject {
  self.subject
}

///|
/// The normalized text of the resource.
pub fn ClassifierInput::text(self : ClassifierInput) -> @text.DocumentText {
  self.text
}

///|
/// The validated outline of the resource.
pub fn ClassifierInput::outline(self : ClassifierInput) -> Outline {
  self.outline
}

///|
/// The trusted classification accumulated so far.
pub fn ClassifierInput::classification(
  self : ClassifierInput,
) -> Classification {
  self.classification
}

///|
/// All parts in outline order that have `type: type_` among the trusted facts
/// so far.
pub fn ClassifierInput::parts_with(
  self : ClassifierInput,
  type_~ : String,
) -> ReadOnlyArray[Part] {
  let type_key = FactKey::type_key()
  let out : Array[Part] = []
  for part in self.outline.all_parts() {
    if self.classification.has_fact(Part(part.key()), type_key, type_) {
      out.push(part)
    }
  }
  ReadOnlyArray::from_array(out[:])
}

///|
/// All distinct values of `key` for `target` among the trusted facts so far.
pub fn ClassifierInput::values_of(
  self : ClassifierInput,
  target : Target,
  key : FactKey,
) -> ReadOnlyArray[String] {
  self.classification.values_of(target, key)
}

///|
/// The first value of `key` for `target` among the trusted facts so far.
pub fn ClassifierInput::value_of(
  self : ClassifierInput,
  target : Target,
  key : FactKey,
) -> String? {
  self.classification.value_of(target, key)
}

///|
/// True when `(target, key, value)` is present among the trusted facts so far.
pub fn ClassifierInput::has_fact(
  self : ClassifierInput,
  target : Target,
  key : FactKey,
  value : String,
) -> Bool {
  self.classification.has_fact(target, key, value)
}

///|
/// All `(range, value)` pairs for `key` within `part_key` among the trusted
/// facts so far.
pub fn ClassifierInput::ranges_in(
  self : ClassifierInput,
  part_key : PartKey,
  key : FactKey,
) -> ReadOnlyArray[(@text.TextRange, String)] {
  self.classification.ranges_in(part_key, key)
}

///|
/// All values of `key` in the trusted asserted facts about the full resource
/// so far (excluding metadata-only facts).
pub fn ClassifierInput::asserted_values(
  self : ClassifierInput,
  key : FactKey,
) -> ReadOnlyArray[String] {
  self.classification.asserted_values(key)
}

///|
/// All distinct trusted facts so far.
pub fn ClassifierInput::facts(self : ClassifierInput) -> ReadOnlyArray[Fact] {
  self.classification.facts()
}

///|
/// A copy with the same subject, text, and outline, and every fact except the
/// facts of `key` (removed from both statements and `asserted_values`).
/// Does not change `self`.
pub fn ClassifierInput::without_key(
  self : ClassifierInput,
  key : FactKey,
) -> ClassifierInput {
  {
    subject: self.subject,
    text: self.text,
    outline: self.outline,
    classification: self.classification.without_key(key),
  }
}

///|
/// Adds facts about a resource and its parts without assigning origins.
pub(open) trait Classifier {
  fn name(Self) -> String
  fn classify(Self, ClassifierInput) -> ReadOnlyArray[Fact]
}

///|
/// Functional adapter wrapping a named classification function as a `Classifier`.
pub struct FnClassifier {
  priv label : String
  priv run : (ClassifierInput) -> ReadOnlyArray[Fact]
}

///|
/// Creates a `FnClassifier` from `name` and `run`.
pub fn FnClassifier::FnClassifier(
  name~ : String,
  run~ : (ClassifierInput) -> ReadOnlyArray[Fact],
) -> FnClassifier {
  { label: name, run, }
}

///|
pub impl Classifier for FnClassifier with fn name(self) {
  self.label
}

///|
pub impl Classifier for FnClassifier with fn classify(self, input) {
  (self.run)(input)
}

///|
pub extend FnClassifier with Classifier::{name, classify}

///|
/// Runs `classifiers` in one pass in caller order over `outline` and `text`,
/// starting from `metadata_facts` (not in `asserted`) and `caller_facts`
/// (where `Whole` facts are recorded in `asserted`).
///
/// Each classifier receives only the facts so far that its origin trusts, and
/// every fact it returns receives its origin. The outline is never modified.
pub fn build_view(
  subject~ : Subject,
  text~ : @text.DocumentText,
  outline~ : Outline,
  metadata_facts~ : ArrayView[(Fact, FactOrigin)] = [],
  caller_facts~ : ArrayView[(Fact, FactOrigin)] = [],
  classifiers~ : ArrayView[(&Classifier, FactOrigin)] = [],
) -> ResourceView raise ViewError {
  if outline.text_length() != text.length() {
    raise TextLengthMismatch(
      expected=text.length(),
      actual=outline.text_length(),
    )
  }
  let fingerprint = @text.fingerprint(text)
  let digest = outline.digest()
  let mut classification = Classification::of_facts(
    subject~,
    fingerprint~,
    outline=digest,
    metadata_facts~,
    asserted_facts=caller_facts,
  )
  for entry in classifiers {
    let (classifier, origin) = entry
    let input : ClassifierInput = {
      subject,
      text,
      outline,
      classification: classification.trusted_by(origin),
    }
    let produced = classifier.classify(input)
    if !produced.is_empty() {
      let tagged : Array[(Fact, FactOrigin)] = []
      for fact in produced {
        tagged.push((fact, origin))
      }
      let delta = Classification::of_facts(
        subject~,
        fingerprint~,
        outline=digest,
        asserted_facts=tagged[:],
      )
      classification = classification.merge(delta) catch {
        _ => abort("delta shares subject, fingerprint, and outline digest")
      }
    }
  }
  ResourceView(subject~, fingerprint~, outline~, classification~)
}
