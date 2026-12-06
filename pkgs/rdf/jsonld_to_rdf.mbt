// JSON-LD 1.1 to RDF (JSON-LD 1.1 Processing Algorithms and API, section 7.2
// Node Map Generation, section 7.4 Generate Blank Node Identifier and section
// 8 RDF Serialization/Deserialization). `rdfDirection` is null and
// `produceGeneralizedRdf` is false.

///|
/// Section 7.4.2: a new blank node identifier, or the one that `identifier`
/// already has.
fn JsonLdProcessor::blank_node(
  self : JsonLdProcessor,
  identifier : String?,
) -> String {
  if identifier is Some(id) && self.blank_labels.get(id) is Some(label) {
    return label
  }
  let label = "_:b\{self.blank_count}"
  self.blank_count += 1
  if identifier is Some(id) {
    self.blank_labels[id] = label
  }
  label
}

///|
/// The active subject of the node map generation.
priv enum NodeMapSubject {
  NoSubject
  SubjectId(String)
  /// A node reference for a reverse property.
  ReverseOf(JVal)
}

///|
/// The graphs of a node map, in the order that the algorithm makes them.
/// Each graph maps a subject to its node.
priv struct NodeMap {
  graphs : Map[String, Map[String, JMap]]
}

///|
fn NodeMap::graph(self : NodeMap, name : String) -> Map[String, JMap] {
  match self.graphs.get(name) {
    Some(g) => g
    None => {
      let g : Map[String, JMap] = Map([])
      self.graphs[name] = g
      g
    }
  }
}

///|
/// Appends `value` to the array entry `key` of `node`.
fn push_entry(node : JMap, key : String, value : JVal) -> Unit {
  match node.get(key) {
    Some(JArr(items)) => items.push(value)
    _ => node.set(key, JArr([value]))
  }
}

///|
/// The node map key of a node whose `@id` expanded to null. The key is not a
/// well-formed IRI, so the RDF conversion drops the triples of the node.
let null_node_id : String = "@null"

///|
/// Section 7.2.2: adds the expanded `element` to `node_map`.
fn JsonLdProcessor::generate_node_map(
  self : JsonLdProcessor,
  element : JVal,
  node_map : NodeMap,
  active_graph : String,
  active_subject : NodeMapSubject,
  active_property : String?,
  list : Array[JVal]?,
) -> Unit raise JsonLdParseError {
  let m = match element {
    JArr(items) => {
      for item in items {
        self.generate_node_map(
          item, node_map, active_graph, active_subject, active_property, list,
        )
      }
      return
    }
    JObj(m) => m
    _ => return
  }
  let graph = node_map.graph(active_graph)
  let subject_node = match active_subject {
    SubjectId(id) => graph.get(id)
    _ => None
  }
  match m.get("@type") {
    Some(JArr(types)) =>
      for i in 0..<types.length() {
        if types[i] is JStr(t) && is_blank_node_text(t) {
          types[i] = JStr(self.blank_node(Some(t)))
        }
      }
    Some(JStr(t)) if is_blank_node_text(t) =>
      m.set("@type", JStr(self.blank_node(Some(t))))
    _ => ()
  }
  if m.contains("@value") {
    match (list, subject_node, active_property) {
      (Some(l), _, _) => l.push(element)
      (None, Some(node), Some(p)) => push_entry(node, p, element)
      _ => ()
    }
    return
  }
  if m.get("@list") is Some(list_value) {
    let items : Array[JVal] = []
    self.generate_node_map(
      list_value,
      node_map,
      active_graph,
      active_subject,
      active_property,
      Some(items),
    )
    let result = jobj([("@list", JArr(items))])
    match (list, subject_node, active_property) {
      (Some(l), _, _) => l.push(result)
      (None, Some(node), Some(p)) => push_entry(node, p, result)
      _ => ()
    }
    return
  }
  let id = match m.get("@id") {
    Some(JStr(text)) => {
      m.remove("@id")
      if is_blank_node_text(text) {
        self.blank_node(Some(text))
      } else {
        text
      }
    }
    Some(_) => {
      m.remove("@id")
      null_node_id
    }
    None => self.blank_node(None)
  }
  let node = match graph.get(id) {
    Some(n) => n
    None => {
      let n = JMap()
      n.set("@id", JStr(id))
      graph[id] = n
      n
    }
  }
  match (active_subject, active_property) {
    (ReverseOf(reference), Some(p)) => push_entry(node, p, reference)
    (_, Some(p)) => {
      let reference = jobj([("@id", JStr(id))])
      match (list, subject_node) {
        (Some(l), _) => l.push(reference)
        (None, Some(subject)) => push_entry(subject, p, reference)
        (None, None) => ()
      }
    }
    _ => ()
  }
  if m.get("@type") is Some(types) {
    for t in as_array(types) {
      let present = match node.get("@type") {
        Some(JArr(existing)) => existing.iter().any(e => e.same(t))
        _ => false
      }
      if !present {
        push_entry(node, "@type", t)
      }
    }
    m.remove("@type")
  }
  if m.get("@index") is Some(index) {
    if node.get("@index") is Some(existing) && !existing.same(index) {
      self.at(m.line)
      raise self.error("conflicting indexes")
    }
    node.set("@index", index)
    m.remove("@index")
  }
  if m.get("@reverse") is Some(JObj(reverse_map)) {
    let referenced = jobj([("@id", JStr(id))])
    for p in reverse_map.keys() {
      for v in as_array(reverse_map.get(p).unwrap_or(JNull)) {
        self.generate_node_map(
          v,
          node_map,
          active_graph,
          ReverseOf(referenced),
          Some(p),
          None,
        )
      }
    }
    m.remove("@reverse")
  }
  if m.get("@graph") is Some(graph_value) {
    ignore(node_map.graph(id))
    self.generate_node_map(graph_value, node_map, id, NoSubject, None, None)
    m.remove("@graph")
  }
  if m.get("@included") is Some(included) {
    self.generate_node_map(
      included,
      node_map,
      active_graph,
      NoSubject,
      None,
      None,
    )
    m.remove("@included")
  }
  for p in m.keys() {
    let property = if is_blank_node_text(p) {
      self.blank_node(Some(p))
    } else {
      p
    }
    if node.get(property) is None {
      node.set(property, JArr([]))
    }
    self.generate_node_map(
      m.get(p).unwrap_or(JNull),
      node_map,
      active_graph,
      SubjectId(id),
      Some(property),
      None,
    )
  }
}

///|
/// The RDF term of an IRI or a blank node identifier. Text that is not well
/// formed gives `None`.
fn node_term(text : String) -> ObjectTerm? {
  if is_blank_node_text(text) {
    let id = BlankNodeId(text[2:].to_owned()) catch { _ => return None }
    Some(BlankObject(id))
  } else {
    well_formed_iri(text).map(iri => IriObject(iri))
  }
}

///|
/// The IRI of `text` when it is well formed for RDF: a valid `Iri` with at
/// most one `#`.
fn well_formed_iri(text : String) -> Iri? {
  let mut hashes = 0
  for ch in text {
    if ch == '#' {
      hashes += 1
    }
  }
  if hashes > 1 {
    return None
  }
  let iri = Iri(text) catch { _ => return None }
  Some(iri)
}

///|
fn node_subject(text : String) -> Subject? {
  match node_term(text) {
    Some(IriObject(iri)) => Some(IriSubject(iri))
    Some(BlankObject(id)) => Some(BlankSubject(id))
    _ => None
  }
}

///|
fn rdf_term_iri(name : String) -> Iri {
  { value: "http://www.w3.org/1999/02/22-rdf-syntax-ns#\{name}", }
}

///|
fn xsd_term_iri(name : String) -> Iri {
  { value: "http://www.w3.org/2001/XMLSchema#\{name}", }
}

///|
/// The digits and the decimal exponent of a finite, not negative number:
/// the number is `d.ddd` times 10 to the exponent. Zero gives no digits.
fn decimal_digits(n : Double) -> (String, Int32) {
  let text = n.to_string()
  let (mantissa, exponent) = match text.find("e") {
    Some(i) => {
      let exp_text = text[i + 1:].to_owned()
      let negative = exp_text.has_prefix("-")
      let mut e = 0
      for ch in exp_text {
        if ch >= '0' && ch <= '9' {
          e = e * 10 + (ch.to_int() - '0'.to_int())
        }
      }
      (text[:i].to_owned(), if negative { -e } else { e })
    }
    None => (text, 0)
  }
  let (int_part, frac_part) = match mantissa.find(".") {
    Some(i) => (mantissa[:i].to_owned(), mantissa[i + 1:].to_owned())
    None => (mantissa, "")
  }
  let all = int_part + frac_part
  let mut lead = 0
  while lead < all.length() &&
        all.code_unit_at(lead) == '0'.to_int().to_uint16() {
    lead += 1
  }
  let mut end = all.length()
  while end > lead && all.code_unit_at(end - 1) == '0'.to_int().to_uint16() {
    end -= 1
  }
  if end == lead {
    return ("", 0)
  }
  (all[lead:end].to_owned(), int_part.length() - 1 + exponent - lead)
}

///|
/// Rounds a digit string to `count` digits, half up. The result can carry
/// into one more leading digit; the second value is then 1.
fn round_digits(digits : String, count : Int32) -> (String, Int32) {
  if digits.length() <= count {
    return (digits, 0)
  }
  let values : Array[Int32] = []
  for i in 0..<count {
    values.push(digits.code_unit_at(i).to_int() - '0'.to_int())
  }
  if digits.code_unit_at(count).to_int() - '0'.to_int() >= 5 {
    let mut i = count - 1
    while i >= 0 {
      if values[i] == 9 {
        values[i] = 0
        i -= 1
      } else {
        values[i] += 1
        break
      }
    }
    if i < 0 {
      values.insert(0, 1)
      ignore(values.pop())
      let buf = StringBuilder()
      for v in values {
        buf.write_string(v.to_string())
      }
      return (buf.to_string(), 1)
    }
  }
  let buf = StringBuilder()
  for v in values {
    buf.write_string(v.to_string())
  }
  (buf.to_string(), 0)
}

///|
/// The canonical `xsd:double` form of a number (section 8.6): one digit, a
/// point, at least one digit, `E` and the exponent. The mantissa has at most
/// 16 digits.
fn canonical_double(n : Double) -> String {
  if n.is_nan() {
    return "NaN"
  }
  if n.is_inf() {
    return if n > 0.0 { "INF" } else { "-INF" }
  }
  let (raw_digits, raw_exponent) = decimal_digits(n.abs())
  if raw_digits.is_empty() {
    return "0.0E0"
  }
  let (rounded, carry) = round_digits(raw_digits, 16)
  let mut end = rounded.length()
  while end > 1 && rounded.code_unit_at(end - 1) == '0'.to_int().to_uint16() {
    end -= 1
  }
  let digits = rounded[:end].to_owned()
  let fraction = if digits.length() > 1 { digits[1:].to_owned() } else { "0" }
  let sign = if n < 0.0 { "-" } else { "" }
  "\{sign}\{digits[:1].to_owned()}.\{fraction}E\{raw_exponent + carry}"
}

///|
/// The canonical `xsd:integer` form of a number with no fractional part and
/// an absolute value less than 10 to the 21.
fn canonical_integer(n : Double) -> String {
  let (digits, exponent) = decimal_digits(n.abs())
  if digits.is_empty() {
    return "0"
  }
  let buf = StringBuilder()
  if n < 0.0 {
    buf.write_char('-')
  }
  buf.write_string(digits)
  for _ in 0..<(exponent + 1 - digits.length()) {
    buf.write_char('0')
  }
  buf.to_string()
}

///|
let hex_digits : Array[Char] = [
  '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'a', 'b', 'c', 'd', 'e', 'f',
]

///|
/// Writes a JSON string with the escapes of RFC 8785.
fn write_jcs_string(buf : StringBuilder, text : String) -> Unit {
  buf.write_char('"')
  for ch in text {
    match ch {
      '"' => buf.write_string("\\\"")
      '\\' => buf.write_string("\\\\")
      '\u{08}' => buf.write_string("\\b")
      '\u{0C}' => buf.write_string("\\f")
      '\n' => buf.write_string("\\n")
      '\r' => buf.write_string("\\r")
      '\t' => buf.write_string("\\t")
      _ =>
        if ch.to_int() < 0x20 {
          let code = ch.to_int()
          buf.write_string("\\u00")
          buf.write_char(hex_digits[code / 16])
          buf.write_char(hex_digits[code % 16])
        } else {
          buf.write_char(ch)
        }
    }
  }
  buf.write_char('"')
}

///|
/// Writes a JSON value in the JSON Canonicalization Scheme (RFC 8785).
fn write_jcs(buf : StringBuilder, value : JVal) -> Unit {
  match value {
    JNull => buf.write_string("null")
    JBool(b) => buf.write_string(if b { "true" } else { "false" })
    JNum(n) =>
      buf.write_string(
        if n.is_nan() || n.is_inf() {
          "null"
        } else if n == 0.0 {
          "0"
        } else {
          n.to_string()
        },
      )
    JStr(s) => write_jcs_string(buf, s)
    JArr(items) => {
      buf.write_char('[')
      for i, item in items {
        if i > 0 {
          buf.write_char(',')
        }
        write_jcs(buf, item)
      }
      buf.write_char(']')
    }
    JObj(m) => {
      buf.write_char('{')
      for i, key in sorted_strings(m.keys()) {
        if i > 0 {
          buf.write_char(',')
        }
        write_jcs_string(buf, key)
        buf.write_char(':')
        write_jcs(buf, m.get(key).unwrap_or(JNull))
      }
      buf.write_char('}')
    }
  }
}

///|
fn canonical_json(value : JVal) -> String {
  let buf = StringBuilder()
  write_jcs(buf, value)
  buf.to_string()
}

///|
/// One triple that the RDF conversion makes, before it gets its graph.
priv struct RdfStatement {
  subject : Subject
  predicate : Iri
  object : ObjectTerm
}

///|
/// Section 8.2.2: the RDF term of a node object, a list object or a value
/// object. `None` is a resource that is not well formed.
fn JsonLdProcessor::object_to_rdf(
  self : JsonLdProcessor,
  item : JVal,
  list_triples : Array[RdfStatement],
) -> ObjectTerm? {
  guard item is JObj(m) else { return None }
  if m.get("@list") is Some(list) {
    return Some(self.list_to_rdf(as_array(list), list_triples))
  }
  guard m.get("@value") is Some(value) else {
    return match m.get("@id") {
      Some(JStr(id)) => node_term(id)
      _ => None
    }
  }
  let datatype_text = match m.get("@type") {
    Some(JStr(t)) => Some(t)
    Some(_) => return None
    None => None
  }
  let mut datatype : Iri? = None
  let is_json = datatype_text == Some("@json")
  if datatype_text is Some(t) && !is_json {
    guard well_formed_iri(t) is Some(dt) else { return None }
    datatype = Some(dt)
  }
  let language = match m.get("@language") {
    Some(JStr(tag)) => Some(LangTag(tag) catch { _ => return None })
    Some(_) => return None
    None => None
  }
  let lexical = if is_json {
    datatype = Some(rdf_term_iri("JSON"))
    canonical_json(value)
  } else {
    match value {
      JBool(b) => {
        if datatype is None {
          datatype = Some(Iri::xsd_boolean())
        }
        if b {
          "true"
        } else {
          "false"
        }
      }
      JNum(n) => {
        let is_double = datatype == Some(xsd_term_iri("double"))
        if n.is_nan() ||
          n.is_inf() ||
          n.floor() != n ||
          n.abs() >= 1.0e21 ||
          is_double {
          if datatype is None {
            datatype = Some(xsd_term_iri("double"))
          }
          canonical_double(n)
        } else {
          if datatype is None {
            datatype = Some(Iri::xsd_integer())
          }
          canonical_integer(n)
        }
      }
      JStr(s) => s
      _ => return None
    }
  }
  match (language, datatype) {
    (Some(lang), _) => Some(LiteralObject(LangString(value=lexical, lang~)))
    (None, Some(dt)) if dt != Iri::xsd_string() =>
      Some(LiteralObject(Typed(value=lexical, datatype=dt)))
    (None, _) => Some(LiteralObject(Plain(lexical)))
  }
}

///|
/// Section 8.3.2: the RDF collection of `list`. The triples of the
/// collection go into `list_triples`.
fn JsonLdProcessor::list_to_rdf(
  self : JsonLdProcessor,
  list : Array[JVal],
  list_triples : Array[RdfStatement],
) -> ObjectTerm {
  if list.is_empty() {
    return IriObject(rdf_term_iri("nil"))
  }
  let nodes : Array[BlankNodeId] = list.map(_ => {
    let label = self.blank_node(None)
    BlankNodeId::{ label: label[2:].to_owned(), }
  })
  for i, item in list {
    let subject = BlankSubject(nodes[i])
    let embedded : Array[RdfStatement] = []
    if self.object_to_rdf(item, embedded) is Some(object) {
      list_triples.push({ subject, predicate: rdf_term_iri("first"), object, })
    }
    let rest = if i + 1 < nodes.length() {
      BlankObject(nodes[i + 1])
    } else {
      IriObject(rdf_term_iri("nil"))
    }
    list_triples.push({
      subject,
      predicate: rdf_term_iri("rest"),
      object: rest,
    })
    list_triples.append(embedded)
  }
  BlankObject(nodes[0])
}

///|
/// Section 8.1.2: the quads of `node_map`. The default graph of the
/// document goes into `default_graph`.
fn JsonLdProcessor::node_map_to_quads(
  self : JsonLdProcessor,
  node_map : NodeMap,
  default_graph : GraphName,
) -> Array[Quad] {
  let quads : Array[Quad] = []
  for graph_name, graph in node_map.graphs {
    let target = if graph_name == "@default" {
      default_graph
    } else {
      match node_term(graph_name) {
        Some(IriObject(iri)) => NamedGraph(iri)
        Some(BlankObject(id)) => BlankGraph(id)
        _ => continue
      }
    }
    for subject_text, node in graph {
      guard node_subject(subject_text) is Some(subject) else { continue }
      for property in node.keys() {
        let values = as_array(node.get(property).unwrap_or(JNull))
        if property == "@type" {
          for t in values {
            if t is JStr(text) && node_term(text) is Some(object) {
              quads.push(
                Quad(graph=target, subject~, predicate=Iri::rdf_type(), object~),
              )
            }
          }
          continue
        }
        if is_jsonld_keyword(property) || is_blank_node_text(property) {
          continue
        }
        guard well_formed_iri(property) is Some(predicate) else { continue }
        for item in values {
          let list_triples : Array[RdfStatement] = []
          if self.object_to_rdf(item, list_triples) is Some(object) {
            quads.push(Quad(graph=target, subject~, predicate~, object~))
          }
          for t in list_triples {
            quads.push(
              Quad(
                graph=target,
                subject=t.subject,
                predicate=t.predicate,
                object=t.object,
              ),
            )
          }
        }
      }
    }
  }
  quads
}
