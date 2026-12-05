// SKOS concept and SHACL constraint projection over RDF datasets.

///|
/// A SHACL-derived validation constraint attached to a SKOS concept.
#derive(Eq, Compare, Debug)
pub(all) enum ShaclConstraint {
  MinLength(Int32)
  MaxLength(Int32)
  Pattern(String)
  Datatype(Iri)
  Note(String)
}

///|
pub extend ShaclConstraint with Eq::{equal, not_equal}

///|
pub extend ShaclConstraint with Compare::{compare}

///|
pub extend ShaclConstraint with @debug.Debug::{to_repr}

///|
/// Human-readable one-line summary of a `ShaclConstraint`.
pub fn ShaclConstraint::summary(self : ShaclConstraint) -> String {
  match self {
    MinLength(n) => "sh:minLength \{n}"
    MaxLength(n) => "sh:maxLength \{n}"
    Pattern(p) => "sh:pattern /\{p}/"
    Datatype(iri) => "sh:datatype <\{iri.as_str()}>"
    Note(text) => text
  }
}

///|
/// Immutable SKOS concept projected from an RDF graph (named or default).
#derive(Eq, Debug)
pub struct SkosConcept {
  priv iri : Iri
  priv graph : GraphName
  priv pref_label : String
  priv definition : String
  priv alt_labels : ReadOnlyArray[String]
  priv hidden_labels : ReadOnlyArray[String]
  priv deprecated : Bool
  priv broader : ReadOnlyArray[Iri]
  priv narrower : ReadOnlyArray[Iri]
  priv related : ReadOnlyArray[Iri]
  priv constraints : ReadOnlyArray[ShaclConstraint]
}

///|
pub extend SkosConcept with Eq::{equal, not_equal}

///|
pub extend SkosConcept with @debug.Debug::{to_repr}

///|
/// Constructs an immutable `SkosConcept` with canonically sorted relation and
/// label collections.
pub fn SkosConcept::SkosConcept(
  iri~ : Iri,
  graph~ : GraphName = DefaultGraph,
  pref_label~ : String,
  definition~ : String = "",
  alt_labels~ : Array[String] = [],
  hidden_labels~ : Array[String] = [],
  deprecated~ : Bool = false,
  broader~ : Array[Iri] = [],
  narrower~ : Array[Iri] = [],
  related~ : Array[Iri] = [],
  constraints~ : Array[ShaclConstraint] = [],
) -> SkosConcept {
  let alts = alt_labels.copy()
  alts.sort()
  let hiddens = hidden_labels.copy()
  hiddens.sort()
  let br = broader.copy()
  br.sort_by((a, b) => a.compare(b))
  let nr = narrower.copy()
  nr.sort_by((a, b) => a.compare(b))
  let rl = related.copy()
  rl.sort_by((a, b) => a.compare(b))
  let cs = constraints.copy()
  cs.sort_by((a, b) => a.compare(b))
  {
    iri,
    graph,
    pref_label,
    definition,
    alt_labels: ReadOnlyArray::from_array(alts),
    hidden_labels: ReadOnlyArray::from_array(hiddens),
    deprecated,
    broader: ReadOnlyArray::from_array(br),
    narrower: ReadOnlyArray::from_array(nr),
    related: ReadOnlyArray::from_array(rl),
    constraints: ReadOnlyArray::from_array(cs),
  }
}

///|
pub fn SkosConcept::iri(self : SkosConcept) -> Iri {
  self.iri
}

///|
pub fn SkosConcept::graph(self : SkosConcept) -> GraphName {
  self.graph
}

///|
pub fn SkosConcept::pref_label(self : SkosConcept) -> String {
  self.pref_label
}

///|
pub fn SkosConcept::definition(self : SkosConcept) -> String {
  self.definition
}

///|
pub fn SkosConcept::alt_labels(self : SkosConcept) -> ReadOnlyArray[String] {
  self.alt_labels
}

///|
pub fn SkosConcept::hidden_labels(self : SkosConcept) -> ReadOnlyArray[String] {
  self.hidden_labels
}

///|
pub fn SkosConcept::deprecated(self : SkosConcept) -> Bool {
  self.deprecated
}

///|
pub fn SkosConcept::broader(self : SkosConcept) -> ReadOnlyArray[Iri] {
  self.broader
}

///|
pub fn SkosConcept::narrower(self : SkosConcept) -> ReadOnlyArray[Iri] {
  self.narrower
}

///|
pub fn SkosConcept::related(self : SkosConcept) -> ReadOnlyArray[Iri] {
  self.related
}

///|
pub fn SkosConcept::constraints(
  self : SkosConcept,
) -> ReadOnlyArray[ShaclConstraint] {
  self.constraints
}

///|
fn parse_int_decimal(text : String) -> Int32? {
  if text.is_empty() {
    return None
  }
  let mut acc = 0
  for ch in text {
    if ch < '0' || ch > '9' {
      return None
    }
    acc = acc * 10 + (ch.to_int() - '0'.to_int())
  }
  Some(acc)
}

///|
/// Extracts all `SkosConcept` values from every graph in `dataset`, ordered
/// deterministically by `(graph, iri)`.
pub fn extract_skos_concepts(dataset : Dataset) -> ReadOnlyArray[SkosConcept] {
  let out : Array[SkosConcept] = []
  for graph in dataset.graph_names() {
    let triples = dataset.triples_in(graph)
    // Collect all IRI subjects that are typed skos:Concept or carry skos:prefLabel.
    let subjects : Array[Iri] = []
    for t in triples {
      if t.subject() is IriSubject(iri) {
        let is_concept = (
            t.predicate() == Iri::rdf_type() &&
            t.object() == IriObject(Iri::skos_concept())
          ) ||
          t.predicate() == Iri::skos_pref_label()
        if is_concept && !subjects.contains(iri) {
          subjects.push(iri)
        }
      }
    }
    subjects.sort_by((a, b) => a.compare(b))
    for iri in subjects {
      let mut pref_label = ""
      let mut definition = ""
      let alt_labels : Array[String] = []
      let hidden_labels : Array[String] = []
      let mut deprecated = false
      let broader : Array[Iri] = []
      let narrower : Array[Iri] = []
      let related : Array[Iri] = []
      let constraints : Array[ShaclConstraint] = []
      for t in triples {
        guard t.subject() == IriSubject(iri) else { continue }
        let pred = t.predicate()
        match t.object() {
          LiteralObject(lit) => {
            let lex = lit.lexical()
            if pred == Iri::skos_pref_label() {
              if pref_label.is_empty() {
                pref_label = lex
              }
            } else if pred == Iri::skos_definition() {
              if definition.is_empty() {
                definition = lex
              }
            } else if pred == Iri::skos_alt_label() {
              if !alt_labels.contains(lex) {
                alt_labels.push(lex)
              }
            } else if pred == Iri::skos_hidden_label() {
              if !hidden_labels.contains(lex) {
                hidden_labels.push(lex)
              }
            } else if pred == Iri::owl_deprecated() {
              if lex == "true" {
                deprecated = true
              }
            } else if pred == Iri::sh_min_length() {
              if parse_int_decimal(lex) is Some(n) {
                constraints.push(MinLength(n))
              }
            } else if pred == Iri::sh_max_length() {
              if parse_int_decimal(lex) is Some(n) {
                constraints.push(MaxLength(n))
              }
            } else if pred == Iri::sh_pattern() {
              constraints.push(Pattern(lex))
            } else if pred == Iri::sh_message() {
              constraints.push(Note(lex))
            }
          }
          IriObject(target) =>
            if pred == Iri::skos_broader() {
              if !broader.contains(target) {
                broader.push(target)
              }
            } else if pred == Iri::skos_narrower() {
              if !narrower.contains(target) {
                narrower.push(target)
              }
            } else if pred == Iri::skos_related() {
              if !related.contains(target) {
                related.push(target)
              }
            } else if pred == Iri::sh_datatype() {
              constraints.push(Datatype(target))
            }
          BlankObject(_) => ()
        }
      }
      let final_label = if pref_label.is_empty() {
        iri.as_str()
      } else {
        pref_label
      }
      out.push(
        SkosConcept(
          iri~,
          graph~,
          pref_label=final_label,
          definition~,
          alt_labels~,
          hidden_labels~,
          deprecated~,
          broader~,
          narrower~,
          related~,
          constraints~,
        ),
      )
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Projects a `SkosConcept` into canonical RDF quads inside its owning graph.
pub fn concept_to_quads(concept : SkosConcept) -> Array[Quad] {
  let g = concept.graph
  let s = IriSubject(concept.iri)
  let quads : Array[Quad] = [
    Quad(
      graph=g,
      subject=s,
      predicate=Iri::rdf_type(),
      object=IriObject(Iri::skos_concept()),
    ),
    Quad(
      graph=g,
      subject=s,
      predicate=Iri::skos_pref_label(),
      object=LiteralObject(
        LangString(value=concept.pref_label, lang=LangTag::en()),
      ),
    ),
  ]
  if !concept.definition.is_empty() {
    quads.push(
      Quad(
        graph=g,
        subject=s,
        predicate=Iri::skos_definition(),
        object=LiteralObject(
          LangString(value=concept.definition, lang=LangTag::en()),
        ),
      ),
    )
  }
  for alt in concept.alt_labels {
    quads.push(
      Quad(
        graph=g,
        subject=s,
        predicate=Iri::skos_alt_label(),
        object=LiteralObject(LangString(value=alt, lang=LangTag::en())),
      ),
    )
  }
  for hidden in concept.hidden_labels {
    quads.push(
      Quad(
        graph=g,
        subject=s,
        predicate=Iri::skos_hidden_label(),
        object=LiteralObject(LangString(value=hidden, lang=LangTag::en())),
      ),
    )
  }
  if concept.deprecated {
    quads.push(
      Quad(
        graph=g,
        subject=s,
        predicate=Iri::owl_deprecated(),
        object=LiteralObject(Typed(value="true", datatype=Iri::xsd_boolean())),
      ),
    )
  }
  for target in concept.broader {
    quads.push(
      Quad(
        graph=g,
        subject=s,
        predicate=Iri::skos_broader(),
        object=IriObject(target),
      ),
    )
  }
  for target in concept.narrower {
    quads.push(
      Quad(
        graph=g,
        subject=s,
        predicate=Iri::skos_narrower(),
        object=IriObject(target),
      ),
    )
  }
  for target in concept.related {
    quads.push(
      Quad(
        graph=g,
        subject=s,
        predicate=Iri::skos_related(),
        object=IriObject(target),
      ),
    )
  }
  for constraint in concept.constraints {
    match constraint {
      MinLength(n) =>
        quads.push(
          Quad(
            graph=g,
            subject=s,
            predicate=Iri::sh_min_length(),
            object=LiteralObject(
              Typed(value=n.to_string(), datatype=Iri::xsd_integer()),
            ),
          ),
        )
      MaxLength(n) =>
        quads.push(
          Quad(
            graph=g,
            subject=s,
            predicate=Iri::sh_max_length(),
            object=LiteralObject(
              Typed(value=n.to_string(), datatype=Iri::xsd_integer()),
            ),
          ),
        )
      Pattern(pat) =>
        quads.push(
          Quad(
            graph=g,
            subject=s,
            predicate=Iri::sh_pattern(),
            object=LiteralObject(Plain(pat)),
          ),
        )
      Datatype(dt) =>
        quads.push(
          Quad(
            graph=g,
            subject=s,
            predicate=Iri::sh_datatype(),
            object=IriObject(dt),
          ),
        )
      Note(text) =>
        quads.push(
          Quad(
            graph=g,
            subject=s,
            predicate=Iri::sh_message(),
            object=LiteralObject(Plain(text)),
          ),
        )
    }
  }
  quads
}
