// The statements about classes that one RDF file makes. The index of the
// declared types reads nothing else from a file.

///|
/// How much a source can decide. When two sources disagree about a class or a
/// label, the earlier case wins.
#derive(Eq, Compare, Debug)
pub(all) enum SourceRank {
  /// The folder `.mission-control/dictionary` of the workspace.
  LocalDictionary
  /// A knowledge bundle in the tree of the workspace.
  WorkspaceBundle
  /// A mounted dictionary or bundle, or an installed standard.
  Mount
}

///|
pub extend SourceRank with Eq::{equal, not_equal}

///|
pub extend SourceRank with Compare::{compare}

///|
pub extend SourceRank with @debug.Debug::{to_repr}

///|
/// The rank as a text for people.
pub fn SourceRank::label(self : SourceRank) -> String {
  match self {
    LocalDictionary => "the local dictionary"
    WorkspaceBundle => "the knowledge bundles of the workspace"
    Mount => "the mounts and the installed standards"
  }
}

///|
/// The order in which a label is chosen to show a class: `skos:prefLabel`,
/// then `rdfs:label`. A `skos:altLabel` finds a class and is never shown when
/// the class has a different label.
#derive(Eq, Compare)
priv enum LabelKind {
  Preferred
  Plain
  Alternative
}

///|
/// English of each region first, then no language, then each other language.
#derive(Eq, Compare)
priv enum LabelLanguage {
  English
  Untagged
  Other
}

///|
priv struct LabelStatement {
  class_iri : String
  kind : LabelKind
  language : LabelLanguage
  text : String
}

///|
priv struct ParentStatement {
  class_iri : String
  parent : String
}

///|
/// The class statements of one RDF file, with the rank and the name of the
/// file.
pub struct ClassStatements {
  priv rank : SourceRank
  priv file : String
  /// The IRI subjects with the type `rdfs:Class` or `owl:Class`, or with a
  /// parent.
  priv classes : ReadOnlyArray[String]
  /// The number of statements that give the type `rdfs:Class` or `owl:Class`.
  priv declarations : Int32
  priv parents : ReadOnlyArray[ParentStatement]
  /// The labels of each IRI subject. A different file can say that the subject
  /// is a class.
  priv labels : ReadOnlyArray[LabelStatement]
}

///|
/// Reads the class statements of the dataset of one file. `file` is the name of
/// the file in problems. A parent that is a blank node, such as an OWL
/// restriction, is not a class that a document can have as its type.
pub fn ClassStatements::of_dataset(
  dataset : @rdf.Dataset,
  rank~ : SourceRank,
  file~ : String,
) -> ClassStatements {
  let classes : Map[String, Unit] = Map([])
  let mut declarations = 0
  let parents : Array[ParentStatement] = []
  let labels : Array[LabelStatement] = []
  let rdf_type = @rdf.Iri::rdf_type()
  let sub_class_of = @rdf.Iri::rdfs_sub_class_of()
  let class_types = [@rdf.Iri::rdfs_class(), @rdf.Iri::owl_class()]
  let label_kinds : Array[(@rdf.Iri, LabelKind)] = [
    (@rdf.Iri::skos_pref_label(), Preferred),
    (@rdf.Iri::rdfs_label(), Plain),
    (@rdf.Iri::skos_alt_label(), Alternative),
  ]
  for quad in dataset.quads() {
    guard quad.subject() is IriSubject(subject) else { continue }
    let class_iri = subject.as_str()
    let predicate = quad.predicate()
    match quad.object() {
      IriObject(target) =>
        if predicate == sub_class_of {
          classes[class_iri] = ()
          // Each class is a subclass of itself, which says nothing new.
          if target != subject {
            parents.push({ class_iri, parent: target.as_str(), })
          }
        } else if predicate == rdf_type && class_types.contains(target) {
          classes[class_iri] = ()
          declarations += 1
        }
      LiteralObject(literal) =>
        if label_kinds.search_by(pair => pair.0 == predicate) is Some(at) {
          let text = literal.lexical().trim().to_owned()
          if !text.is_empty() {
            let language : LabelLanguage = match literal {
              LangString(lang~, ..) =>
                if lang.as_str() == "en" || lang.as_str().has_prefix("en-") {
                  English
                } else {
                  Other
                }
              _ => Untagged
            }
            labels.push({ class_iri, kind: label_kinds[at].1, language, text, })
          }
        }
      BlankObject(_) => ()
    }
  }
  {
    rank,
    file,
    classes: ReadOnlyArray::from_iter(classes.keys()),
    declarations,
    parents: ReadOnlyArray::from_array(parents),
    labels: ReadOnlyArray::from_array(labels),
  }
}

///|
/// True when the file says nothing about a class or a label.
pub fn ClassStatements::is_empty(self : ClassStatements) -> Bool {
  self.classes.is_empty() && self.labels.is_empty()
}
