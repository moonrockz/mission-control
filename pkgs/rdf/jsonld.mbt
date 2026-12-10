// The JSON-LD 1.1 reader entry points and the JSON-LD serializer.

///|
/// Typed parse error of the JSON-LD reader.
///
/// - `InvalidJson`: the text is not JSON. `line` is the 1-based line of the
///   error.
/// - `RemoteContext`: the document refers to a remote context, and the
///   context documents of the caller do not have `url`.
/// - `Processing`: a JSON-LD 1.1 algorithm stopped. `code` is the error code
///   of the JSON-LD 1.1 API, for example `invalid @id value`. `line` is the
///   1-based line of the JSON value that caused it, or 1 when it is not known.
/// - `NoBase`: the reader must resolve the relative IRI reference `reference`,
///   but the caller gave no base IRI and the document set none. `line` is the
///   1-based line of the JSON value. After `"@base": null` in the document,
///   the reader drops such a reference and does not raise this error.
#derive(Eq, Debug)
pub suberror JsonLdParseError {
  InvalidJson(line~ : Int32, detail~ : String)
  RemoteContext(url~ : String)
  Processing(code~ : String, line~ : Int32)
  NoBase(line~ : Int32, reference~ : String)
}

///|
pub extend JsonLdParseError with Eq::{equal, not_equal}

///|
pub extend JsonLdParseError with @debug.Debug::{to_repr}

///|
fn compact_iri_jsonld(iri : Iri, prefixes : Array[(String, Iri)]) -> String {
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
  raw
}

///|
/// External format: W3C JSON-LD 1.1 (`@id`, `@value`, `@language`, `@type`).
fn object_to_jsonld(obj : ObjectTerm, prefixes : Array[(String, Iri)]) -> Json {
  match obj {
    IriObject(iri) =>
      Json::object({ "@id": Json::string(compact_iri_jsonld(iri, prefixes)) })
    BlankObject(id) => Json::object({ "@id": Json::string("_:\{id.as_str()}") })
    LiteralObject(lit) =>
      match lit {
        Plain(v) => Json::string(v)
        LangString(value~, lang~) =>
          Json::object({
            "@value": Json::string(value),
            "@language": Json::string(lang.as_str()),
          })
        Typed(value~, datatype~) =>
          if datatype == Iri::xsd_string() {
            Json::string(value)
          } else {
            Json::object({
              "@value": Json::string(value),
              "@type": Json::string(compact_iri_jsonld(datatype, prefixes)),
            })
          }
      }
  }
}

///|
/// Serializes RDF triples into pretty-printed W3C JSON-LD 1.1 with `@context`
/// and `@graph` (or a single top-level node when exactly one subject is
/// present). External format: W3C JSON-LD 1.1.
pub fn serialize_jsonld(
  triples : ReadOnlyArray[Triple],
  prefixes~ : Array[(String, Iri)] = standard_prefixes(),
) -> String {
  let sorted : Array[Triple] = triples.iter().collect()
  sorted.sort_by((a, b) => a.compare(b))
  let ctx_map : Map[String, Json] = Map([])
  for entry in prefixes {
    ctx_map[entry.0] = Json::string(entry.1.as_str())
  }
  let nodes : Array[Json] = []
  let mut i = 0
  let total = sorted.length()
  while i < total {
    let subj = sorted[i].subject()
    let node : Map[String, Json] = Map([])
    node["@id"] = Json::string(
      match subj {
        IriSubject(iri) => compact_iri_jsonld(iri, prefixes)
        BlankSubject(id) => "_:\{id.as_str()}"
      },
    )
    let types : Array[Json] = []
    while i < total && sorted[i].subject() == subj {
      let pred = sorted[i].predicate()
      if pred == Iri::rdf_type() {
        // `@type` takes IRIs and blank node identifiers only. A literal object
        // goes into an ordinary property.
        let literals : Array[Json] = []
        while i < total &&
              sorted[i].subject() == subj &&
              sorted[i].predicate() == pred {
          match sorted[i].object() {
            IriObject(t_iri) =>
              types.push(Json::string(compact_iri_jsonld(t_iri, prefixes)))
            BlankObject(id) => types.push(Json::string("_:\{id.as_str()}"))
            other => literals.push(object_to_jsonld(other, prefixes))
          }
          i += 1
        }
        if literals.length() > 0 {
          node[compact_iri_jsonld(pred, prefixes)] = if literals.length() == 1 {
            literals[0]
          } else {
            Json::array(literals)
          }
        }
      } else {
        let key = compact_iri_jsonld(pred, prefixes)
        let values : Array[Json] = []
        while i < total &&
              sorted[i].subject() == subj &&
              sorted[i].predicate() == pred {
          values.push(object_to_jsonld(sorted[i].object(), prefixes))
          i += 1
        }
        node[key] = if values.length() == 1 {
          values[0]
        } else {
          Json::array(values)
        }
      }
    }
    if types.length() == 1 {
      node["@type"] = types[0]
    } else if types.length() > 1 {
      node["@type"] = Json::array(types)
    }
    nodes.push(Json::object(node))
  }
  let root : Map[String, Json] = Map([])
  root["@context"] = Json::object(ctx_map)
  if nodes.length() == 1 {
    match nodes[0] {
      Object(single) =>
        for k, v in single {
          root[k] = v
        }
      _ => ()
    }
  } else {
    root["@graph"] = Json::array(nodes)
  }
  Json::object(root).stringify(indent=2)
}

///|
/// Parses a JSON-LD 1.1 document into a dataset with no base IRI and no
/// remote context documents. Triples of the default graph of the document go
/// into `graph`.
pub fn parse_jsonld(
  input : String,
  graph~ : GraphName = DefaultGraph,
) -> Dataset raise JsonLdParseError {
  parse_jsonld_full(input, graph, None, ContextDocuments::empty())
}

///|
/// Parses a JSON-LD 1.1 document into a dataset. The reader applies context
/// processing, expansion, node map generation and the deserialization to RDF
/// of the JSON-LD 1.1 Processing Algorithms and API. `rdfDirection` is null
/// and generalized RDF is off, so triples with a blank node predicate are
/// dropped.
///
/// Triples of the default graph of the document go into `graph`. A node
/// with `@graph` and an `@id` gives a named graph or a blank node graph.
/// `base` is the base IRI of the document. A remote context comes only from
/// `contexts`: a reference that `contexts` does not have raises
/// `RemoteContext`. A relative IRI reference with no base raises `NoBase`.
/// One leading U+FEFF is ignored.
///
/// `expand_context` is the JSON text of the `expandContext` option of the
/// JSON-LD 1.1 API. The reader applies it as the first local context, before
/// the context of the document. When the text is an object with `@context`,
/// the reader uses the value of that entry. Text that is not JSON raises
/// `Processing(code="invalid local context")`.
pub fn parse_jsonld_full(
  text : String,
  graph : GraphName,
  base : Iri?,
  contexts : ContextDocuments,
  expand_context? : String,
) -> Dataset raise JsonLdParseError {
  let document = parse_json_text(text)
  let processor = JsonLdProcessor(contexts)
  let base_text = base.map(b => b.as_str())
  let expanded = processor.expand_document(document, base_text, expand_context)
  let node_map : NodeMap = { graphs: Map([]), }
  ignore(node_map.graph("@default"))
  processor.generate_node_map(
    JArr(expanded),
    node_map,
    "@default",
    NoSubject,
    None,
    None,
  )
  Dataset(processor.node_map_to_quads(node_map, graph))
}
