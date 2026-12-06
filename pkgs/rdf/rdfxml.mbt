// RDF/XML reader (RDF 1.1 XML Syntax, sections 6 and 7; design RDF-4). The
// reader is a recursive descent parser over the private XML event stream.

///|
fn rdf_namespace() -> String {
  "http://www.w3.org/1999/02/22-rdf-syntax-ns#"
}

///|
/// Namespace of the W3C Internationalization Tag Set. RDF 1.2 uses its
/// `its:dir` and `its:version` attributes.
fn its_namespace() -> String {
  "http://www.w3.org/2005/11/its"
}

///|
fn rdf_term(name : String) -> Iri {
  { value: rdf_namespace() + name, }
}

///|
/// Base IRI and language of an element. An empty `lang` means no language.
priv struct XmlScope {
  base : Iri?
  lang : String
}

///|
/// Attributes of an element, sorted by their role in the grammar. `props`
/// holds the property attributes in document order.
priv struct RdfAttrs {
  id : String?
  node_id : String?
  about : String?
  resource : String?
  datatype : String?
  parse_type : String?
  props : Array[(Iri, String)]
}

///|
/// Parser state of one call. The state stays inside `parse_rdfxml`.
priv struct RdfXmlReader {
  text : String
  events : Array[XmlEvent]
  graph : GraphName
  quads : Array[Quad]
  /// IRIs that `rdf:ID` values gave. Each IRI can occur one time only.
  ids : Set[String]
  /// Blank node of each `rdf:nodeID` value.
  labels : Map[String, BlankNodeId]
  /// `rdf:nodeID` values of the document. Fresh labels are not in this set.
  reserved : Set[String]
  mut pos : Int32
  mut fresh_count : Int32
}

///|
/// XML 1.0 white space: space, tab, carriage return and line feed.
fn is_xml_whitespace(text : String) -> Bool {
  for ch in text {
    if !(ch == ' ' || ch == '\t' || ch == '\r' || ch == '\n') {
      return false
    }
  }
  true
}

///|
fn is_name_start_char(ch : Char) -> Bool {
  let cp = ch.to_int()
  is_ascii_letter(ch) ||
  ch == '_' ||
  (cp >= 0xC0 && cp <= 0xD6) ||
  (cp >= 0xD8 && cp <= 0xF6) ||
  (cp >= 0xF8 && cp <= 0x2FF) ||
  (cp >= 0x370 && cp <= 0x37D) ||
  (cp >= 0x37F && cp <= 0x1FFF) ||
  (cp >= 0x200C && cp <= 0x200D) ||
  (cp >= 0x2070 && cp <= 0x218F) ||
  (cp >= 0x2C00 && cp <= 0x2FEF) ||
  (cp >= 0x3001 && cp <= 0xD7FF) ||
  (cp >= 0xF900 && cp <= 0xFDCF) ||
  (cp >= 0xFDF0 && cp <= 0xFFFD) ||
  (cp >= 0x10000 && cp <= 0xEFFFF)
}

///|
fn is_name_char(ch : Char) -> Bool {
  let cp = ch.to_int()
  is_name_start_char(ch) ||
  ch == '-' ||
  ch == '.' ||
  (ch >= '0' && ch <= '9') ||
  cp == 0xB7 ||
  (cp >= 0x300 && cp <= 0x36F) ||
  (cp >= 0x203F && cp <= 0x2040)
}

///|
/// Returns `true` when `text` is an XML NCName (a Name with no colon).
fn is_ncname(text : String) -> Bool {
  if text.is_empty() {
    return false
  }
  let mut first = true
  for ch in text {
    let ok = if first { is_name_start_char(ch) } else { is_name_char(ch) }
    if !ok {
      return false
    }
    first = false
  }
  true
}

///|
/// Replaces CR LF and a single CR with LF, as an XML processor does.
fn normalize_xml_line_ends(text : String) -> String {
  text.replace_all(old="\r\n", new="\n").replace_all(old="\r", new="\n")
}

///|
/// Short display form of a name for error messages.
fn display_name(name : XName) -> String {
  if name.ns == rdf_namespace() {
    "rdf:\{name.local_name}"
  } else if name.ns == its_namespace() {
    "its:\{name.local_name}"
  } else {
    name.ns + name.local_name
  }
}

///|
/// The IRI of an element or attribute name: the namespace name and then the
/// local name.
fn name_iri(name : XName, line : Int32) -> Iri raise RdfXmlParseError {
  if name.ns.is_empty() {
    raise Grammar(line~, detail="the name \{name.local_name} has no namespace")
  }
  let full = name.ns + name.local_name
  Iri(full) catch {
    _ => raise Grammar(line~, detail="the name <\{full}> is not a valid IRI")
  }
}

///|
/// Resolves an IRI reference against the base. A relative reference with no
/// base gives `NoBase`.
fn resolve_reference(
  base : Iri?,
  reference : String,
  line : Int32,
) -> Iri raise RdfXmlParseError {
  if is_absolute_iri(reference) {
    return Iri(reference) catch {
      _ => raise Grammar(line~, detail="invalid IRI <\{reference}>")
    }
  }
  guard base is Some(base) else { raise NoBase(line~, reference~) }
  resolve_iri(base, reference) catch {
    InvalidIri(input~, rule~) =>
      raise Grammar(
        line~,
        detail="<\{reference}> gives the invalid IRI <\{input}> against the base (rule \{@debug.to_string(rule)})",
      )
  }
}

///|
/// The scope of an element: `xml:base` resolves against the base of the
/// parent, and `xml:lang` replaces the language of the parent.
fn element_scope(
  parent : XmlScope,
  attrs : Array[(XName, String)],
  line : Int32,
) -> XmlScope raise RdfXmlParseError {
  let mut base = parent.base
  let mut lang = parent.lang
  for attr in attrs {
    let (name, value) = attr
    if name.ns == xml_namespace() {
      match name.local_name {
        "base" => base = Some(resolve_reference(parent.base, value, line))
        "lang" => lang = value
        _ => ()
      }
    }
  }
  { base, lang, }
}

///|
/// Sorts the attributes of an element by their role. Refuses forbidden
/// names and RDF 1.2 attributes. The attributes `ID`, `about`, `resource`,
/// `parseType` and `type` with no namespace are the `rdf:` attributes (RDF
/// 1.1 XML Syntax 6.1.4). Attributes in the `xml` namespace are not in the
/// result.
fn classify_attrs(
  attrs : Array[(XName, String)],
  line : Int32,
) -> RdfAttrs raise RdfXmlParseError {
  let mut id = None
  let mut node_id = None
  let mut about = None
  let mut resource = None
  let mut datatype = None
  let mut parse_type = None
  let props : Array[(Iri, String)] = []
  for attr in attrs {
    let (raw_name, value) = attr
    if raw_name.ns == xml_namespace() {
      continue
    }
    let name = if raw_name.ns.is_empty() {
      match raw_name.local_name {
        "ID" | "about" | "resource" | "parseType" | "type" =>
          { ns: rdf_namespace(), local_name: raw_name.local_name, prefix: "", }
        other =>
          raise Grammar(line~, detail="the attribute \{other} has no namespace")
      }
    } else {
      raw_name
    }
    if name.ns == its_namespace() && name.local_name is ("dir" | "version") {
      raise Grammar(
        line~,
        detail="RDF 1.2 \{display_name(name)} is not supported",
      )
    }
    if name.ns != rdf_namespace() {
      props.push((name_iri(name, line), value))
      continue
    }
    let duplicate = () => {
      Grammar(
        line~,
        detail="the attribute \{display_name(name)} occurs more than one time",
      )
    }
    match name.local_name {
      "ID" => {
        if id is Some(_) {
          raise duplicate()
        }
        id = Some(value)
      }
      "nodeID" => node_id = Some(value)
      "about" => {
        if about is Some(_) {
          raise duplicate()
        }
        about = Some(value)
      }
      "resource" => {
        if resource is Some(_) {
          raise duplicate()
        }
        resource = Some(value)
      }
      "datatype" => datatype = Some(value)
      "parseType" => {
        if parse_type is Some(_) {
          raise duplicate()
        }
        parse_type = Some(value)
      }
      "version" | "annotation" | "annotationNodeID" =>
        raise Grammar(
          line~,
          detail="RDF 1.2 \{display_name(name)} is not supported",
        )
      "RDF"
      | "Description"
      | "li"
      | "aboutEach"
      | "aboutEachPrefix"
      | "bagID" =>
        raise Grammar(
          line~,
          detail="\{display_name(name)} is not allowed as an attribute",
        )
      other => props.push((rdf_term(other), value))
    }
  }
  { id, node_id, about, resource, datatype, parse_type, props, }
}

///|
/// Finds each `rdf:nodeID` value of the document.
fn find_node_ids(events : Array[XmlEvent]) -> Set[String] {
  let found : Set[String] = Set([])
  for event in events {
    if event is Start(attrs~, ..) {
      for attr in attrs {
        let (name, value) = attr
        if name.ns == rdf_namespace() && name.local_name == "nodeID" {
          found.insert(value)
        }
      }
    }
  }
  found
}

///|
fn subject_object(subject : Subject) -> ObjectTerm {
  match subject {
    IriSubject(iri) => IriObject(iri)
    BlankSubject(id) => BlankObject(id)
  }
}

///|
fn RdfXmlReader::emit(
  self : RdfXmlReader,
  subject : Subject,
  predicate : Iri,
  object : ObjectTerm,
) -> Unit {
  self.quads.push(Quad(graph=self.graph, subject~, predicate~, object~))
}

///|
/// The next event, or `None` at the end of the stream.
fn RdfXmlReader::next_event(self : RdfXmlReader) -> XmlEvent? {
  let event = self.events.get(self.pos)
  if event is Some(_) {
    self.pos += 1
  }
  event
}

///|
/// A new blank node with a label that the document does not use.
fn RdfXmlReader::fresh_blank(self : RdfXmlReader) -> BlankNodeId {
  let mut label = "gen\{self.fresh_count}"
  while self.reserved.contains(label) {
    self.fresh_count += 1
    label = "gen\{self.fresh_count}"
  }
  self.fresh_count += 1
  { label, }
}

///|
/// The blank node of an `rdf:nodeID` value. A value that `BlankNodeId` does
/// not accept (for example a value with non-ASCII letters) gets a fresh node.
fn RdfXmlReader::node_id_blank(
  self : RdfXmlReader,
  value : String,
  line : Int32,
) -> BlankNodeId raise RdfXmlParseError {
  if !is_ncname(value) {
    raise Grammar(
      line~,
      detail="rdf:nodeID value \"\{value}\" is not an XML NCName",
    )
  }
  match self.labels.get(value) {
    Some(id) => id
    None => {
      let id = BlankNodeId(value) catch { _ => self.fresh_blank() }
      self.labels[value] = id
      id
    }
  }
}

///|
/// The IRI of an `rdf:ID` value: `#` and the value, resolved against the
/// base. The same IRI from two `rdf:ID` values is an error.
fn RdfXmlReader::id_iri(
  self : RdfXmlReader,
  scope : XmlScope,
  value : String,
  line : Int32,
) -> Iri raise RdfXmlParseError {
  if !is_ncname(value) {
    raise Grammar(
      line~,
      detail="rdf:ID value \"\{value}\" is not an XML NCName",
    )
  }
  let iri = resolve_reference(scope.base, "#" + value, line)
  if self.ids.contains(iri.as_str()) {
    raise Grammar(
      line~,
      detail="rdf:ID value \"\{value}\" gives the IRI <\{iri}> a second time",
    )
  }
  self.ids.insert(iri.as_str())
  iri
}

///|
/// A literal with the language of the scope, if the scope has one.
fn plain_literal(
  value : String,
  scope : XmlScope,
  line : Int32,
) -> Literal raise RdfXmlParseError {
  if scope.lang.is_empty() {
    return Plain(value)
  }
  let lang = LangTag(scope.lang) catch {
    _ => raise Grammar(line~, detail="invalid language tag \"\{scope.lang}\"")
  }
  LangString(value~, lang~)
}

///|
/// A literal with the datatype of an `rdf:datatype` value. An `xsd:string`
/// literal is a plain literal, as in the Turtle family readers.
fn typed_literal(
  value : String,
  datatype : String,
  scope : XmlScope,
  line : Int32,
) -> Literal raise RdfXmlParseError {
  let datatype = resolve_reference(scope.base, datatype, line)
  if datatype == Iri::xsd_string() {
    Plain(value)
  } else {
    Typed(value~, datatype~)
  }
}

///|
/// Adds the triples of the property attributes of `subject`. An `rdf:type`
/// attribute gives an IRI. Each other attribute gives a literal.
fn RdfXmlReader::property_attrs(
  self : RdfXmlReader,
  subject : Subject,
  props : Array[(Iri, String)],
  scope : XmlScope,
  line : Int32,
) -> Unit raise RdfXmlParseError {
  for prop in props {
    let (predicate, value) = prop
    let object = if predicate == Iri::rdf_type() {
      IriObject(resolve_reference(scope.base, value, line))
    } else {
      LiteralObject(plain_literal(value, scope, line))
    }
    self.emit(subject, predicate, object)
  }
}

///|
/// Adds the triple and, when the property element has an `rdf:ID`, the
/// four triples that reify it (RDF 1.1 XML Syntax 7.3).
fn RdfXmlReader::emit_property(
  self : RdfXmlReader,
  id : String?,
  scope : XmlScope,
  line : Int32,
  subject : Subject,
  predicate : Iri,
  object : ObjectTerm,
) -> Unit raise RdfXmlParseError {
  self.emit(subject, predicate, object)
  guard id is Some(value) else { return }
  let statement = IriSubject(self.id_iri(scope, value, line))
  self.emit(statement, Iri::rdf_type(), IriObject(rdf_term("Statement")))
  self.emit(statement, rdf_term("subject"), subject_object(subject))
  self.emit(statement, rdf_term("predicate"), IriObject(predicate))
  self.emit(statement, rdf_term("object"), object)
}

///|
/// nodeElement. The start tag is already read. Gives the subject of the
/// node.
fn RdfXmlReader::node_element(
  self : RdfXmlReader,
  name : XName,
  attrs : Array[(XName, String)],
  line : Int32,
  parent : XmlScope,
) -> Subject raise RdfXmlParseError {
  if name.ns == rdf_namespace() &&
    name.local_name
    is ("RDF"
    | "ID"
    | "about"
    | "parseType"
    | "resource"
    | "nodeID"
    | "datatype"
    | "li"
    | "aboutEach"
    | "aboutEachPrefix"
    | "bagID") {
    raise Grammar(
      line~,
      detail="\{display_name(name)} is not allowed as a node element",
    )
  }
  let type_iri = name_iri(name, line)
  let scope = element_scope(parent, attrs, line)
  let a = classify_attrs(attrs, line)
  let refuse = (attribute : String) => {
    Grammar(line~, detail="\{attribute} is not allowed on a node element")
  }
  if a.resource is Some(_) {
    raise refuse("rdf:resource")
  }
  if a.datatype is Some(_) {
    raise refuse("rdf:datatype")
  }
  if a.parse_type is Some(_) {
    raise refuse("rdf:parseType")
  }
  let subject = match (a.id, a.node_id, a.about) {
    (None, None, None) => BlankSubject(self.fresh_blank())
    (Some(id), None, None) => IriSubject(self.id_iri(scope, id, line))
    (None, Some(node_id), None) =>
      BlankSubject(self.node_id_blank(node_id, line))
    (None, None, Some(about)) =>
      IriSubject(resolve_reference(scope.base, about, line))
    _ =>
      raise Grammar(
        line~,
        detail="a node element has more than one of rdf:ID, rdf:nodeID and rdf:about",
      )
  }
  if type_iri != rdf_term("Description") {
    self.emit(subject, Iri::rdf_type(), IriObject(type_iri))
  }
  self.property_attrs(subject, a.props, scope, line)
  self.property_elt_list(subject, scope)
  subject
}

///|
/// nodeElementList: node elements and white space up to the end tag of the
/// parent. Gives the subject of each node.
fn RdfXmlReader::node_element_list(
  self : RdfXmlReader,
  scope : XmlScope,
) -> Array[Subject] raise RdfXmlParseError {
  let subjects : Array[Subject] = []
  while self.next_event() is Some(event) {
    match event {
      Text(text, line~) =>
        if !is_xml_whitespace(text) {
          raise Grammar(line~, detail="text is not allowed here")
        }
      Start(name~, attrs~, line~, ..) =>
        subjects.push(self.node_element(name, attrs, line, scope))
      End(..) => break
    }
  }
  subjects
}

///|
/// propertyEltList: property elements and white space up to the end tag of
/// the node. Each node has its own `rdf:li` counter.
fn RdfXmlReader::property_elt_list(
  self : RdfXmlReader,
  subject : Subject,
  scope : XmlScope,
) -> Unit raise RdfXmlParseError {
  let li_counter : Ref[Int32] = { val: 1, }
  while self.next_event() is Some(event) {
    match event {
      Text(text, line~) =>
        if !is_xml_whitespace(text) {
          raise Grammar(line~, detail="text is not allowed here")
        }
      Start(name~, attrs~, line~, content_start~, ..) =>
        self.property_elt(
          subject, scope, li_counter, name, attrs, line, content_start,
        )
      End(..) => break
    }
  }
}

///|
/// The predicate of a property element. `rdf:li` gives the next `rdf:_n`
/// of the node.
fn property_predicate(
  name : XName,
  line : Int32,
  li_counter : Ref[Int32],
) -> Iri raise RdfXmlParseError {
  if name.ns == rdf_namespace() {
    match name.local_name {
      "li" => {
        let n = li_counter.val
        li_counter.val = n + 1
        return rdf_term("_\{n}")
      }
      "RDF"
      | "ID"
      | "about"
      | "parseType"
      | "resource"
      | "nodeID"
      | "datatype"
      | "Description"
      | "aboutEach"
      | "aboutEachPrefix"
      | "bagID" =>
        raise Grammar(
          line~,
          detail="\{display_name(name)} is not allowed as a property element",
        )
      _ => ()
    }
  }
  name_iri(name, line)
}

///|
/// Text of a namespace declaration attribute, with a space in front.
fn namespace_declaration(prefix : String, uri : String) -> String {
  let value = uri
    .replace_all(old="&", new="&amp;")
    .replace_all(old="<", new="&lt;")
    .replace_all(old="\"", new="&quot;")
  if prefix.is_empty() {
    " xmlns=\"\{value}\""
  } else {
    " xmlns:\{prefix}=\"\{value}\""
  }
}

///|
/// Reads the content of a parseType Literal element up to its end tag and
/// gives the content as written, with CR LF changed to LF. Each top-level
/// element of the content gets a declaration for each namespace binding
/// from outside the literal that the element or its descendants use: the
/// prefixes of element and attribute names, and the default namespace of
/// an element name with no prefix. A binding that the literal declares on
/// the element or on an ancestor inside the literal is not added.
fn RdfXmlReader::literal_content(
  self : RdfXmlReader,
  content_start : Int32,
) -> String {
  let insertions : Array[(Int32, String)] = []
  // Prefixes that the literal declares, for each open element.
  let declared : Array[Set[String]] = []
  let used : Array[String] = []
  let declarations = StringBuilder()
  let mut insert_at = content_start
  let mut content_end = self.text.length()
  while self.next_event() is Some(event) {
    match event {
      Start(name~, attrs~, declares~, name_end~, ..) => {
        let in_scope : Set[String] = Set::from_array(declares)
        match declared.last() {
          Some(outer) =>
            for prefix in outer {
              in_scope.insert(prefix)
            }
          None => {
            insert_at = name_end
            used.clear()
            declarations.reset()
          }
        }
        let uses = (prefix : String, ns : String) => {
          if !ns.is_empty() &&
            prefix != "xml" &&
            !in_scope.contains(prefix) &&
            !used.contains(prefix) {
            used.push(prefix)
            declarations.write_string(namespace_declaration(prefix, ns))
          }
        }
        uses(name.prefix, name.ns)
        for attr in attrs {
          let (attr_name, _) = attr
          if !attr_name.prefix.is_empty() {
            uses(attr_name.prefix, attr_name.ns)
          }
        }
        declared.push(in_scope)
      }
      End(content_end=end) => {
        guard declared.pop() is Some(_) else {
          content_end = end
          break
        }
        if declared.is_empty() && !declarations.is_empty() {
          insertions.push((insert_at, declarations.to_string()))
        }
      }
      Text(_, ..) => ()
    }
  }
  let out = StringBuilder()
  let mut from = content_start
  for insertion in insertions {
    let (at, text) = insertion
    out.write_string(self.text[from:at].to_owned())
    out.write_string(text)
    from = at
  }
  out.write_string(self.text[from:content_end].to_owned())
  normalize_xml_line_ends(out.to_string())
}

///|
/// propertyElt. The start tag is already read.
fn RdfXmlReader::property_elt(
  self : RdfXmlReader,
  subject : Subject,
  parent : XmlScope,
  li_counter : Ref[Int32],
  name : XName,
  attrs : Array[(XName, String)],
  line : Int32,
  content_start : Int32,
) -> Unit raise RdfXmlParseError {
  let predicate = property_predicate(name, line, li_counter)
  let scope = element_scope(parent, attrs, line)
  let a = classify_attrs(attrs, line)
  if a.about is Some(_) {
    raise Grammar(
      line~,
      detail="rdf:about is not allowed on a property element",
    )
  }
  let only_id = a.node_id is None &&
    a.resource is None &&
    a.datatype is None &&
    a.props.is_empty()
  match a.parse_type {
    Some("Triple") =>
      raise Grammar(
        line~,
        detail="RDF 1.2 rdf:parseType=\"Triple\" is not supported",
      )
    Some(parse_type) => {
      if !only_id {
        raise Grammar(
          line~,
          detail="a property element with rdf:parseType allows only rdf:ID",
        )
      }
      self.parse_type_elt(
        subject,
        predicate,
        a.id,
        scope,
        line,
        parse_type,
        content_start,
      )
    }
    None => self.plain_property_elt(subject, predicate, a, scope, line)
  }
}

///|
/// parseTypeResourcePropertyElt, parseTypeCollectionPropertyElt,
/// parseTypeLiteralPropertyElt and parseTypeOtherPropertyElt. A value other
/// than `Resource` and `Collection` gives an `rdf:XMLLiteral` with the
/// content as written and the namespace declarations that it needs.
fn RdfXmlReader::parse_type_elt(
  self : RdfXmlReader,
  subject : Subject,
  predicate : Iri,
  id : String?,
  scope : XmlScope,
  line : Int32,
  parse_type : String,
  content_start : Int32,
) -> Unit raise RdfXmlParseError {
  match parse_type {
    "Resource" => {
      let node = BlankSubject(self.fresh_blank())
      self.emit_property(
        id,
        scope,
        line,
        subject,
        predicate,
        subject_object(node),
      )
      self.property_elt_list(node, scope)
    }
    "Collection" => {
      let items = self.node_element_list(scope)
      let cells = items.map(_ => self.fresh_blank())
      let head = match cells.get(0) {
        Some(cell) => BlankObject(cell)
        None => IriObject(rdf_term("nil"))
      }
      self.emit_property(id, scope, line, subject, predicate, head)
      for i, item in items {
        let cell = BlankSubject(cells[i])
        self.emit(cell, rdf_term("first"), subject_object(item))
        let rest = match cells.get(i + 1) {
          Some(next) => BlankObject(next)
          None => IriObject(rdf_term("nil"))
        }
        self.emit(cell, rdf_term("rest"), rest)
      }
    }
    _ => {
      let value = self.literal_content(content_start)
      let literal = Typed(value~, datatype=rdf_term("XMLLiteral"))
      self.emit_property(
        id,
        scope,
        line,
        subject,
        predicate,
        LiteralObject(literal),
      )
    }
  }
}

///|
/// resourcePropertyElt, literalPropertyElt and emptyPropertyElt. The
/// content selects the production: a node element, text, or nothing.
fn RdfXmlReader::plain_property_elt(
  self : RdfXmlReader,
  subject : Subject,
  predicate : Iri,
  a : RdfAttrs,
  scope : XmlScope,
  line : Int32,
) -> Unit raise RdfXmlParseError {
  let text = match self.events.get(self.pos) {
    Some(Text(text, line=text_line)) => {
      self.pos += 1
      Some((text, text_line))
    }
    _ => None
  }
  guard self.next_event() is Some(event) else { return }
  match event {
    Start(name~, attrs~, line=node_line, ..) => {
      if text is Some((text, text_line)) && !is_xml_whitespace(text) {
        raise Grammar(line=text_line, detail="text is not allowed here")
      }
      if a.node_id is Some(_) ||
        a.resource is Some(_) ||
        a.datatype is Some(_) ||
        !a.props.is_empty() {
        raise Grammar(
          line~,
          detail="a property element with a node element allows only rdf:ID",
        )
      }
      let node = self.node_element(name, attrs, node_line, scope)
      self.end_after_node()
      self.emit_property(
        a.id,
        scope,
        line,
        subject,
        predicate,
        subject_object(node),
      )
    }
    End(..) =>
      match text {
        Some((text, _)) if !text.is_empty() => {
          if a.node_id is Some(_) ||
            a.resource is Some(_) ||
            !a.props.is_empty() {
            raise Grammar(
              line~,
              detail="a property element with text allows only rdf:ID and rdf:datatype",
            )
          }
          let literal = match a.datatype {
            Some(datatype) => typed_literal(text, datatype, scope, line)
            None => plain_literal(text, scope, line)
          }
          self.emit_property(
            a.id,
            scope,
            line,
            subject,
            predicate,
            LiteralObject(literal),
          )
        }
        _ => self.empty_property_elt(subject, predicate, a, scope, line)
      }
    Text(_, ..) => ()
  }
}

///|
/// Reads the white space and the end tag after the node element of a
/// resourcePropertyElt.
fn RdfXmlReader::end_after_node(
  self : RdfXmlReader,
) -> Unit raise RdfXmlParseError {
  while self.next_event() is Some(event) {
    match event {
      Text(text, line=text_line) =>
        if !is_xml_whitespace(text) {
          raise Grammar(line=text_line, detail="text is not allowed here")
        }
      Start(line=node_line, ..) =>
        raise Grammar(
          line=node_line,
          detail="a property element has more than one node element",
        )
      End(..) => return
    }
  }
}

///|
/// emptyPropertyElt. With no attribute other than `rdf:ID`, the object is an
/// empty literal. With `rdf:datatype`, the object is an empty typed literal.
/// Otherwise the object is the `rdf:resource` IRI, the `rdf:nodeID` blank
/// node or a fresh blank node, and the property attributes describe it.
fn RdfXmlReader::empty_property_elt(
  self : RdfXmlReader,
  subject : Subject,
  predicate : Iri,
  a : RdfAttrs,
  scope : XmlScope,
  line : Int32,
) -> Unit raise RdfXmlParseError {
  let object = match (a.resource, a.node_id, a.datatype) {
    (Some(_), Some(_), _) =>
      raise Grammar(
        line~,
        detail="an empty property element has both rdf:resource and rdf:nodeID",
      )
    (None, None, Some(datatype)) => {
      if !a.props.is_empty() {
        raise Grammar(
          line~,
          detail="rdf:datatype on an empty property element allows only rdf:ID",
        )
      }
      LiteralObject(typed_literal("", datatype, scope, line))
    }
    (_, _, Some(_)) =>
      raise Grammar(
        line~,
        detail="rdf:datatype on an empty property element allows only rdf:ID",
      )
    (None, None, None) if a.props.is_empty() =>
      LiteralObject(plain_literal("", scope, line))
    (resource, node_id, None) => {
      let node = match (resource, node_id) {
        (Some(resource), _) =>
          IriSubject(resolve_reference(scope.base, resource, line))
        (None, Some(node_id)) => BlankSubject(self.node_id_blank(node_id, line))
        (None, None) => BlankSubject(self.fresh_blank())
      }
      self.property_attrs(node, a.props, scope, line)
      subject_object(node)
    }
  }
  self.emit_property(a.id, scope, line, subject, predicate, object)
}

///|
/// Parses an RDF/XML document (RDF 1.1 XML Syntax). Triples go into `graph`.
/// `base` resolves relative IRIs until `xml:base` sets another base. The
/// root element is `rdf:RDF` or one node element. References to simple
/// internal entities are expanded before the XML parser reads the text.
fn parse_rdfxml(
  text : String,
  graph : GraphName,
  base : Iri?,
) -> Dataset raise RdfXmlParseError {
  let text = expand_simple_entities(text)
  let events = xml_events(text)
  let reader : RdfXmlReader = {
    text,
    events,
    graph,
    quads: [],
    ids: Set([]),
    labels: {},
    reserved: find_node_ids(events),
    pos: 0,
    fresh_count: 0,
  }
  let top : XmlScope = { base, lang: "", }
  while reader.next_event() is Some(event) {
    match event {
      Start(name~, attrs~, line~, ..) =>
        if name.ns == rdf_namespace() && name.local_name == "RDF" {
          let scope = element_scope(top, attrs, line)
          let a = classify_attrs(attrs, line)
          if a.id is Some(_) ||
            a.node_id is Some(_) ||
            a.about is Some(_) ||
            a.resource is Some(_) ||
            a.datatype is Some(_) ||
            a.parse_type is Some(_) ||
            !a.props.is_empty() {
            raise Grammar(
              line~,
              detail="rdf:RDF allows only xml:lang and xml:base",
            )
          }
          ignore(reader.node_element_list(scope))
        } else {
          ignore(reader.node_element(name, attrs, line, top))
        }
      Text(_, ..) | End(..) => ()
    }
  }
  Dataset(reader.quads)
}
