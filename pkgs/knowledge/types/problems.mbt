// The problems of declared types.

///|
/// One problem of the declared types of a workspace. A class in a problem is
/// its IRI.
#derive(Eq, Debug)
pub(all) enum TypeProblem {
  /// A source or a file that Mission Control cannot read, so the types that it
  /// declares are not known. The text names the source.
  Unread(text~ : String)
  /// A file gives a parent to a class of the built-in vocabulary.
  BuiltinParent(class_iri~ : String, parent~ : String, file~ : String)
  /// A file gives a parent to a class whose parents a higher rank decides.
  ParentOverruled(class_iri~ : String, parent~ : String, file~ : String)
  /// A declared class has the name of a built-in type as a label.
  LabelTaken(
    label~ : String,
    class_iri~ : String,
    files~ : ReadOnlyArray[String],
  )
  /// A label of a class names a class of a higher rank.
  LabelOverruled(
    label~ : String,
    class_iri~ : String,
    used_by~ : String,
    files~ : ReadOnlyArray[String],
  )
  /// Two or more classes of one rank have the same label.
  AmbiguousLabel(
    label~ : String,
    classes~ : ReadOnlyArray[String],
    files~ : ReadOnlyArray[String],
  )
  /// The classes of a group are ancestors of each other.
  Circle(classes~ : ReadOnlyArray[String], files~ : ReadOnlyArray[String])
  /// The class has built-in ancestors, and none of them is an ancestor of all
  /// the others.
  UnrelatedAncestors(
    class_iri~ : String,
    ancestors~ : ReadOnlyArray[String],
    files~ : ReadOnlyArray[String],
  )
  /// The statements of a rank go over the limit. The rank and each lower rank
  /// declare no type.
  TooManyStatements(rank~ : SourceRank, limit~ : Int32)
}

///|
pub extend TypeProblem with Eq::{equal, not_equal}

///|
pub extend TypeProblem with @debug.Debug::{to_repr}

///|
/// The files that a person must look at, in character order.
pub fn TypeProblem::files(self : TypeProblem) -> ReadOnlyArray[String] {
  match self {
    BuiltinParent(file~, ..) | ParentOverruled(file~, ..) => [file]
    LabelTaken(files~, ..)
    | LabelOverruled(files~, ..)
    | AmbiguousLabel(files~, ..)
    | Circle(files~, ..)
    | UnrelatedAncestors(files~, ..) => files
    Unread(..) | TooManyStatements(..) => []
  }
}

///|
/// The most names that a message shows. A circle can have thousands.
let shown_names : Int32 = 5

///|
fn names(list : ReadOnlyArray[String]) -> String {
  let shown = list.iter().take(shown_names).map(n => "<\{n}>").collect()
  let more = list.length() - shown.length()
  if more > 0 {
    "\{shown.join(", ")} and \{more} more"
  } else {
    shown.join(", ")
  }
}

///|
/// The problem as a text for people, with the classes and without the files.
pub fn TypeProblem::message(self : TypeProblem) -> String {
  match self {
    Unread(text~) => "\{text}. The types that it declares are not known"
    BuiltinParent(class_iri~, parent~, ..) =>
      "<\{class_iri}> is a built-in class, so the statement that it is a subclass of <\{parent}> has no effect"
    ParentOverruled(class_iri~, parent~, ..) =>
      "the statement that <\{class_iri}> is a subclass of <\{parent}> has no effect, because a source of a higher rank declares the parents of this class"
    LabelTaken(label~, class_iri~, ..) =>
      "the label `\{label}` of <\{class_iri}> is the name of a built-in type. A document with this type is the built-in type"
    LabelOverruled(label~, class_iri~, used_by~, ..) =>
      "the label `\{label}` of <\{class_iri}> names <\{used_by}>, which a source of a higher rank declares"
    AmbiguousLabel(label~, classes~, ..) =>
      "the label `\{label}` is ambiguous: it names \{names(classes)}"
    Circle(classes~, ..) =>
      "these classes are subclasses of each other: \{names(classes)}"
    UnrelatedAncestors(class_iri~, ancestors~, ..) =>
      "<\{class_iri}> has more than one built-in ancestor: \{names(ancestors)}. Declare it as a subclass of one of them"
    TooManyStatements(rank~, limit~) =>
      "the workspace has more than \{limit} statements about classes, so \{rank.label()} and each source of a lower rank declare no type"
  }
}

///|
fn TypeProblem::order(self : TypeProblem) -> Int32 {
  match self {
    Unread(..) => 0
    TooManyStatements(..) => 1
    BuiltinParent(..) => 2
    Circle(..) => 3
    UnrelatedAncestors(..) => 4
    AmbiguousLabel(..) => 5
    LabelTaken(..) => 6
    ParentOverruled(..) => 7
    LabelOverruled(..) => 8
  }
}

///|
/// The problems in order: by kind, then by message, then by file. The order does
/// not depend on the order of the files. Each text is made one time, because a
/// large vocabulary can have thousands of problems.
fn in_order(problems : Array[TypeProblem]) -> Iter[TypeProblem] {
  let keyed = problems.map(problem => {
    (
      problem.order(),
      problem.message(),
      problem.files().iter().join("\n"),
      problem,
    )
  })
  keyed.sort_by((a, b) => {
    let by_kind = a.0.compare(b.0)
    if by_kind != 0 {
      return by_kind
    }
    let by_message = a.1.lexical_compare(b.1)
    if by_message != 0 {
      return by_message
    }
    a.2.lexical_compare(b.2)
  })
  keyed.iter().map(item => item.3)
}
