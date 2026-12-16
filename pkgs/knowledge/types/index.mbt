// The index of the types that a workspace declares.
//
// A workspace extends a built-in concept with one `rdfs:subClassOf` statement.
// The index finds the most specific built-in ancestor of such a class, and the
// callers give the document or the effort the behavior of that ancestor.

///|
/// The most statements about declared classes that an index reads.
pub let max_class_statements : Int32 = 100_000

///|
/// The most problems that an index keeps.
pub let max_type_problems : Int32 = 100

///|
/// A class that a workspace declares below a built-in class.
#derive(Eq, Debug)
pub struct DeclaredType {
  priv iri : String
  priv label : String
  priv ancestor : String
}

///|
pub extend DeclaredType with Eq::{equal, not_equal}

///|
pub extend DeclaredType with @debug.Debug::{to_repr}

///|
/// The absolute IRI of the class.
pub fn DeclaredType::iri(self : DeclaredType) -> String {
  self.iri
}

///|
/// The label that a view shows.
pub fn DeclaredType::label(self : DeclaredType) -> String {
  self.label
}

///|
/// The IRI of the most specific built-in ancestor.
pub fn DeclaredType::ancestor(self : DeclaredType) -> String {
  self.ancestor
}

///|
/// The declared types of a workspace, and the problems of the declarations.
pub struct TypeIndex {
  priv builtins : BuiltinVocabulary
  /// Each declared class with one most specific built-in ancestor, in the
  /// character order of the IRIs.
  priv types : Map[String, DeclaredType]
  /// The IRI for each label, in lower case.
  priv labels : Map[String, String]
  priv problems : ReadOnlyArray[TypeProblem]
  priv more_problems : Int32
}

///|
/// An index that knows no declared type. A caller with this index has only the
/// built-in types.
pub fn TypeIndex::empty() -> TypeIndex {
  {
    builtins: BuiltinVocabulary::empty(),
    types: Map([]),
    labels: Map([]),
    problems: [],
    more_problems: 0,
  }
}

///|
/// Finds the declared type that the `type` text of a document names: an
/// absolute IRI, character for character, or a label without regard to case.
/// The name of a built-in type is not a declared type, so the caller compares
/// the built-in names first.
pub fn TypeIndex::resolve(self : TypeIndex, text : String) -> DeclaredType? {
  if self.types.is_empty() {
    return None
  }
  let name = text.trim().to_owned()
  match self.types.get(name) {
    Some(found) => Some(found)
    None => self.labels.get(label_key(name)).bind(iri => self.types.get(iri))
  }
}

///|
/// The declared type with the IRI.
pub fn TypeIndex::find(self : TypeIndex, iri : String) -> DeclaredType? {
  self.types.get(iri)
}

///|
/// The declared types below a built-in class, in the character order of their
/// IRIs.
pub fn TypeIndex::below(
  self : TypeIndex,
  ancestor : String,
) -> ReadOnlyArray[DeclaredType] {
  ReadOnlyArray::from_iter(
    self.types.values().filter(t => self.builtins.is_a(t.ancestor, ancestor)),
  )
}

///|
/// The problems of the declarations, with no more than `max_type_problems`
/// items. The order does not depend on the order of the files.
pub fn TypeIndex::problems(self : TypeIndex) -> ReadOnlyArray[TypeProblem] {
  self.problems
}

///|
/// The number of the problems that `problems` does not have.
pub fn TypeIndex::more_problems(self : TypeIndex) -> Int32 {
  self.more_problems
}

///|
/// A text that is the same for two indexes that give the same answers. A cache
/// uses its digest as a part of a key.
pub fn TypeIndex::canonical_text(self : TypeIndex) -> String {
  let out = StringBuilder()
  for iri, declared in self.types {
    out.write_string("T\t\{iri}\t\{declared.ancestor}\t\{declared.label}\n")
  }
  let labels = self.labels.to_array()
  labels.sort_by((a, b) => a.0.lexical_compare(b.0))
  for entry in labels {
    out.write_string("L\t\{entry.0}\t\{entry.1}\n")
  }
  for problem in self.problems {
    let files = problem.files().iter().join("\t")
    out.write_string("P\t\{problem.message()}\t\{files}\n")
  }
  out.write_string("M\t\{self.more_problems}\n")
  out.to_string()
}

///|
/// What the hierarchy says about a class.
priv enum Ancestry {
  /// No built-in ancestor.
  Unrelated
  /// The class, or an ancestor of it, is in a circle.
  Circular
  /// The most specific built-in ancestors, at least one.
  Below(Array[Int32])
}

///|
fn Ancestry::is_related(self : Ancestry) -> Bool {
  !(self is Unrelated)
}

///|
/// The IRI objects and files of one rank for one class or label.
priv struct Claims {
  rank : SourceRank
  targets : Map[String, Array[String]]
}

///|
fn add_claim(
  claims : Map[String, Array[Claims]],
  key : String,
  rank : SourceRank,
  target : String,
  file : String,
) -> Unit {
  let list = claims.get_or_init(key, () => [])
  let claim = match list.last() {
    // The files come in the order of their ranks.
    Some(last) if last.rank == rank => last
    _ => {
      let fresh : Claims = { rank, targets: Map([]), }
      list.push(fresh)
      fresh
    }
  }
  let files = claim.targets.get_or_init(target, () => [])
  if files.last() != Some(file) {
    files.push(file)
  }
}

///|
fn sorted_names(list : Iter[String]) -> ReadOnlyArray[String] {
  let out = list.collect()
  out.sort_by((a, b) => a.lexical_compare(b))
  out.dedup()
  ReadOnlyArray::from_array(out)
}

///|
/// The files whose statements are in the limit, in the order of the ranks and
/// then of their names, and the first rank that goes over it. The limit drops a
/// complete rank, so the result does not depend on the order of the files.
fn within_limit(
  files : Array[ClassStatements],
  limit : Int32,
) -> (Array[ClassStatements], SourceRank?) {
  let classes : Map[String, Unit] = Map([])
  // The number of the labels of each subject that is not yet a class. A lower
  // rank can make it a class, and the index then uses these labels.
  let waiting : Map[String, Int32] = Map([])
  let kept : Array[ClassStatements] = []
  let mut count = 0
  for rank in ([LocalDictionary, WorkspaceBundle, Mount] : Array[SourceRank]) {
    let here = files.filter(f => f.rank == rank)
    for file in here {
      for iri in file.classes {
        classes[iri] = ()
        // The rank that makes the class pays for the labels of the higher
        // ranks, so it cannot remove them.
        if waiting.get(iri) is Some(labels) {
          count += labels
          waiting.remove(iri)
        }
      }
    }
    for file in here {
      count += file.declarations + file.parents.length()
      for label in file.labels {
        // A label of a term that is not a class costs nothing. A glossary can
        // have many of them.
        if classes.contains(label.class_iri) {
          count += 1
        } else {
          waiting[label.class_iri] = waiting.get_or_default(label.class_iri, 0) +
            1
        }
      }
      if count > limit {
        return (kept, Some(rank))
      }
    }
    kept.append(here)
  }
  (kept, None)
}

///|
/// Makes the index from the built-in vocabulary and the class statements of the
/// RDF files of a workspace, in any order. The index visits each statement a
/// fixed number of times. `unread` has a text for each source or file that the
/// caller could not read.
pub fn TypeIndex::TypeIndex(
  builtins~ : BuiltinVocabulary,
  files~ : ArrayView[ClassStatements],
  unread~ : ArrayView[String] = [],
  limit~ : Int32 = max_class_statements,
) -> TypeIndex {
  let ordered = files.iter().filter(f => !f.is_empty()).collect()
  ordered.sort_by((a, b) => {
    let by_rank = a.rank.compare(b.rank)
    if by_rank != 0 {
      by_rank
    } else {
      a.file.lexical_compare(b.file)
    }
  })
  let problems : Array[TypeProblem] = unread.map(text => Unread(text~))
  let (accepted, dropped) = within_limit(ordered, limit)
  if dropped is Some(rank) {
    problems.push(TooManyStatements(rank~, limit~))
  }

  // 1. The declared classes, and the parents that each rank gives them.
  let class_names : Map[String, Unit] = Map([])
  let parent_claims : Map[String, Array[Claims]] = Map([])
  for file in accepted {
    for iri in file.classes {
      if !builtins.contains(iri) {
        class_names[iri] = ()
      }
    }
    for statement in file.parents {
      let { class_iri, parent, } = statement
      if builtins.contains(class_iri) {
        // A file can repeat what the built-in vocabulary says.
        if !builtins.is_a(class_iri, parent) {
          problems.push(BuiltinParent(class_iri~, parent~, file=file.file))
        }
      } else {
        add_claim(parent_claims, class_iri, file.rank, parent, file.file)
      }
    }
  }
  let iris = sorted_names(class_names.keys())
  let node : Map[String, Int32] = Map([])
  for i, iri in iris {
    node[iri] = i
  }

  // 2. The graph from each class to its declared parents, and its direct
  //    built-in parents. Only the highest rank of a class counts.
  let next : Array[Array[Int32]] = []
  let direct : Array[Array[Int32]] = []
  for iri in iris {
    let to_declared : Array[Int32] = []
    let to_builtin : Array[Int32] = []
    if parent_claims.get(iri) is Some(claims) {
      for parent in claims[0].targets.keys() {
        match (builtins.index.get(parent), node.get(parent)) {
          (Some(b), _) => to_builtin.push(b)
          (None, Some(n)) => to_declared.push(n)
          (None, None) => ()
        }
      }
    }
    next.push(to_declared)
    direct.push(to_builtin)
  }

  // 3. The ancestry of each class. `components` gives the parents first.
  let ancestry : Array[Ancestry] = Array::make(iris.length(), Unrelated)
  for group in components(next) {
    if group.length() > 1 {
      let members : Map[String, Unit] = Map([])
      for n in group {
        members[iris[n]] = ()
        ancestry[n] = Circular
      }
      let files : Map[String, Unit] = Map([])
      for n in group {
        for parent, names in parent_claims[iris[n]][0].targets {
          if members.contains(parent) {
            for name in names {
              files[name] = ()
            }
          }
        }
      }
      problems.push(
        Circle(
          classes=sorted_names(members.keys()),
          files=sorted_names(files.keys()),
        ),
      )
      continue
    }
    let n = group[0]
    let found = direct[n].copy()
    let mut circular = false
    for parent in next[n] {
      match ancestry[parent] {
        Unrelated => ()
        Circular => circular = true
        Below(list) => found.append(list)
      }
    }
    if circular {
      ancestry[n] = Circular
      continue
    }
    let nearest = builtins.most_specific(found)
    if nearest.is_empty() {
      continue
    }
    ancestry[n] = Below(nearest)
    // A subclass of a class with this problem gets no second report.
    let inherited = next[n].any(parent => {
      ancestry[parent] is Below(list) && list == nearest
    })
    if nearest.length() > 1 && !inherited {
      let files = parent_claims[iris[n]][0].targets
        .values()
        .flat_map(names => names.iter())
      problems.push(
        UnrelatedAncestors(
          class_iri=iris[n],
          ancestors=ReadOnlyArray::from_array(
            nearest.map(b => builtins.iris[b]),
          ),
          files=sorted_names(files),
        ),
      )
    }
  }

  // 4. The parents that a lower rank gives and the index does not use.
  for iri, claims in parent_claims {
    let own = ancestry[node[iri]]
    for lower in claims[1:] {
      for parent, names in lower.targets {
        guard !claims[0].targets.contains(parent) else { continue }
        let relevant = match builtins.index.get(parent) {
          Some(b) =>
            !(own is Below([only]) &&
            (only == b || builtins.above[only].contains(b)))
          None =>
            own.is_related() ||
            (node.get(parent) is Some(p) && ancestry[p].is_related())
        }
        if relevant {
          for file in names {
            problems.push(ParentOverruled(class_iri=iri, parent~, file~))
          }
        }
      }
    }
  }

  // 5. The labels. Only the highest rank of a label counts.
  let label_claims : Map[String, Array[Claims]] = Map([])
  let spelling : Map[String, String] = Map([])
  let shown : Map[String, (SourceRank, LabelStatement)] = Map([])
  for file in accepted {
    for label in file.labels {
      guard node.get(label.class_iri) is Some(_) else { continue }
      let key = label_key(label.text)
      add_claim(label_claims, key, file.rank, label.class_iri, file.file)
      match spelling.get(key) {
        Some(text) if text.lexical_compare(label.text) <= 0 => ()
        _ => spelling[key] = label.text
      }
      match shown.get(label.class_iri) {
        Some((rank, best)) if !shows_before((file.rank, label), (rank, best)) =>
          ()
        _ => shown[label.class_iri] = (file.rank, label)
      }
    }
  }
  let labels : Map[String, String] = Map([])
  for key, claims in label_claims {
    let label = spelling[key]
    let top = claims[0].targets
    let related = (iri : String) => ancestry[node[iri]].is_related()
    if builtins.reserved.contains(key) {
      for claim in claims {
        for class_iri, names in claim.targets {
          if related(class_iri) {
            problems.push(
              LabelTaken(label~, class_iri~, files=sorted_names(names.iter())),
            )
          }
        }
      }
      continue
    }
    if top.length() > 1 {
      if top.keys().any(related) {
        problems.push(
          AmbiguousLabel(
            label~,
            classes=sorted_names(top.keys()),
            files=sorted_names(top.values().flat_map(names => names.iter())),
          ),
        )
      }
      continue
    }
    guard top.keys().head() is Some(used_by) else { continue }
    labels[key] = used_by
    for lower in claims[1:] {
      for class_iri, names in lower.targets {
        if class_iri != used_by && related(class_iri) {
          problems.push(
            LabelOverruled(
              label~,
              class_iri~,
              used_by~,
              files=sorted_names(names.iter()),
            ),
          )
        }
      }
    }
  }

  // 6. The answers.
  let types : Map[String, DeclaredType] = Map([])
  for i, iri in iris {
    if ancestry[i] is Below([ancestor]) {
      let label = match shown.get(iri) {
        Some((_, statement)) => statement.text
        None => local_name(iri)
      }
      types[iri] = { iri, label, ancestor: builtins.iris[ancestor], }
    }
  }
  let usable : Map[String, String] = Map([])
  for key, iri in labels {
    if types.contains(iri) {
      usable[key] = iri
    }
  }
  let more = problems.length() - max_type_problems
  {
    builtins,
    types,
    labels: usable,
    problems: ReadOnlyArray::from_iter(
      in_order(problems).take(max_type_problems),
    ),
    more_problems: if more > 0 {
      more
    } else {
      0
    },
  }
}

///|
/// True when a view shows the first label and not the second: a label that is
/// not an alternative, then the higher rank, then the language, then the kind,
/// then the character order.
fn shows_before(
  a : (SourceRank, LabelStatement),
  b : (SourceRank, LabelStatement),
) -> Bool {
  let key = (pair : (SourceRank, LabelStatement)) => {
    let (rank, label) = pair
    (label.kind is Alternative, rank, label.language, label.kind)
  }
  let order = key(a).compare(key(b))
  order < 0 || (order == 0 && a.1.text.lexical_compare(b.1.text) < 0)
}

///|
/// The part of the IRI after the last `#` or `/`, or the complete IRI when that
/// part is empty.
fn local_name(iri : String) -> String {
  let at = match iri.rev_find("#") {
    Some(i) => Some(i)
    None => iri.rev_find("/")
  }
  match at {
    Some(i) if i + 1 < iri.length() => iri[i + 1:].to_owned()
    _ => iri
  }
}

///|
/// Two indexes are equal when they give the same answers and the same problems.
pub impl Eq for TypeIndex with fn equal(self, other) {
  self.canonical_text() == other.canonical_text()
}

///|
pub extend TypeIndex with Eq::{equal, not_equal}

///|
pub impl @debug.Debug for TypeIndex with fn to_repr(self) {
  @debug.Debug::to_repr(self.canonical_text())
}

///|
pub extend TypeIndex with @debug.Debug::{to_repr}
