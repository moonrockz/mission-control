// RDF format selection and the single parse entry point.

///|
/// Serialization formats that `parse_rdf` can select.
#derive(Eq, Debug)
pub(all) enum RdfFormat {
  Turtle
  TriG
  NTriples
  NQuads
  JsonLd
  RdfXml
}

///|
pub extend RdfFormat with Eq::{equal, not_equal}

///|
pub extend RdfFormat with @debug.Debug::{to_repr}

///|
pub impl Show for RdfFormat with fn output(self, logger) {
  let name = match self {
    Turtle => "Turtle"
    TriG => "TriG"
    NTriples => "N-Triples"
    NQuads => "N-Quads"
    JsonLd => "JSON-LD"
    RdfXml => "RDF/XML"
  }
  logger.write_string(name)
}

///|
fn ascii_lower(text : String) -> String {
  let buf = StringBuilder()
  for ch in text {
    if ch >= 'A' && ch <= 'Z' {
      buf.write_char((ch.to_int() + 32).unsafe_to_char())
    } else {
      buf.write_char(ch)
    }
  }
  buf.to_string()
}

///|
/// Selects a format from a file extension, with or without the leading dot.
/// The match ignores case. Unknown extensions give `None`.
pub fn RdfFormat::of_extension(extension : String) -> RdfFormat? {
  let bare = if extension.has_prefix(".") {
    extension[1:].to_owned()
  } else {
    extension
  }
  match ascii_lower(bare) {
    "ttl" => Some(Turtle)
    "trig" => Some(TriG)
    "nt" => Some(NTriples)
    "nq" => Some(NQuads)
    "jsonld" => Some(JsonLd)
    "rdf" | "owl" => Some(RdfXml)
    _ => None
  }
}

///|
/// Selects a format from a path. Only the last segment (after `/` or `\`)
/// counts, and only the text after its last dot.
pub fn RdfFormat::of_path(path : String) -> RdfFormat? {
  let slash = path.rev_find("/")
  let backslash = path.rev_find("\\")
  let start = match (slash, backslash) {
    (Some(a), Some(b)) => (if a > b { a } else { b }) + 1
    (Some(a), None) => a + 1
    (None, Some(b)) => b + 1
    (None, None) => 0
  }
  match path.rev_find(".") {
    Some(position) if position >= start =>
      RdfFormat::of_extension(path[position + 1:].to_owned())
    _ => None
  }
}

///|
/// The deepest nesting that a reader accepts: `[ ]` and `( )` in the Turtle
/// family, elements in RDF/XML, and arrays and objects in JSON-LD. A deeper
/// nesting gives a parse error. The readers are recursive, so the limit keeps
/// the call stack small on each target.
let max_nesting_depth : Int32 = 128

///|
/// Typed parse error of the RDF/XML reader. Each case has a 1-based line.
#derive(Eq, Debug)
pub(all) suberror RdfXmlParseError {
  Xml(line~ : Int32, detail~ : String)
  Grammar(line~ : Int32, detail~ : String)
  NoBase(line~ : Int32, reference~ : String)
}

///|
pub extend RdfXmlParseError with Eq::{equal, not_equal}

///|
pub extend RdfXmlParseError with @debug.Debug::{to_repr}

///|
/// Parse error of `parse_rdf`. Each case holds the error of the reader for
/// that format.
#derive(Eq, Debug)
pub suberror RdfParseError {
  Turtle(TurtleParseError)
  TriG(TurtleParseError)
  NTriples(TurtleParseError)
  NQuads(TurtleParseError)
  JsonLd(JsonLdParseError)
  RdfXml(RdfXmlParseError)
}

///|
pub extend RdfParseError with Eq::{equal, not_equal}

///|
pub extend RdfParseError with @debug.Debug::{to_repr}

///|
fn turtle_error_line(err : TurtleParseError) -> Int32 {
  match err {
    UnexpectedEnd(line~, ..) => line
    UnexpectedToken(line~, ..) => line
    UndeclaredPrefix(line~, ..) => line
    InvalidTerm(line~, ..) => line
    NoBase(line~, ..) => line
    TooDeep(line~, ..) => line
  }
}

///|
fn turtle_error_message(err : TurtleParseError) -> String {
  match err {
    UnexpectedEnd(expected~, ..) => "unexpected end, expected \{expected}"
    UnexpectedToken(found~, expected~, ..) =>
      "unexpected \{found}, expected \{expected}"
    UndeclaredPrefix(prefix~, ..) => "undeclared prefix \{prefix}"
    InvalidTerm(detail~, ..) => detail
    NoBase(reference~, ..) => "no base IRI for \{reference}"
    TooDeep(limit~, ..) => "nesting deeper than \{limit}"
  }
}

///|
/// 1-based line of the error. `JsonLd(RemoteContext(..))` has no line and
/// gives 1.
pub fn RdfParseError::line(self : RdfParseError) -> Int32 {
  match self {
    Turtle(e) | TriG(e) | NTriples(e) | NQuads(e) => turtle_error_line(e)
    JsonLd(InvalidJson(line~, ..)) => line
    JsonLd(Processing(line~, ..)) => line
    JsonLd(RemoteContext(_)) => 1
    JsonLd(NoBase(line~, ..)) => line
    RdfXml(Xml(line~, ..)) => line
    RdfXml(Grammar(line~, ..)) => line
    RdfXml(NoBase(line~, ..)) => line
  }
}

///|
/// Text that describes the error, without the line.
pub fn RdfParseError::message(self : RdfParseError) -> String {
  match self {
    Turtle(e) | TriG(e) | NTriples(e) | NQuads(e) => turtle_error_message(e)
    JsonLd(InvalidJson(detail~, ..)) => detail
    JsonLd(RemoteContext(url~)) => "no context document for \{url}"
    JsonLd(Processing(code~, ..)) => code
    JsonLd(NoBase(reference~, ..)) => "no base IRI for \{reference}"
    RdfXml(Xml(detail~, ..)) => detail
    RdfXml(Grammar(detail~, ..)) => detail
    RdfXml(NoBase(reference~, ..)) => "no base IRI for \{reference}"
  }
}

///|
/// Documents for remote JSON-LD contexts. The readers do no I/O, so a context
/// is available only when the caller gives its text here.
#derive(Eq, Debug)
pub struct ContextDocuments {
  priv entries : Array[(String, String)]
}

///|
pub extend ContextDocuments with Eq::{equal, not_equal}

///|
pub extend ContextDocuments with @debug.Debug::{to_repr}

///|
/// A set of context documents with no entry.
pub fn ContextDocuments::empty() -> ContextDocuments {
  { entries: [], }
}

///|
/// Builds a set from pairs of URL and JSON text. A later pair with the same
/// URL replaces an earlier one.
pub fn ContextDocuments::ContextDocuments(
  entries : ArrayView[(String, String)],
) -> ContextDocuments {
  let kept : Array[(String, String)] = []
  for entry in entries {
    let (url, _) = entry
    let mut replaced = false
    for i in 0..<kept.length() {
      if kept[i].0 == url {
        kept[i] = entry
        replaced = true
        break
      }
    }
    if !replaced {
      kept.push(entry)
    }
  }
  { entries: kept, }
}

///|
/// JSON text of the context at `url`, if the set has it.
pub fn ContextDocuments::get(self : ContextDocuments, url : String) -> String? {
  for entry in self.entries {
    if entry.0 == url {
      return Some(entry.1)
    }
  }
  None
}

///|
/// Parses `text` as `format` into a dataset. Triples go into `graph`. `base`
/// and `contexts` are for the readers that need them. `expand_context` is the
/// `expandContext` option of the JSON-LD reader (see `parse_jsonld_full`);
/// the other readers ignore it.
pub fn parse_rdf(
  text : String,
  format : RdfFormat,
  graph~ : GraphName = DefaultGraph,
  base? : Iri,
  contexts~ : ContextDocuments = ContextDocuments::empty(),
  expand_context? : String,
) -> Dataset raise RdfParseError {
  match format {
    Turtle =>
      parse_turtle_family(text, TurtleMode::Turtle, graph, base) catch {
        e => raise Turtle(e)
      }
    TriG =>
      parse_turtle_family(text, TurtleMode::TriG, graph, base) catch {
        e => raise TriG(e)
      }
    NTriples =>
      parse_turtle_family(text, TurtleMode::NTriples, graph, base) catch {
        e => raise NTriples(e)
      }
    NQuads =>
      parse_turtle_family(text, TurtleMode::NQuads, graph, base) catch {
        e => raise NQuads(e)
      }
    JsonLd =>
      parse_jsonld_full(text, graph, base, contexts, expand_context?) catch {
        e => raise JsonLd(e)
      }
    RdfXml => parse_rdfxml(text, graph, base) catch { e => raise RdfXml(e) }
  }
}
