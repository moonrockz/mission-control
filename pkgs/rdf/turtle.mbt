// Turtle 1.1 serializer, the Turtle parse error, and the parse_turtle wrapper.

///|
/// Typed parse error for Turtle documents with 1-based line number.
#derive(Eq, Debug)
pub suberror TurtleParseError {
  UnexpectedEnd(line~ : Int32, expected~ : String)
  UnexpectedToken(line~ : Int32, found~ : String, expected~ : String)
  UndeclaredPrefix(line~ : Int32, prefix~ : String)
  InvalidTerm(line~ : Int32, detail~ : String)
  NoBase(line~ : Int32, reference~ : String)
  TooDeep(line~ : Int32, limit~ : Int32)
}

///|
pub extend TurtleParseError with Eq::{equal, not_equal}

///|
pub extend TurtleParseError with @debug.Debug::{to_repr}

///|
fn escape_turtle_string(text : String) -> String {
  let buf = StringBuilder()
  for ch in text {
    match ch {
      '\\' => buf.write_string("\\\\")
      '"' => buf.write_string("\\\"")
      '\n' => buf.write_string("\\n")
      '\r' => buf.write_string("\\r")
      '\t' => buf.write_string("\\t")
      _ => buf.write_char(ch)
    }
  }
  buf.to_string()
}

///|
fn is_pn_local_safe(local_part : String) -> Bool {
  // PN_LOCAL of Turtle 1.1 cannot start with `-`. The serializer then writes
  // the full IRI.
  if local_part.is_empty() || local_part.has_prefix("-") {
    return false
  }
  for ch in local_part {
    let ok = is_ascii_letter(ch) ||
      (ch >= '0' && ch <= '9') ||
      ch == '_' ||
      ch == '-'
    if !ok {
      return false
    }
  }
  true
}

///|
fn format_iri_with_prefixes(
  iri : Iri,
  prefixes : Array[(String, Iri)],
) -> String {
  let raw = iri.as_str()
  for entry in prefixes {
    let (prefix, ns) = entry
    let base = ns.as_str()
    if raw.has_prefix(base) {
      let local_part = raw[base.length():].to_owned()
      if is_pn_local_safe(local_part) {
        return "\{prefix}:\{local_part}"
      }
    }
  }
  "<\{raw}>"
}

///|
fn format_subject_turtle(
  subj : Subject,
  prefixes : Array[(String, Iri)],
) -> String {
  match subj {
    IriSubject(iri) => format_iri_with_prefixes(iri, prefixes)
    BlankSubject(id) => "_:\{id.as_str()}"
  }
}

///|
fn format_object_turtle(
  obj : ObjectTerm,
  prefixes : Array[(String, Iri)],
) -> String {
  match obj {
    IriObject(iri) => format_iri_with_prefixes(iri, prefixes)
    BlankObject(id) => "_:\{id.as_str()}"
    LiteralObject(lit) =>
      match lit {
        Plain(v) => "\"\{escape_turtle_string(v)}\""
        LangString(value~, lang~) =>
          "\"\{escape_turtle_string(value)}\"@\{lang.as_str()}"
        Typed(value~, datatype~) =>
          if datatype == Iri::xsd_string() {
            "\"\{escape_turtle_string(value)}\""
          } else if is_boolean_word(lit) {
            value
          } else {
            let dt = format_iri_with_prefixes(datatype, prefixes)
            "\"\{escape_turtle_string(value)}\"^^\{dt}"
          }
      }
  }
}

///|
/// True for the two literals that Turtle writes as the words `true` and
/// `false`: an `xsd:boolean` with one of these texts. A person writes
/// `owl:deprecated true`, and the writer gives the same text.
fn is_boolean_word(literal : Literal) -> Bool {
  literal is Typed(value~, datatype~) &&
  datatype == Iri::xsd_boolean() &&
  (value == "true" || value == "false")
}

///|
/// The order of two subjects in a Turtle text: each IRI before each blank
/// node, and the texts in the order of their characters. `String::compare`
/// puts a shorter text first, which is not the order that a reader expects.
fn subject_order(a : Subject, b : Subject) -> Int32 {
  match (a, b) {
    (IriSubject(x), IriSubject(y)) => x.as_str().lexical_compare(y.as_str())
    (IriSubject(_), BlankSubject(_)) => -1
    (BlankSubject(_), IriSubject(_)) => 1
    (BlankSubject(x), BlankSubject(y)) => x.as_str().lexical_compare(y.as_str())
  }
}

///|
/// The order of two predicates of one subject: `rdf:type` first, and then the
/// IRIs in the order of their characters.
fn predicate_order(a : Iri, b : Iri) -> Int32 {
  let type_iri = Iri::rdf_type()
  match (a == type_iri, b == type_iri) {
    (true, true) => 0
    (true, false) => -1
    (false, true) => 1
    (false, false) => a.as_str().lexical_compare(b.as_str())
  }
}

///|
/// The place of a kind of literal among the literals with one value.
fn literal_rank(literal : Literal) -> (Int32, String) {
  match literal {
    Plain(_) => (0, "")
    LangString(lang~, ..) => (1, lang.as_str())
    Typed(datatype~, ..) => (2, datatype.as_str())
  }
}

///|
fn literal_value(literal : Literal) -> String {
  match literal {
    Plain(value) => value
    LangString(value~, ..) => value
    Typed(value~, ..) => value
  }
}

///|
/// The order of two objects of one subject and one predicate: each IRI, then
/// each blank node, then each literal, and the texts in the order of their
/// characters. Two literals with one value are in the order of their language
/// tags or of their datatypes.
fn object_order(a : ObjectTerm, b : ObjectTerm) -> Int32 {
  match (a, b) {
    (IriObject(x), IriObject(y)) => x.as_str().lexical_compare(y.as_str())
    (IriObject(_), _) => -1
    (_, IriObject(_)) => 1
    (BlankObject(x), BlankObject(y)) => x.as_str().lexical_compare(y.as_str())
    (BlankObject(_), _) => -1
    (_, BlankObject(_)) => 1
    (LiteralObject(x), LiteralObject(y)) => {
      let by_value = literal_value(x).lexical_compare(literal_value(y))
      if by_value != 0 {
        return by_value
      }
      let (rank_x, tag_x) = literal_rank(x)
      let (rank_y, tag_y) = literal_rank(y)
      if rank_x != rank_y {
        rank_x.compare(rank_y)
      } else {
        tag_x.lexical_compare(tag_y)
      }
    }
  }
}

///|
/// The order of the statements in a Turtle text: the subjects, then the
/// predicates of one subject, then the objects of one predicate.
fn turtle_order(a : Triple, b : Triple) -> Int32 {
  let by_subject = subject_order(a.subject(), b.subject())
  if by_subject != 0 {
    return by_subject
  }
  let by_predicate = predicate_order(a.predicate(), b.predicate())
  if by_predicate != 0 {
    return by_predicate
  }
  object_order(a.object(), b.object())
}

///|
/// The triple as the Turtle text has it. Turtle writes an `xsd:string` literal
/// as a plain string, and `parse_turtle` reads that text as a plain literal.
/// So the two are one statement of the text, and the writer orders and counts
/// them as one.
fn turtle_triple(triple : Triple) -> Triple {
  match triple.object() {
    LiteralObject(Typed(value~, datatype~)) if datatype == Iri::xsd_string() =>
      Triple(
        subject=triple.subject(),
        predicate=triple.predicate(),
        object=LiteralObject(Plain(value)),
      )
    _ => triple
  }
}

///|
/// Serializes RDF triples to readable, deterministic Turtle 1.1 grouped by
/// subject and predicate.
///
/// The text depends only on the set of triples and on the list of prefixes:
/// the order of the triples does not change it, and a triple that the caller
/// gives more than one time is written one time. A literal with the datatype
/// `xsd:string` is the same statement as the plain literal with that text, so
/// the two are written one time, as a plain string. The text has a declaration
/// only for a prefix that a triple uses, and the declarations are in the order
/// of `prefixes`. When `prefixes` has one prefix name more than one time, the
/// first entry of that name is used and the later entries are ignored. The
/// line ends are LF on each system.
///
/// The subjects are in the order of the characters of their IRIs, with each
/// IRI before each blank node. For one subject, `rdf:type` is first and the
/// other predicates are in the order of the characters of their IRIs. For one
/// predicate, the objects are each IRI, then each blank node, then each
/// literal, in the order of their characters. An `xsd:boolean` with the text
/// `true` or `false` is the word `true` or `false`.
pub fn serialize_turtle(
  triples : ReadOnlyArray[Triple],
  prefixes~ : Array[(String, Iri)] = standard_prefixes(),
) -> String {
  if triples.is_empty() {
    return ""
  }
  let ordered : Array[Triple] = triples.iter().map(turtle_triple).collect()
  ordered.sort_by(turtle_order)
  let sorted : Array[Triple] = []
  for t in ordered {
    match sorted.last() {
      Some(previous) if previous == t => ()
      _ => sorted.push(t)
    }
  }
  // One entry for each prefix name. The first entry of a name wins, because a
  // second declaration of the name in the text would replace the first one.
  let declared : Array[(String, Iri)] = []
  for entry in prefixes {
    if !declared.any(d => d.0 == entry.0) {
      declared.push(entry)
    }
  }
  // Mark the declared prefixes that a triple uses. The declarations keep the
  // order of the list, so a new triple never moves a declaration.
  let used : Array[Bool] = declared.map(_ => false)
  let check_iri = (iri : Iri) => {
    let raw = iri.as_str()
    for i, entry in declared {
      let base = entry.1.as_str()
      if raw.has_prefix(base) &&
        is_pn_local_safe(raw[base.length():].to_owned()) {
        used[i] = true
        break
      }
    }
  }
  for t in sorted {
    if t.subject() is IriSubject(iri) {
      check_iri(iri)
    }
    if t.predicate() != Iri::rdf_type() {
      check_iri(t.predicate())
    }
    match t.object() {
      IriObject(iri) => check_iri(iri)
      // The text of a boolean word has no datatype IRI.
      LiteralObject(Typed(datatype~, ..) as literal) if datatype !=
        Iri::xsd_string() &&
        !is_boolean_word(literal) => check_iri(datatype)
      _ => ()
    }
  }
  let used_prefixes : Array[(String, Iri)] = []
  for i, entry in declared {
    if used[i] {
      used_prefixes.push(entry)
    }
  }
  let buf = StringBuilder()
  for entry in used_prefixes {
    buf.write_string("@prefix \{entry.0}: <\{entry.1.as_str()}> .\n")
  }
  if !used_prefixes.is_empty() {
    buf.write_string("\n")
  }
  // Group triples by subject, then predicate.
  let mut i = 0
  let total = sorted.length()
  while i < total {
    let subj = sorted[i].subject()
    buf.write_string(format_subject_turtle(subj, used_prefixes))
    let mut first_pred = true
    while i < total && sorted[i].subject() == subj {
      let pred = sorted[i].predicate()
      if first_pred {
        buf.write_string(" ")
        first_pred = false
      } else {
        buf.write_string(" ;\n    ")
      }
      if pred == Iri::rdf_type() {
        buf.write_string("a")
      } else {
        buf.write_string(format_iri_with_prefixes(pred, used_prefixes))
      }
      buf.write_string(" ")
      let mut first_obj = true
      while i < total &&
            sorted[i].subject() == subj &&
            sorted[i].predicate() == pred {
        if !first_obj {
          buf.write_string(", ")
        }
        first_obj = false
        buf.write_string(
          format_object_turtle(sorted[i].object(), used_prefixes),
        )
        i += 1
      }
    }
    buf.write_string(" .\n")
    if i < total {
      buf.write_string("\n")
    }
  }
  buf.to_string()
}

///|
/// Parses a Turtle 1.1 document into an immutable `Dataset` in `graph`.
/// `base` resolves a relative IRI until the document sets its own base. With
/// no `base`, a relative IRI needs `@base` or `BASE`.
pub fn parse_turtle(
  input : String,
  graph~ : GraphName = DefaultGraph,
  base? : Iri,
) -> Dataset raise TurtleParseError {
  parse_turtle_family(input, TurtleMode::Turtle, graph, base)
}

///|
/// The prefix declarations of a Turtle document: each prefix of an `@prefix`
/// or a `PREFIX` declaration with its namespace IRI, in the order of the first
/// declaration of each prefix. A prefix that the document declares again has
/// the namespace IRI of the last declaration. The empty prefix has the name
/// `""`.
///
/// `base` resolves a relative namespace IRI until the document sets its own
/// base, as `parse_turtle` does. Give the two functions the same `base`: the
/// triples of the document then serialize with these declarations to a text
/// that needs no base.
///
/// The function reads the whole document, so a syntax error, an undeclared
/// prefix or a relative IRI with no base raises `TurtleParseError` with the
/// 1-based line number.
pub fn turtle_prefixes(
  input : String,
  base? : Iri,
) -> Array[(String, Iri)] raise TurtleParseError {
  let parser = run_turtle_family(input, TurtleMode::Turtle, DefaultGraph, base)
  parser.prefixes.iter().collect()
}
