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
  let len = self.quads.length()
  let mut lo = 0
  let mut hi = len
  while lo < hi {
    let mid = lo + (hi - lo) / 2
    let cmp = self.quads[mid].compare(quad)
    if cmp < 0 {
      lo = mid + 1
    } else if cmp > 0 {
      hi = mid
    } else {
      return self
    }
  }
  let next : Array[Quad] = Array(capacity=len + 1)
  for i in 0..<lo {
    next.push(self.quads[i])
  }
  next.push(quad)
  for i in lo..<len {
    next.push(self.quads[i])
  }
  { quads: ReadOnlyArray::from_array(next), }
}

///|
/// Merges two datasets with set-union semantics (commutative, associative,
/// idempotent).
pub fn Dataset::merge(self : Dataset, other : Dataset) -> Dataset {
  let left = self.quads
  let right = other.quads
  let left_len = left.length()
  let right_len = right.length()
  if left_len == 0 {
    return other
  }
  if right_len == 0 {
    return self
  }
  // Both datasets are already deduplicated and sorted in canonical order, so a
  // linear two-pointer merge preserves the invariant without re-sorting.
  let merged : Array[Quad] = Array(capacity=left_len + right_len)
  let mut i = 0
  let mut j = 0
  while i < left_len && j < right_len {
    let a = left[i]
    let b = right[j]
    let cmp = a.compare(b)
    if cmp < 0 {
      merged.push(a)
      i += 1
    } else if cmp > 0 {
      merged.push(b)
      j += 1
    } else {
      merged.push(a)
      i += 1
      j += 1
    }
  }
  while i < left_len {
    merged.push(left[i])
    i += 1
  }
  while j < right_len {
    merged.push(right[j])
    j += 1
  }
  { quads: ReadOnlyArray::from_array(merged), }
}

///|
/// Returns a dataset with only the quads that satisfy `pred`, keeping canonical
/// order without re-sorting. Returns `self` unchanged when every quad matches.
pub fn Dataset::filter(self : Dataset, pred : (Quad) -> Bool) -> Dataset {
  let len = self.quads.length()
  let mut first_drop = -1
  for i in 0..<len {
    if !pred(self.quads[i]) {
      first_drop = i
      break
    }
  }
  if first_drop < 0 {
    return self
  }
  let kept : Array[Quad] = Array(capacity=len - 1)
  for i in 0..<first_drop {
    kept.push(self.quads[i])
  }
  for i in (first_drop + 1)..<len {
    let q = self.quads[i]
    if pred(q) {
      kept.push(q)
    }
  }
  { quads: ReadOnlyArray::from_array(kept), }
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
/// The quads of the dataset in one run for each graph, in canonical order.
/// `Quad` compares the graph first and the quads are sorted, so the quads of
/// one graph are adjacent. One pass finds the runs.
fn Dataset::graph_runs(self : Dataset) -> Array[(GraphName, Array[Quad])] {
  let runs : Array[(GraphName, Array[Quad])] = []
  for q in self.quads {
    match runs.last() {
      Some((graph, quads)) if graph == q.graph() => quads.push(q)
      _ => runs.push((q.graph(), [q]))
    }
  }
  runs
}

///|
/// Distinct graph names present in the dataset in canonical order.
pub fn Dataset::graph_names(self : Dataset) -> ReadOnlyArray[GraphName] {
  ReadOnlyArray::from_array(self.graph_runs().map(run => run.0))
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

///|
/// Returns a dataset where each blank node label has `prefix` in front of it.
/// The change applies to subjects, objects and graph names. IRIs and literals
/// stay the same.
///
/// The prefix must give labels that the Turtle family reads back
/// (BLANK_NODE_LABEL): one or more of `A-Z a-z 0-9 _ - .`, and the first
/// character is a letter, a digit or `_`. Another prefix raises
/// `InvalidBlankNodeId` with the prefix as input.
pub fn Dataset::relabel_blank_nodes(
  self : Dataset,
  prefix : String,
) -> Dataset raise BlankNodeIdError {
  let mut first = true
  for ch in prefix {
    let ok = is_ascii_letter(ch) ||
      (ch >= '0' && ch <= '9') ||
      ch == '_' ||
      (!first && (ch == '-' || ch == '.'))
    if !ok {
      raise InvalidBlankNodeId(input=prefix)
    }
    first = false
  }
  if first {
    raise InvalidBlankNodeId(input=prefix)
  }
  // A valid prefix and a valid label give a valid label.
  let relabel = (id : BlankNodeId) => BlankNodeId::{
    label: "\{prefix}\{id.as_str()}",
  }
  let quads : Array[Quad] = []
  for q in self.quads {
    let graph = match q.graph() {
      BlankGraph(id) => BlankGraph(relabel(id))
      other => other
    }
    let subject = match q.subject() {
      BlankSubject(id) => BlankSubject(relabel(id))
      other => other
    }
    let object = match q.object() {
      BlankObject(id) => BlankObject(relabel(id))
      other => other
    }
    quads.push(Quad(graph~, subject~, predicate=q.predicate(), object~))
  }
  Dataset(quads)
}
