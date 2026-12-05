// Immutable, deduplicated, deterministically ordered RDF 1.1 Dataset.

///|
/// Immutable RDF 1.1 dataset with mathematical set semantics over `Quad`s.
#derive(Eq, Debug)
pub struct Dataset {
  priv quads : ReadOnlyArray[Quad]
}

///|
pub extend Dataset with Eq::{equal, not_equal}

///|
pub extend Dataset with @debug.Debug::{to_repr}

///|
/// Deduplicates and canonically sorts quads so dataset equality and `merge`
/// are order-independent.
fn normalize_quads(raw : Array[Quad]) -> ReadOnlyArray[Quad] {
  let sorted = raw.copy()
  sorted.sort_by((a, b) => a.compare(b))
  let unique : Array[Quad] = []
  for q in sorted {
    match unique.last() {
      Some(prev) if prev == q => ()
      _ => unique.push(q)
    }
  }
  ReadOnlyArray::from_array(unique)
}

///|
/// Empty dataset containing zero quads.
pub fn Dataset::empty() -> Dataset {
  { quads: [], }
}

///|
/// Builds a deduplicated, canonically ordered `Dataset` from `quads`.
pub fn Dataset::Dataset(quads : Array[Quad]) -> Dataset {
  { quads: normalize_quads(quads), }
}

///|
/// Builds a `Dataset` placing `triples` into `graph` (defaulting to
/// `DefaultGraph`).
pub fn Dataset::from_triples(
  triples : Array[Triple],
  graph~ : GraphName = DefaultGraph,
) -> Dataset {
  let quads : Array[Quad] = []
  for t in triples {
    quads.push(
      Quad(
        graph~,
        subject=t.subject(),
        predicate=t.predicate(),
        object=t.object(),
      ),
    )
  }
  Dataset(quads)
}

///|
/// Returns a new dataset containing `quad`.
pub fn Dataset::with_quad(self : Dataset, quad : Quad) -> Dataset {
  let next : Array[Quad] = []
  for q in self.quads {
    next.push(q)
  }
  next.push(quad)
  Dataset(next)
}

///|
/// Merges two datasets with set-union semantics (commutative, associative,
/// idempotent).
pub fn Dataset::merge(self : Dataset, other : Dataset) -> Dataset {
  let combined : Array[Quad] = []
  for q in self.quads {
    combined.push(q)
  }
  for q in other.quads {
    combined.push(q)
  }
  Dataset(combined)
}

///|
/// All quads in canonical order.
pub fn Dataset::quads(self : Dataset) -> ReadOnlyArray[Quad] {
  self.quads
}

///|
/// Number of unique quads in the dataset.
pub fn Dataset::length(self : Dataset) -> Int32 {
  self.quads.length()
}

///|
/// Whether the dataset contains zero quads.
pub fn Dataset::is_empty(self : Dataset) -> Bool {
  self.quads.is_empty()
}

///|
/// Distinct graph names present in the dataset in canonical order.
pub fn Dataset::graph_names(self : Dataset) -> ReadOnlyArray[GraphName] {
  let names : Array[GraphName] = []
  for q in self.quads {
    if !names.contains(q.graph()) {
      names.push(q.graph())
    }
  }
  names.sort_by((a, b) => a.compare(b))
  ReadOnlyArray::from_array(names)
}

///|
/// All triples belonging to `graph` in canonical order.
pub fn Dataset::triples_in(
  self : Dataset,
  graph : GraphName,
) -> ReadOnlyArray[Triple] {
  let out : Array[Triple] = []
  for q in self.quads {
    if q.graph() == graph {
      out.push(q.triple())
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Filters quads by optional subject, predicate, object, and graph criteria.
pub fn Dataset::match_quads(
  self : Dataset,
  subject~ : Subject? = None,
  predicate~ : Iri? = None,
  object~ : ObjectTerm? = None,
  graph~ : GraphName? = None,
) -> ReadOnlyArray[Quad] {
  let out : Array[Quad] = []
  for q in self.quads {
    if subject is Some(s) && q.subject() != s {
      continue
    }
    if predicate is Some(p) && q.predicate() != p {
      continue
    }
    if object is Some(o) && q.object() != o {
      continue
    }
    if graph is Some(g) && q.graph() != g {
      continue
    }
    out.push(q)
  }
  ReadOnlyArray::from_array(out)
}
