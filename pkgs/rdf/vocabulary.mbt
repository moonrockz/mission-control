// Vocabulary term projection (SKOS, RDFS and OWL) over RDF datasets.

///|
/// The kind of a vocabulary term. When a subject has types of more than one
/// kind, `Concept` wins over `Class`, and `Class` wins over `Property`.
#derive(Eq, Compare, Debug)
pub(all) enum TermKind {
  Concept
  Class
  Property
}

///|
pub extend TermKind with Eq::{equal, not_equal}

///|
pub extend TermKind with Compare::{compare}

///|
pub extend TermKind with @debug.Debug::{to_repr}

///|
pub impl Show for TermKind with fn output(self, logger) {
  logger.write_string(
    match self {
      Concept => "Concept"
      Class => "Class"
      Property => "Property"
    },
  )
}

///|
/// Immutable vocabulary term that is projected from one IRI subject of one
/// graph. It has the fields of `SkosConcept` and a `kind`.
#derive(Eq, Debug)
pub struct VocabularyTerm {
  priv iri : Iri
  priv graph : GraphName
  priv kind : TermKind
  priv label : String
  priv definition : String
  priv alt_labels : ReadOnlyArray[String]
  priv hidden_labels : ReadOnlyArray[String]
  priv deprecated : Bool
  priv broader : ReadOnlyArray[Iri]
  priv narrower : ReadOnlyArray[Iri]
  priv related : ReadOnlyArray[Iri]
  priv replaced_by : ReadOnlyArray[Iri]
  priv constraints : ReadOnlyArray[ShaclConstraint]
  priv quads : ReadOnlyArray[Quad]
}

///|
pub extend VocabularyTerm with Eq::{equal, not_equal}

///|
pub extend VocabularyTerm with @debug.Debug::{to_repr}

///|
/// Constructs an immutable `VocabularyTerm`. The collections keep the order
/// that the caller gives.
pub fn VocabularyTerm::VocabularyTerm(
  iri~ : Iri,
  graph~ : GraphName = DefaultGraph,
  kind~ : TermKind,
  label~ : String,
  definition~ : String = "",
  alt_labels~ : Array[String] = [],
  hidden_labels~ : Array[String] = [],
  deprecated~ : Bool = false,
  broader~ : Array[Iri] = [],
  narrower~ : Array[Iri] = [],
  related~ : Array[Iri] = [],
  replaced_by~ : Array[Iri] = [],
  constraints~ : Array[ShaclConstraint] = [],
  quads~ : Array[Quad] = [],
) -> VocabularyTerm {
  {
    iri,
    graph,
    kind,
    label,
    definition,
    alt_labels: ReadOnlyArray::from_array(alt_labels.copy()),
    hidden_labels: ReadOnlyArray::from_array(hidden_labels.copy()),
    deprecated,
    broader: ReadOnlyArray::from_array(broader.copy()),
    narrower: ReadOnlyArray::from_array(narrower.copy()),
    related: ReadOnlyArray::from_array(related.copy()),
    replaced_by: ReadOnlyArray::from_array(replaced_by.copy()),
    constraints: ReadOnlyArray::from_array(constraints.copy()),
    quads: ReadOnlyArray::from_array(quads.copy()),
  }
}

///|
pub fn VocabularyTerm::iri(self : VocabularyTerm) -> Iri {
  self.iri
}

///|
pub fn VocabularyTerm::graph(self : VocabularyTerm) -> GraphName {
  self.graph
}

///|
pub fn VocabularyTerm::kind(self : VocabularyTerm) -> TermKind {
  self.kind
}

///|
pub fn VocabularyTerm::label(self : VocabularyTerm) -> String {
  self.label
}

///|
pub fn VocabularyTerm::definition(self : VocabularyTerm) -> String {
  self.definition
}

///|
pub fn VocabularyTerm::alt_labels(
  self : VocabularyTerm,
) -> ReadOnlyArray[String] {
  self.alt_labels
}

///|
pub fn VocabularyTerm::hidden_labels(
  self : VocabularyTerm,
) -> ReadOnlyArray[String] {
  self.hidden_labels
}

///|
pub fn VocabularyTerm::deprecated(self : VocabularyTerm) -> Bool {
  self.deprecated
}

///|
pub fn VocabularyTerm::broader(self : VocabularyTerm) -> ReadOnlyArray[Iri] {
  self.broader
}

///|
pub fn VocabularyTerm::narrower(self : VocabularyTerm) -> ReadOnlyArray[Iri] {
  self.narrower
}

///|
pub fn VocabularyTerm::related(self : VocabularyTerm) -> ReadOnlyArray[Iri] {
  self.related
}

///|
/// The terms that replace this term: the IRI objects of its
/// `dcterms:isReplacedBy` statements, in dataset order. A literal or a blank
/// node object is not a replacement.
pub fn VocabularyTerm::replaced_by(self : VocabularyTerm) -> ReadOnlyArray[Iri] {
  self.replaced_by
}

///|
pub fn VocabularyTerm::constraints(
  self : VocabularyTerm,
) -> ReadOnlyArray[ShaclConstraint] {
  self.constraints
}

///|
/// The quads of the source dataset that have this term as subject, in this
/// graph, with their original predicates.
pub fn VocabularyTerm::to_quads(self : VocabularyTerm) -> ReadOnlyArray[Quad] {
  self.quads
}

///|
/// Compares two strings code unit by code unit. The derived `Compare` of `Iri`
/// orders by length first, so the projection does not use it for the output
/// order.
fn compare_chars(a : String, b : String) -> Int32 {
  let n = if a.length() < b.length() { a.length() } else { b.length() }
  for i in 0..<n {
    let x = a.code_unit_at(i).to_int()
    let y = b.code_unit_at(i).to_int()
    if x != y {
      return if x < y { -1 } else { 1 }
    }
  }
  a.length().compare(b.length())
}

///|
fn compare_iris(a : Iri, b : Iri) -> Int32 {
  compare_chars(a.as_str(), b.as_str())
}

///|
/// Orders `DefaultGraph`, then named graphs, then blank graphs, each in
/// character order.
fn compare_graphs(a : GraphName, b : GraphName) -> Int32 {
  match (a, b) {
    (DefaultGraph, DefaultGraph) => 0
    (DefaultGraph, _) => -1
    (_, DefaultGraph) => 1
    (NamedGraph(x), NamedGraph(y)) => compare_iris(x, y)
    (NamedGraph(_), BlankGraph(_)) => -1
    (BlankGraph(_), NamedGraph(_)) => 1
    (BlankGraph(x), BlankGraph(y)) => compare_chars(x.as_str(), y.as_str())
  }
}

///|
/// The part of the IRI after the last `#`, or else after the last `/`. When
/// that part is empty, or the IRI has neither character, the whole IRI.
fn local_name(iri : Iri) -> String {
  let text = iri.as_str()
  let cut = match text.rev_find("#") {
    Some(i) => Some(i)
    None => text.rev_find("/")
  }
  match cut {
    Some(i) if i + 1 < text.length() => text[i + 1:].to_owned()
    _ => text
  }
}

///|
/// A literal value with its optional language tag.
priv struct TaggedValue {
  text : String
  lang : String?
}

///|
/// Chooses the `en` value, then the value with no language tag, then the first
/// value.
fn choose_language(values : Array[TaggedValue]) -> String? {
  match values.search_by(v => v.lang is Some("en")) {
    Some(i) => return Some(values[i].text)
    None => ()
  }
  match values.search_by(v => v.lang is None) {
    Some(i) => return Some(values[i].text)
    None => ()
  }
  values.get(0).map(v => v.text)
}

///|
fn tagged_values(
  triples : Array[Triple],
  predicate : Iri,
) -> Array[TaggedValue] {
  let out : Array[TaggedValue] = []
  for t in triples {
    guard t.predicate() == predicate else { continue }
    if t.object() is LiteralObject(lit) {
      match lit {
        LangString(value~, lang~) =>
          out.push({ text: value, lang: Some(lang.as_str()), })
        _ => out.push({ text: lit.lexical(), lang: None, })
      }
    }
  }
  out
}

///|
/// The preferred value of the first predicate that has a value.
fn choose_field(triples : Array[Triple], predicates : Array[Iri]) -> String? {
  for predicate in predicates {
    let values = tagged_values(triples, predicate)
    if choose_language(values) is Some(text) {
      return Some(text)
    }
  }
  None
}

///|
fn distinct_literals(triples : Array[Triple], predicate : Iri) -> Array[String] {
  let out : Array[String] = []
  for t in triples {
    guard t.predicate() == predicate else { continue }
    if t.object() is LiteralObject(lit) && !out.contains(lit.lexical()) {
      out.push(lit.lexical())
    }
  }
  out
}

///|
/// The distinct IRI objects of the predicates, in dataset order.
fn distinct_iris(
  triples : Array[Triple],
  predicates : Array[Iri],
) -> Array[Iri] {
  let out : Array[Iri] = []
  for t in triples {
    guard predicates.contains(t.predicate()) else { continue }
    if t.object() is IriObject(target) && !out.contains(target) {
      out.push(target)
    }
  }
  out
}

///|
fn has_type(triples : Array[Triple], types : Array[Iri]) -> Bool {
  triples.any(t => {
    t.predicate() == Iri::rdf_type() &&
    t.object() is IriObject(o) &&
    types.contains(o)
  })
}

///|
/// The kind of a subject, or `None` when the subject is not a term.
fn term_kind(triples : Array[Triple]) -> TermKind? {
  if has_type(triples, [Iri::skos_concept()]) {
    Some(Concept)
  } else if has_type(triples, [Iri::owl_class(), Iri::rdfs_class()]) {
    Some(Class)
  } else if has_type(triples, [
      Iri::rdf_property(),
      Iri::owl_object_property(),
      Iri::owl_datatype_property(),
      Iri::owl_annotation_property(),
    ]) {
    Some(Property)
  } else if triples.any(t => t.predicate() == Iri::skos_pref_label()) {
    Some(Concept)
  } else {
    None
  }
}

///|
fn constraints_of(triples : Array[Triple]) -> Array[ShaclConstraint] {
  let out : Array[ShaclConstraint] = []
  for t in triples {
    let pred = t.predicate()
    match t.object() {
      LiteralObject(lit) => {
        let lex = lit.lexical()
        if pred == Iri::sh_min_length() {
          if parse_int_decimal(lex) is Some(n) {
            out.push(MinLength(n))
          }
        } else if pred == Iri::sh_max_length() {
          if parse_int_decimal(lex) is Some(n) {
            out.push(MaxLength(n))
          }
        } else if pred == Iri::sh_pattern() {
          out.push(Pattern(lex))
        } else if pred == Iri::sh_message() {
          out.push(Note(lex))
        }
      }
      IriObject(target) =>
        if pred == Iri::sh_datatype() {
          out.push(Datatype(target))
        }
      BlankObject(_) => ()
    }
  }
  out
}

///|
/// The quads of each IRI subject in `quads` (the quads of one graph, in
/// canonical order), in one run for each subject, in dataset order. `Triple`
/// compares the subject first, so the quads of one subject are adjacent. The
/// function skips blank node subjects.
fn subject_runs(quads : Array[Quad]) -> Array[(Iri, Array[Quad])] {
  let runs : Array[(Iri, Array[Quad])] = []
  for q in quads {
    guard q.subject() is IriSubject(iri) else { continue }
    match runs.last() {
      Some((subject, list)) if subject == iri => list.push(q)
      _ => runs.push((iri, [q]))
    }
  }
  runs
}

///|
/// Projects the vocabulary terms of every graph in `dataset`: one term for
/// each IRI subject that has a SKOS, RDFS or OWL term type, or a
/// `skos:prefLabel`. The result is ordered by graph, then by IRI.
pub fn extract_vocabulary_terms(
  dataset : Dataset,
) -> ReadOnlyArray[VocabularyTerm] {
  let out : Array[VocabularyTerm] = []
  let graphs = dataset.graph_runs()
  graphs.sort_by((a, b) => compare_graphs(a.0, b.0))
  for run in graphs {
    let graph = run.0
    let subjects = subject_runs(run.1)
    subjects.sort_by((a, b) => compare_iris(a.0, b.0))
    for subject in subjects {
      let (iri, quads) = subject
      let triples = quads.map(q => q.triple())
      guard term_kind(triples) is Some(kind) else { continue }
      let label = choose_field(triples, [
        Iri::skos_pref_label(),
        Iri::rdfs_label(),
      ]).unwrap_or(local_name(iri))
      let definition = choose_field(triples, [
        Iri::skos_definition(),
        Iri::rdfs_comment(),
      ]).unwrap_or("")
      let deprecated = distinct_literals(triples, Iri::owl_deprecated()).contains(
        "true",
      )
      out.push(
        VocabularyTerm(
          iri~,
          graph~,
          kind~,
          label~,
          definition~,
          alt_labels=distinct_literals(triples, Iri::skos_alt_label()),
          hidden_labels=distinct_literals(triples, Iri::skos_hidden_label()),
          deprecated~,
          broader=distinct_iris(triples, [
            Iri::skos_broader(),
            Iri::rdfs_sub_class_of(),
            Iri::rdfs_sub_property_of(),
          ]),
          narrower=distinct_iris(triples, [Iri::skos_narrower()]),
          related=distinct_iris(triples, [Iri::skos_related()]),
          replaced_by=distinct_iris(triples, [Iri::dcterms_is_replaced_by()]),
          constraints=constraints_of(triples),
          quads~,
        ),
      )
    }
  }
  ReadOnlyArray::from_array(out)
}
