// The built-in classes that a workspace can extend.

///|
/// The classes of the built-in vocabulary with their hierarchy, and the names
/// that a document or an effort already uses for a built-in type.
pub struct BuiltinVocabulary {
  priv iris : ReadOnlyArray[String]
  priv index : Map[String, Int32]
  /// `above[i]` has the ancestors of class `i`, without `i`.
  priv above : ReadOnlyArray[Map[Int32, Unit]]
  /// In lower case.
  priv reserved : Map[String, Unit]
}

///|
/// Reads the built-in classes from the dataset of the built-in vocabulary.
/// `reserved_names` has each name that is a built-in type, such as `Product`.
/// A declared class cannot take such a name.
pub fn BuiltinVocabulary::of_dataset(
  dataset : @rdf.Dataset,
  reserved_names~ : ArrayView[String],
) -> BuiltinVocabulary {
  let statements = ClassStatements::of_dataset(
    dataset,
    rank=LocalDictionary,
    file="",
  )
  let iris = statements.classes.iter().collect()
  iris.sort_by((a, b) => a.lexical_compare(b))
  let index : Map[String, Int32] = Map([])
  for i, iri in iris {
    index[iri] = i
  }
  let parents : Array[Array[Int32]] = Array::makei(iris.length(), _ => [])
  for statement in statements.parents {
    if (index.get(statement.class_iri), index.get(statement.parent))
      is (Some(child), Some(parent)) {
      parents[child].push(parent)
    }
  }
  let above : Array[Map[Int32, Unit]] = []
  for i in 0..<iris.length() {
    let found : Map[Int32, Unit] = Map([])
    let queue = parents[i].copy()
    while queue.pop() is Some(parent) {
      if parent != i && !found.contains(parent) {
        found[parent] = ()
        queue.append(parents[parent])
      }
    }
    above.push(found)
  }
  let reserved : Map[String, Unit] = Map([])
  for name in reserved_names {
    reserved[label_key(name)] = ()
  }
  {
    iris: ReadOnlyArray::from_array(iris),
    index,
    above: ReadOnlyArray::from_array(above),
    reserved,
  }
}

///|
/// A vocabulary with no classes.
pub fn BuiltinVocabulary::empty() -> BuiltinVocabulary {
  { iris: [], index: Map([]), above: [], reserved: Map([]), }
}

///|
/// True when the vocabulary has the class.
pub fn BuiltinVocabulary::contains(
  self : BuiltinVocabulary,
  iri : String,
) -> Bool {
  self.index.contains(iri)
}

///|
/// True when `iri` is the built-in class `ancestor` or a subclass of it.
pub fn BuiltinVocabulary::is_a(
  self : BuiltinVocabulary,
  iri : String,
  ancestor : String,
) -> Bool {
  match (self.index.get(iri), self.index.get(ancestor)) {
    (Some(child), Some(parent)) =>
      child == parent || self.above[child].contains(parent)
    _ => false
  }
}

///|
/// Keeps the classes that are not an ancestor of a different class of the list.
/// The result has the order of the vocabulary and each class one time.
fn BuiltinVocabulary::most_specific(
  self : BuiltinVocabulary,
  classes : Array[Int32],
) -> Array[Int32] {
  let distinct = classes.copy()
  distinct.sort()
  distinct.dedup()
  if distinct.length() < 2 {
    return distinct
  }
  distinct.filter(a => !distinct.any(b => a != b && self.above[b].contains(a)))
}

///|
/// The form of a name that the comparison of labels uses.
fn label_key(text : String) -> String {
  text.trim().to_owned().to_lower()
}
