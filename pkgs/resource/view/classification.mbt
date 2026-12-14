// Classification wrapper over @rdf.Dataset with named origin graphs and
// asserted full-resource statements.

///|
/// Raised when two classifications cannot be merged because their subject,
/// text fingerprint, or outline digest differ.
#derive(Eq, Debug)
pub(all) suberror ClassificationError {
  SubjectMismatch(left~ : Subject, right~ : Subject)
  FingerprintMismatch(left~ : @text.Fingerprint, right~ : @text.Fingerprint)
  OutlineDigestMismatch(left~ : OutlineDigest, right~ : OutlineDigest)
}

///|
pub extend ClassificationError with Eq::{equal, not_equal}

///|
pub extend ClassificationError with @debug.Debug::{to_repr}

///|
/// The facts about one text snapshot and one outline of one resource.
///
/// Every statement is stored in the named graph of its `FactOrigin`, with no
/// blank nodes and no statements in the default graph. `asserted` records the
/// subset of `Target::Whole` statements that came from a classifier or caller
/// rather than document metadata.
///
/// Two more fields make a query fast and are not part of the value: equality
/// and the debug text use only the first five fields. `subject_iri` is the IRI
/// of `subject`. `groups` holds `statements` grouped by target. It is made at
/// the first query, because a view build makes many classifications that get
/// no query, and it always agrees with `statements`.
pub struct Classification {
  priv subject : Subject
  priv fingerprint : @text.Fingerprint
  priv outline : OutlineDigest
  priv statements : @rdf.Dataset
  priv asserted : @rdf.Dataset
  priv subject_iri : @rdf.Iri
  priv mut groups : FactGroups?
}

///|
pub impl Eq for Classification with fn equal(self, other) {
  self.subject == other.subject &&
  self.fingerprint == other.fingerprint &&
  self.outline == other.outline &&
  self.statements == other.statements &&
  self.asserted == other.asserted
}

///|
pub impl @debug.Debug for Classification with fn to_repr(self) {
  @debug.Repr::record({
    "subject": @debug.Repr(self.subject),
    "fingerprint": @debug.Repr(self.fingerprint),
    "outline": @debug.Repr(self.outline),
    "statements": @debug.Repr(self.statements),
    "asserted": @debug.Repr(self.asserted),
  })
}

///|
pub extend Classification with Eq::{equal, not_equal}

///|
pub extend Classification with @debug.Debug::{to_repr}

///|
/// The statement of `fact` under `origin`, for a subject that has the IRI
/// `subject_iri`.
fn fact_quad(
  subject_iri : @rdf.Iri,
  fact : Fact,
  origin : FactOrigin,
) -> @rdf.Quad {
  @rdf.Quad(
    graph=origin.graph_name(),
    subject=IriSubject(fact.target().iri_of(subject_iri)),
    predicate=fact.key().predicate_iri(),
    object=fact.object_term(),
  )
}

///|
fn parse_non_neg_int(text : String) -> Int32? {
  if text.is_empty() {
    return None
  }
  let mut acc : Int64 = 0
  for ch in text {
    if ch < '0' || ch > '9' {
      return None
    }
    acc = acc * 10L + (ch.to_int() - '0'.to_int()).to_int64()
    if acc > 2147483647L {
      return None
    }
  }
  Some(acc.to_int())
}

///|
fn decode_target(subject_iri : String, quad_subject : @rdf.Subject) -> Target? {
  guard quad_subject is IriSubject(iri) else { return None }
  let text = iri.as_str()
  if text == subject_iri {
    return Some(Whole)
  }
  let prefix = subject_iri + part_marker
  guard text.has_prefix(prefix) else { return None }
  let rest = text.unsafe_substring(start=prefix.length(), end=text.length())
  match rest.find(range_marker) {
    None => {
      let key = PartKey(rest) catch { _ => return None }
      Some(Part(key))
    }
    Some(idx) => {
      let key_str = rest.unsafe_substring(start=0, end=idx)
      let range_str = rest.unsafe_substring(
        start=idx + range_marker.length(),
        end=rest.length(),
      )
      guard range_str.find(",") is Some(comma) else { return None }
      let start_str = range_str.unsafe_substring(start=0, end=comma)
      let end_str = range_str.unsafe_substring(
        start=comma + 1,
        end=range_str.length(),
      )
      guard parse_non_neg_int(start_str) is Some(start) &&
        parse_non_neg_int(end_str) is Some(end) else {
        return None
      }
      let key = PartKey(key_str) catch { _ => return None }
      let range = @text.TextRange(start~, end~) catch { _ => return None }
      Some(Within(key, range))
    }
  }
}

///|
fn decode_origin(graph : @rdf.GraphName) -> FactOrigin? {
  guard graph is NamedGraph(iri) else { return None }
  let text = iri.as_str()
  match text {
    "urn:mc:origin:resource" => Some(OfResource)
    "urn:mc:origin:built-in" => Some(BuiltIn)
    "urn:mc:origin:policy-root" => Some(PolicyRoot)
    "urn:mc:origin:command-line" => Some(CommandLine)
    _ => {
      let prefix = "urn:mc:origin:bundle:"
      guard text.has_prefix(prefix) else { return None }
      let encoded = text.unsafe_substring(
        start=prefix.length(),
        end=text.length(),
      )
      guard percent_decode(encoded) is Some(raw) else { return None }
      let label = LayerLabel(raw) catch { _ => return None }
      Some(BundleLayer(label))
    }
  }
}

///|
fn decode_quad(subject_iri : String, quad : @rdf.Quad) -> (Fact, FactOrigin)? {
  guard decode_target(subject_iri, quad.subject()) is Some(target) else {
    return None
  }
  guard decode_origin(quad.graph()) is Some(origin) else { return None }
  let pred = quad.predicate().as_str()
  if pred == @rdf.Iri::rdf_type().as_str() {
    guard quad.object() is IriObject(obj_iri) else { return None }
    let obj_str = obj_iri.as_str()
    let prefix = "urn:mc:type:"
    guard obj_str.has_prefix(prefix) else { return None }
    let encoded = obj_str.unsafe_substring(
      start=prefix.length(),
      end=obj_str.length(),
    )
    guard percent_decode(encoded) is Some(value) else { return None }
    Some((Fact(target~, key=FactKey::type_key(), value~), origin))
  } else {
    let prefix = "urn:mc:fact:"
    guard pred.has_prefix(prefix) else { return None }
    let encoded_key = pred.unsafe_substring(
      start=prefix.length(),
      end=pred.length(),
    )
    guard percent_decode(encoded_key) is Some(key_str) else { return None }
    let key = FactKey(key_str) catch { _ => return None }
    guard quad.object() is LiteralObject(Plain(value)) else { return None }
    Some((Fact(target~, key~, value~), origin))
  }
}

///|
/// An empty classification for one subject, one text fingerprint, and one
/// outline digest (the identity element of `Classification::merge`).
pub fn Classification::empty(
  subject~ : Subject,
  fingerprint~ : @text.Fingerprint,
  outline~ : OutlineDigest,
) -> Classification {
  {
    subject,
    fingerprint,
    outline,
    statements: @rdf.Dataset::empty(),
    asserted: @rdf.Dataset::empty(),
    subject_iri: subject.iri(),
    groups: None,
  }
}

///|
/// A classification of the same subject, fingerprint and outline digest with
/// other statements. The statements must come from `fact_quad` for the same
/// subject.
fn Classification::with_datasets(
  self : Classification,
  statements~ : @rdf.Dataset,
  asserted~ : @rdf.Dataset,
) -> Classification {
  {
    subject: self.subject,
    fingerprint: self.fingerprint,
    outline: self.outline,
    statements,
    asserted,
    subject_iri: self.subject_iri,
    groups: None,
  }
}

///|
/// Builds a classification from metadata facts (not recorded in `asserted`)
/// and asserted facts (where `Target::Whole` statements are also recorded in
/// `asserted`).
pub fn Classification::of_facts(
  subject~ : Subject,
  fingerprint~ : @text.Fingerprint,
  outline~ : OutlineDigest,
  metadata_facts~ : ArrayView[(Fact, FactOrigin)] = [],
  asserted_facts~ : ArrayView[(Fact, FactOrigin)] = [],
) -> Classification {
  let subject_iri = subject.iri()
  let stmt_quads : Array[@rdf.Quad] = []
  let asserted_quads : Array[@rdf.Quad] = []
  for entry in metadata_facts {
    stmt_quads.push(fact_quad(subject_iri, entry.0, entry.1))
  }
  for entry in asserted_facts {
    let q = fact_quad(subject_iri, entry.0, entry.1)
    stmt_quads.push(q)
    if entry.0.target() is Whole {
      asserted_quads.push(q)
    }
  }
  {
    subject,
    fingerprint,
    outline,
    statements: @rdf.Dataset(stmt_quads),
    asserted: @rdf.Dataset(asserted_quads),
    subject_iri,
    groups: None,
  }
}

///|
/// Returns a new classification with `fact` added under `origin`.
/// When `asserted` is true (default) and `fact.target()` is `Whole`, the
/// statement is also recorded in the asserted set.
pub fn Classification::with_fact(
  self : Classification,
  fact : Fact,
  origin : FactOrigin,
  asserted~ : Bool = true,
) -> Classification {
  let q = fact_quad(self.subject_iri, fact, origin)
  let next_statements = self.statements.with_quad(q)
  let next_asserted = if asserted && fact.target() is Whole {
    self.asserted.with_quad(q)
  } else {
    self.asserted
  }
  self.with_datasets(statements=next_statements, asserted=next_asserted)
}

///|
/// Merges two classifications of the same subject, fingerprint, and outline
/// digest via set union on both statements and asserted statements.
pub fn Classification::merge(
  self : Classification,
  other : Classification,
) -> Classification raise ClassificationError {
  if self.subject != other.subject {
    raise SubjectMismatch(left=self.subject, right=other.subject)
  }
  if self.fingerprint != other.fingerprint {
    raise FingerprintMismatch(left=self.fingerprint, right=other.fingerprint)
  }
  if self.outline != other.outline {
    raise OutlineDigestMismatch(left=self.outline, right=other.outline)
  }
  self.with_datasets(
    statements=self.statements.merge(other.statements),
    asserted=self.asserted.merge(other.asserted),
  )
}

///|
fn filter_dataset_trusted(
  dataset : @rdf.Dataset,
  origin : FactOrigin,
) -> @rdf.Dataset {
  dataset.filter(q => {
    decode_origin(q.graph()) is Some(quad_origin) && origin.trusts(quad_origin)
  })
}

///|
/// Returns a classification holding only the origin statements that `origin`
/// trusts (filtering each origin statement individually, including in the
/// asserted set).
pub fn Classification::trusted_by(
  self : Classification,
  origin : FactOrigin,
) -> Classification {
  let statements = filter_dataset_trusted(self.statements, origin)
  // `asserted` is a subset of `statements`, so keeping every statement means
  // every asserted statement is kept as well, and cached `groups` stay valid.
  if statements.length() == self.statements.length() {
    return self
  }
  self.with_datasets(
    statements~,
    asserted=filter_dataset_trusted(self.asserted, origin),
  )
}

///|
fn filter_dataset_without_key(
  dataset : @rdf.Dataset,
  predicate : @rdf.Iri,
) -> @rdf.Dataset {
  dataset.filter(q => q.predicate() != predicate)
}

///|
/// Returns a classification with every statement for `key` removed (from both
/// statements and asserted statements).
pub fn Classification::without_key(
  self : Classification,
  key : FactKey,
) -> Classification {
  let pred = key.predicate_iri()
  let statements = filter_dataset_without_key(self.statements, pred)
  if statements.length() == self.statements.length() {
    return self
  }
  self.with_datasets(
    statements~,
    asserted=filter_dataset_without_key(self.asserted, pred),
  )
}

///|
/// The subject of this classification.
pub fn Classification::subject(self : Classification) -> Subject {
  self.subject
}

///|
/// The fingerprint of the resource text.
pub fn Classification::fingerprint(self : Classification) -> @text.Fingerprint {
  self.fingerprint
}

///|
/// The digest of the resource outline.
pub fn Classification::outline(self : Classification) -> OutlineDigest {
  self.outline
}

///|
/// The underlying RDF dataset of all fact statements (in named origin graphs,
/// with no blank nodes).
pub fn Classification::dataset(self : Classification) -> @rdf.Dataset {
  self.statements
}

///|
/// The underlying RDF dataset of asserted full-resource statements (excluding
/// metadata facts).
pub fn Classification::asserted_dataset(self : Classification) -> @rdf.Dataset {
  self.asserted
}

///|
/// True when the classification contains no statements.
pub fn Classification::is_empty(self : Classification) -> Bool {
  self.statements.is_empty()
}

///|
/// The statements grouped by target. The first call makes the groups and
/// keeps them. The groups hold the statements of `self.statements` and no
/// other ones, so the result is the same for each call.
fn Classification::fact_groups(self : Classification) -> FactGroups {
  match self.groups {
    Some(groups) => groups
    None => {
      let groups = FactGroups::of(self.statements, self.subject_iri.as_str())
      self.groups = Some(groups)
      groups
    }
  }
}

///|
/// The statements about `target`, in the order of the dataset.
fn Classification::statements_about(
  self : Classification,
  target : Target,
) -> Array[@rdf.Quad] {
  self.fact_groups().about(target.iri_text(self.subject_iri.as_str()))
}

///|
/// Returns every distinct fact in deterministic order, with all of its origins
/// and asserted origins (each sorted in `FactOrigin` order).
pub fn Classification::fact_entries(
  self : Classification,
) -> ReadOnlyArray[FactEntry] {
  let subject_iri = self.subject_iri.as_str()
  let origins_by_fact : Map[Fact, Array[FactOrigin]] = Map([])
  let asserted_by_fact : Map[Fact, Array[FactOrigin]] = Map([])
  for q in self.statements.quads() {
    if decode_quad(subject_iri, q) is Some((fact, origin)) {
      match origins_by_fact.get(fact) {
        Some(list) => if !list.contains(origin) { list.push(origin) }
        None => origins_by_fact[fact] = [origin]
      }
    }
  }
  for q in self.asserted.quads() {
    if decode_quad(subject_iri, q) is Some((fact, origin)) {
      match asserted_by_fact.get(fact) {
        Some(list) => if !list.contains(origin) { list.push(origin) }
        None => asserted_by_fact[fact] = [origin]
      }
    }
  }
  let facts : Array[Fact] = []
  for fact, _ in origins_by_fact {
    facts.push(fact)
  }
  facts.sort_by((a, b) => a.compare(b))
  let entries : Array[FactEntry] = []
  for fact in facts {
    let origins = origins_by_fact.get(fact).unwrap_or([])
    origins.sort_by((a, b) => a.compare(b))
    let asserted_origins = asserted_by_fact.get(fact).unwrap_or([])
    asserted_origins.sort_by((a, b) => a.compare(b))
    entries.push({
      fact,
      origins: ReadOnlyArray::from_array(origins[:]),
      asserted_origins: ReadOnlyArray::from_array(asserted_origins[:]),
    })
  }
  ReadOnlyArray::from_array(entries[:])
}

///|
/// Returns every distinct fact one time, even when it has multiple origins.
pub fn Classification::facts(self : Classification) -> ReadOnlyArray[Fact] {
  let entries = self.fact_entries()
  ReadOnlyArray::from_array(entries.iter().map(e => e.fact).collect()[:])
}

///|
/// Returns all origins that stated `(target, key, value)`, sorted in
/// `FactOrigin` order.
pub fn Classification::origins_of(
  self : Classification,
  target : Target,
  key : FactKey,
  value : String,
) -> ReadOnlyArray[FactOrigin] {
  let about = self.statements_about(target)
  if about.is_empty() {
    return []
  }
  let predicate = key.predicate_iri()
  let object = Fact(target~, key~, value~).object_term()
  let origins : Array[FactOrigin] = []
  for q in about {
    if q.predicate() == predicate &&
      q.object() == object &&
      decode_origin(q.graph()) is Some(origin) &&
      !origins.contains(origin) {
      origins.push(origin)
    }
  }
  origins.sort_by((a, b) => a.compare(b))
  ReadOnlyArray::from_array(origins[:])
}

///|
/// Returns the deduplicated values of `key` for `target`, in deterministic order.
pub fn Classification::values_of(
  self : Classification,
  target : Target,
  key : FactKey,
) -> ReadOnlyArray[String] {
  let about = self.statements_about(target)
  if about.is_empty() {
    return []
  }
  let subject_iri = self.subject_iri.as_str()
  let predicate = key.predicate_iri()
  let values : Array[String] = []
  for q in about {
    if q.predicate() == predicate &&
      decode_quad(subject_iri, q) is Some((fact, _)) &&
      !values.contains(fact.value()) {
      values.push(fact.value())
    }
  }
  values.sort_by((a, b) => a.compare(b))
  ReadOnlyArray::from_array(values[:])
}

///|
/// Returns the first value of `key` for `target`, if any.
pub fn Classification::value_of(
  self : Classification,
  target : Target,
  key : FactKey,
) -> String? {
  let vals = self.values_of(target, key)
  if vals.is_empty() {
    None
  } else {
    Some(vals[0])
  }
}

///|
/// True when `(target, key, value)` is present under at least one origin.
pub fn Classification::has_fact(
  self : Classification,
  target : Target,
  key : FactKey,
  value : String,
) -> Bool {
  !self.origins_of(target, key, value).is_empty()
}

///|
/// Returns the deduplicated values of `key` in the asserted facts about the
/// full resource (`Target::Whole`, excluding metadata-only facts).
pub fn Classification::asserted_values(
  self : Classification,
  key : FactKey,
) -> ReadOnlyArray[String] {
  let subject_iri = self.subject_iri.as_str()
  let quads = self.asserted.match_quads(
    subject=Some(IriSubject(self.subject_iri)),
    predicate=Some(key.predicate_iri()),
  )
  let values : Array[String] = []
  for q in quads {
    if decode_quad(subject_iri, q) is Some((fact, _)) &&
      !values.contains(fact.value()) {
      values.push(fact.value())
    }
  }
  values.sort_by((a, b) => a.compare(b))
  ReadOnlyArray::from_array(values[:])
}

///|
/// Returns all `(range, value)` pairs for `key` within `part_key`, deduplicated
/// and ordered by text range (start, then end, then value).
pub fn Classification::ranges_in(
  self : Classification,
  part_key : PartKey,
  key : FactKey,
) -> ReadOnlyArray[(@text.TextRange, String)] {
  let subject_iri = self.subject_iri.as_str()
  let in_part = self
    .fact_groups()
    .ranges_in(Target::Part(part_key).iri_text(subject_iri))
  if in_part.is_empty() {
    return []
  }
  let predicate = key.predicate_iri()
  let found : Array[(@text.TextRange, String)] = []
  for q in in_part {
    if q.predicate() == predicate &&
      decode_quad(subject_iri, q) is Some((fact, _)) {
      if fact.target() is Within(k, range) && k == part_key {
        let pair = (range, fact.value())
        if !found.contains(pair) {
          found.push(pair)
        }
      }
    }
  }
  found.sort_by((a, b) => {
    let cmp = a.0.compare(b.0)
    if cmp != 0 {
      cmp
    } else {
      a.1.compare(b.1)
    }
  })
  ReadOnlyArray::from_array(found[:])
}
