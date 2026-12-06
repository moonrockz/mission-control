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
          } else {
            let dt = format_iri_with_prefixes(datatype, prefixes)
            "\"\{escape_turtle_string(value)}\"^^\{dt}"
          }
      }
  }
}

///|
/// Serializes RDF triples to readable, deterministic Turtle 1.1 grouped by
/// subject and predicate.
pub fn serialize_turtle(
  triples : ReadOnlyArray[Triple],
  prefixes~ : Array[(String, Iri)] = standard_prefixes(),
) -> String {
  if triples.is_empty() {
    return ""
  }
  let sorted : Array[Triple] = triples.iter().collect()
  sorted.sort_by((a, b) => a.compare(b))
  // Determine which declared prefixes are actually referenced.
  let used_prefixes : Array[(String, Iri)] = []
  let check_iri = (iri : Iri) => {
    let raw = iri.as_str()
    for entry in prefixes {
      let (p, ns) = entry
      let base = ns.as_str()
      if raw.has_prefix(base) &&
        is_pn_local_safe(raw[base.length():].to_owned()) {
        let mut already = false
        for u in used_prefixes {
          if u.0 == p {
            already = true
            break
          }
        }
        if !already {
          used_prefixes.push(entry)
        }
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
      LiteralObject(Typed(datatype~, ..)) if datatype != Iri::xsd_string() =>
        check_iri(datatype)
      _ => ()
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
/// Parses a Turtle 1.1 document into an immutable `Dataset` in `graph`. The
/// document has no base IRI, so a relative IRI needs `@base` or `BASE`.
pub fn parse_turtle(
  input : String,
  graph~ : GraphName = DefaultGraph,
) -> Dataset raise TurtleParseError {
  parse_turtle_family(input, TurtleMode::Turtle, graph, None)
}
