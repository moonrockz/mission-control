// Recursive descent parser of the Turtle family: Turtle, TriG, N-Triples and
// N-Quads (RDF 1.1). One grammar with a mode value (design RDF-2).

///|
/// Grammar of one parse. Turtle and TriG allow directives, prefixed names,
/// `[ ]`, `( )`, `a`, `;`, `,` and numeric and boolean literals. Only TriG
/// allows graph blocks. N-Triples and N-Quads allow one statement on each
/// line with absolute IRIs, and only N-Quads allows a graph label.
priv enum TurtleMode {
  Turtle
  TriG
  NTriples
  NQuads
}

///|
fn TurtleMode::is_full_syntax(self : TurtleMode) -> Bool {
  self is (Turtle | TriG)
}

///|
fn rdf_first() -> Iri {
  { value: "http://www.w3.org/1999/02/22-rdf-syntax-ns#first", }
}

///|
fn rdf_rest() -> Iri {
  { value: "http://www.w3.org/1999/02/22-rdf-syntax-ns#rest", }
}

///|
fn rdf_nil() -> Iri {
  { value: "http://www.w3.org/1999/02/22-rdf-syntax-ns#nil", }
}

///|
fn xsd_decimal() -> Iri {
  { value: "http://www.w3.org/2001/XMLSchema#decimal", }
}

///|
fn xsd_double() -> Iri {
  { value: "http://www.w3.org/2001/XMLSchema#double", }
}

///|
/// Parser state of one call. The state stays inside `parse_turtle_family`.
priv struct TurtleParser {
  lexer : TurtleLexer
  mode : TurtleMode
  default_graph : GraphName
  prefixes : Map[String, Iri]
  /// Blank node of each document label. The scope is the document, so the
  /// same label in two TriG graph blocks is the same node.
  labels : Map[String, BlankNodeId]
  /// Labels that the document can use. Fresh labels are not in this set.
  reserved : Set[String]
  quads : Array[Quad]
  mut current : TurtleLexeme
  mut last_line : Int32
  mut base : Iri?
  mut fresh_count : Int32
  /// The number of `[ ]` and `( )` that are open now.
  mut depth : Int32
}

///|
/// Finds each text that can be a document blank node label: the ASCII
/// label characters after `_:`, without trailing dots.
fn find_document_labels(chars : Array[Char]) -> Set[String] {
  let found : Set[String] = Set([])
  let mut i = 0
  while i + 1 < chars.length() {
    if chars[i] == '_' && chars[i + 1] == ':' {
      let buf = StringBuilder()
      let mut j = i + 2
      while j < chars.length() &&
            (
              is_ascii_letter(chars[j]) ||
              is_ascii_digit(chars[j]) ||
              chars[j] == '_' ||
              chars[j] == '-' ||
              chars[j] == '.'
            ) {
        buf.write_char(chars[j])
        j += 1
      }
      let mut label = buf.to_string()
      while label.has_suffix(".") {
        label = label[:label.length() - 1].to_owned()
      }
      found.insert(label)
      i = j
    } else {
      i += 1
    }
  }
  found
}

///|
fn TurtleParser::TurtleParser(
  text : String,
  mode : TurtleMode,
  default_graph : GraphName,
  base : Iri?,
) -> TurtleParser raise TurtleParseError {
  let lexer = TurtleLexer(text, line_ends=!mode.is_full_syntax())
  let reserved = find_document_labels(lexer.chars)
  let current = lexer.next()
  {
    lexer,
    mode,
    default_graph,
    prefixes: {},
    labels: {},
    reserved,
    quads: [],
    current,
    last_line: current.line,
    base,
    fresh_count: 0,
    depth: 0,
  }
}

///|
fn TurtleParser::advance(self : TurtleParser) -> Unit raise TurtleParseError {
  self.last_line = self.current.line
  self.current = self.lexer.next()
}

///|
/// The error for the current token when the grammar needs `expected`.
fn TurtleParser::unexpected(
  self : TurtleParser,
  expected : String,
) -> TurtleParseError {
  match self.current.token {
    End => UnexpectedEnd(line=self.last_line, expected~)
    token =>
      UnexpectedToken(line=self.current.line, found=token.describe(), expected~)
  }
}

///|
fn TurtleParser::expect(
  self : TurtleParser,
  token : TurtleToken,
) -> Unit raise TurtleParseError {
  if self.current.token != token {
    raise self.unexpected(token.describe())
  }
  self.advance()
}

///|
fn TurtleParser::emit(
  self : TurtleParser,
  graph : GraphName,
  subject : Subject,
  predicate : Iri,
  object : ObjectTerm,
) -> Unit {
  self.quads.push(Quad(graph~, subject~, predicate~, object~))
}

///|
/// A new blank node with a label that the document does not use.
fn TurtleParser::fresh_blank(self : TurtleParser) -> BlankNodeId {
  let mut label = "gen\{self.fresh_count}"
  while self.reserved.contains(label) {
    self.fresh_count += 1
    label = "gen\{self.fresh_count}"
  }
  self.fresh_count += 1
  { label, }
}

///|
/// The blank node of a document label. A label that `BlankNodeId` does not
/// accept (for example a label with non-ASCII letters) gets a fresh node.
fn TurtleParser::document_blank(
  self : TurtleParser,
  label : String,
) -> BlankNodeId {
  match self.labels.get(label) {
    Some(id) => id
    None => {
      let id = BlankNodeId(label) catch { _ => self.fresh_blank() }
      self.labels[label] = id
      id
    }
  }
}

///|
/// The IRI of an IRIREF. A relative reference is resolved against the base.
/// N-Triples and N-Quads allow only absolute IRIs.
fn TurtleParser::resolve(
  self : TurtleParser,
  reference : String,
  line : Int32,
) -> Iri raise TurtleParseError {
  if is_absolute_iri(reference) {
    return Iri(reference) catch {
      _ => raise InvalidTerm(line~, detail="invalid IRI <\{reference}>")
    }
  }
  if !self.mode.is_full_syntax() {
    raise InvalidTerm(
      line~,
      detail="relative IRI <\{reference}> is not allowed in this format",
    )
  }
  guard self.base is Some(base) else { raise NoBase(line~, reference~) }
  resolve_iri(base, reference) catch {
    InvalidIri(input~, rule~) =>
      raise InvalidTerm(
        line~,
        detail="<\{reference}> gives the invalid IRI <\{input}> against the base (rule \{@debug.to_string(rule)})",
      )
  }
}

///|
fn TurtleParser::expand(
  self : TurtleParser,
  prefix : String,
  local_name : String,
  line : Int32,
) -> Iri raise TurtleParseError {
  guard self.prefixes.get(prefix) is Some(ns_iri) else {
    raise UndeclaredPrefix(line~, prefix~)
  }
  let full = ns_iri.as_str() + local_name
  Iri(full) catch {
    _ => raise InvalidTerm(line~, detail="invalid expanded IRI \{full}")
  }
}

///|
/// Reads an `iri` when the current token is one. Gives `None` and reads
/// nothing otherwise.
fn TurtleParser::take_iri(self : TurtleParser) -> Iri? raise TurtleParseError {
  let line = self.current.line
  let full = self.mode.is_full_syntax()
  let iri = match self.current.token {
    IriRef(reference) => self.resolve(reference, line)
    PnameNs(prefix) if full => self.expand(prefix, "", line)
    PnameLn(prefix, local_name) if full => self.expand(prefix, local_name, line)
    _ => return None
  }
  self.advance()
  Some(iri)
}

///|
fn TurtleParser::starts_verb(self : TurtleParser) -> Bool {
  match self.current.token {
    IriRef(_) | PnameNs(_) | PnameLn(_, _) => true
    Word("a") => self.mode.is_full_syntax()
    _ => false
  }
}

///|
/// verb ::= predicate | 'a'
fn TurtleParser::verb(self : TurtleParser) -> Iri raise TurtleParseError {
  if self.current.token is Word("a") && self.mode.is_full_syntax() {
    self.advance()
    return Iri::rdf_type()
  }
  guard self.take_iri() is Some(iri) else {
    raise self.unexpected("a predicate")
  }
  iri
}

///|
/// The optional language tag or datatype after a string.
fn TurtleParser::literal_after_string(
  self : TurtleParser,
  value : String,
) -> Literal raise TurtleParseError {
  let line = self.current.line
  match self.current.token {
    AtWord(tag) => {
      let lang = LangTag(tag) catch {
        _ => raise InvalidTerm(line~, detail="invalid language tag @\{tag}")
      }
      self.advance()
      LangString(value~, lang~)
    }
    DoubleCaret => {
      self.advance()
      guard self.take_iri() is Some(datatype) else {
        raise self.unexpected("a datatype IRI")
      }
      if datatype == Iri::xsd_string() {
        Plain(value)
      } else {
        Typed(value~, datatype~)
      }
    }
    _ => Plain(value)
  }
}

///|
/// subject ::= iri | BlankNode | collection
fn TurtleParser::subject(
  self : TurtleParser,
  graph : GraphName,
) -> Subject raise TurtleParseError {
  match self.current.token {
    BlankLabel(label) => {
      self.advance()
      BlankSubject(self.document_blank(label))
    }
    OpenParen if self.mode.is_full_syntax() =>
      match self.collection(graph) {
        Some(head) => BlankSubject(head)
        None => IriSubject(rdf_nil())
      }
    _ =>
      match self.take_iri() {
        Some(iri) => IriSubject(iri)
        None => raise self.unexpected("a subject")
      }
  }
}

///|
/// object ::= iri | BlankNode | collection | blankNodePropertyList | literal
fn TurtleParser::object(
  self : TurtleParser,
  graph : GraphName,
) -> ObjectTerm raise TurtleParseError {
  let full = self.mode.is_full_syntax()
  match self.current.token {
    BlankLabel(label) => {
      self.advance()
      BlankObject(self.document_blank(label))
    }
    OpenBracket if full => {
      self.advance()
      BlankObject(self.bracket_node(graph).0)
    }
    OpenParen if full =>
      match self.collection(graph) {
        Some(head) => BlankObject(head)
        None => IriObject(rdf_nil())
      }
    StringLit(value, form) if full || form == ShortDouble => {
      self.advance()
      LiteralObject(self.literal_after_string(value))
    }
    IntegerLit(text) if full => {
      self.advance()
      LiteralObject(Typed(value=text, datatype=Iri::xsd_integer()))
    }
    DecimalLit(text) if full => {
      self.advance()
      LiteralObject(Typed(value=text, datatype=xsd_decimal()))
    }
    DoubleLit(text) if full => {
      self.advance()
      LiteralObject(Typed(value=text, datatype=xsd_double()))
    }
    Word("true" | "false" as text) if full => {
      self.advance()
      LiteralObject(Typed(value=text, datatype=Iri::xsd_boolean()))
    }
    _ =>
      match self.take_iri() {
        Some(iri) => IriObject(iri)
        None => raise self.unexpected("an object")
      }
  }
}

///|
/// Records that one more `[ ]` or `( )` is open. Nesting deeper than
/// `max_nesting_depth` gives `TooDeep` with the line of the token.
fn TurtleParser::enter(
  self : TurtleParser,
  line : Int32,
) -> Unit raise TurtleParseError {
  if self.depth >= max_nesting_depth {
    raise TooDeep(line~, limit=max_nesting_depth)
  }
  self.depth += 1
}

///|
/// The rest of `[ ... ]` after `[`. Gives the node and `true` when the
/// brackets are empty (ANON).
fn TurtleParser::bracket_node(
  self : TurtleParser,
  graph : GraphName,
) -> (BlankNodeId, Bool) raise TurtleParseError {
  self.enter(self.last_line)
  let node = self.fresh_blank()
  if self.current.token is CloseBracket {
    self.advance()
    self.depth -= 1
    return (node, true)
  }
  self.predicate_object_list(BlankSubject(node), graph)
  self.expect(CloseBracket)
  self.depth -= 1
  (node, false)
}

///|
/// collection ::= '(' object* ')'. Gives the first cell, or `None` for the
/// empty list `rdf:nil`.
fn TurtleParser::collection(
  self : TurtleParser,
  graph : GraphName,
) -> BlankNodeId? raise TurtleParseError {
  self.enter(self.current.line)
  self.expect(OpenParen)
  let items : Array[ObjectTerm] = []
  while !(self.current.token is CloseParen) {
    items.push(self.object(graph))
  }
  self.advance()
  self.depth -= 1
  let cells = items.map(_ => self.fresh_blank())
  for i, item in items {
    let cell = BlankSubject(cells[i])
    self.emit(graph, cell, rdf_first(), item)
    let rest = if i + 1 < cells.length() {
      BlankObject(cells[i + 1])
    } else {
      IriObject(rdf_nil())
    }
    self.emit(graph, cell, rdf_rest(), rest)
  }
  cells.get(0)
}

///|
/// objectList ::= object (',' object)*
fn TurtleParser::object_list(
  self : TurtleParser,
  subject : Subject,
  predicate : Iri,
  graph : GraphName,
) -> Unit raise TurtleParseError {
  self.emit(graph, subject, predicate, self.object(graph))
  while self.current.token is Comma {
    self.advance()
    self.emit(graph, subject, predicate, self.object(graph))
  }
}

///|
/// predicateObjectList ::= verb objectList (';' (verb objectList)?)*
fn TurtleParser::predicate_object_list(
  self : TurtleParser,
  subject : Subject,
  graph : GraphName,
) -> Unit raise TurtleParseError {
  self.object_list(subject, self.verb(), graph)
  while self.current.token is Semicolon {
    self.advance()
    if self.starts_verb() {
      self.object_list(subject, self.verb(), graph)
    }
  }
}

///|
/// triples ::= subject predicateObjectList
///           | blankNodePropertyList predicateObjectList?
fn TurtleParser::triples(
  self : TurtleParser,
  graph : GraphName,
) -> Unit raise TurtleParseError {
  if self.current.token is OpenBracket {
    self.advance()
    let (node, anon) = self.bracket_node(graph)
    if anon || self.starts_verb() {
      self.predicate_object_list(BlankSubject(node), graph)
    }
  } else {
    let subject = self.subject(graph)
    self.predicate_object_list(subject, graph)
  }
}

///|
/// Reads a directive when the current token starts one, and gives `true`.
/// prefixID, base, sparqlPrefix and sparqlBase.
fn TurtleParser::directive(self : TurtleParser) -> Bool raise TurtleParseError {
  let (is_prefix, needs_dot) = match self.current.token {
    AtWord("prefix") => (true, true)
    AtWord("base") => (false, true)
    AtWord(_) => raise self.unexpected("'@prefix' or '@base'")
    Word(word) if ascii_lower(word) == "prefix" => (true, false)
    Word(word) if ascii_lower(word) == "base" => (false, false)
    _ => return false
  }
  self.advance()
  let prefix = if is_prefix {
    guard self.current.token is PnameNs(name) else {
      raise self.unexpected("a prefix name with ':'")
    }
    self.advance()
    Some(name)
  } else {
    None
  }
  let line = self.current.line
  guard self.current.token is IriRef(reference) else {
    raise self.unexpected("an IRI")
  }
  let iri = self.resolve(reference, line)
  self.advance()
  match prefix {
    Some(name) => self.prefixes[name] = iri
    None => self.base = Some(iri)
  }
  if needs_dot {
    self.expect(Dot)
  }
  true
}

///|
/// labelOrSubject of a GRAPH block: iri | BlankNode
fn TurtleParser::graph_label(
  self : TurtleParser,
) -> GraphName raise TurtleParseError {
  match self.current.token {
    BlankLabel(label) => {
      self.advance()
      BlankGraph(self.document_blank(label))
    }
    OpenBracket => {
      self.advance()
      self.expect(CloseBracket)
      BlankGraph(self.fresh_blank())
    }
    _ =>
      match self.take_iri() {
        Some(iri) => NamedGraph(iri)
        None => raise self.unexpected("a graph name")
      }
  }
}

///|
/// wrappedGraph ::= '{' triplesBlock? '}'
/// triplesBlock ::= triples ('.' triplesBlock?)?
fn TurtleParser::wrapped_graph(
  self : TurtleParser,
  graph : GraphName,
) -> Unit raise TurtleParseError {
  self.expect(OpenBrace)
  while !(self.current.token is CloseBrace) {
    self.triples(graph)
    if self.current.token is Dot {
      self.advance()
    } else {
      break
    }
  }
  self.expect(CloseBrace)
}

///|
/// Predicate-object list and '.' after a subject at the top level.
fn TurtleParser::finish_triples(
  self : TurtleParser,
  subject : Subject,
) -> Unit raise TurtleParseError {
  self.predicate_object_list(subject, self.default_graph)
  self.expect(Dot)
}

///|
/// block ::= triplesOrGraph | wrappedGraph | triples2
///         | "GRAPH" labelOrSubject wrappedGraph
fn TurtleParser::trig_block(self : TurtleParser) -> Unit raise TurtleParseError {
  let default_graph = self.default_graph
  match self.current.token {
    OpenBrace => self.wrapped_graph(default_graph)
    Word(word) if ascii_lower(word) == "graph" => {
      self.advance()
      let graph = self.graph_label()
      self.wrapped_graph(graph)
    }
    OpenBracket => {
      self.advance()
      let (node, anon) = self.bracket_node(default_graph)
      if anon && self.current.token is OpenBrace {
        self.wrapped_graph(BlankGraph(node))
      } else if anon || self.starts_verb() {
        self.finish_triples(BlankSubject(node))
      } else {
        self.expect(Dot)
      }
    }
    OpenParen => {
      let subject = self.subject(default_graph)
      self.finish_triples(subject)
    }
    BlankLabel(label) => {
      self.advance()
      let node = self.document_blank(label)
      if self.current.token is OpenBrace {
        self.wrapped_graph(BlankGraph(node))
      } else {
        self.finish_triples(BlankSubject(node))
      }
    }
    _ => {
      guard self.take_iri() is Some(iri) else {
        raise self.unexpected("triples or a graph block")
      }
      if self.current.token is OpenBrace {
        self.wrapped_graph(NamedGraph(iri))
      } else {
        self.finish_triples(IriSubject(iri))
      }
    }
  }
}

///|
/// statement ::= subject predicate object graphLabel? '.'
/// The graph label is only for N-Quads.
fn TurtleParser::line_statement(
  self : TurtleParser,
) -> Unit raise TurtleParseError {
  let subject = self.subject(self.default_graph)
  let predicate = self.verb()
  let object = self.object(self.default_graph)
  let line = self.current.line
  let graph = match (self.mode, self.current.token) {
    (NQuads, IriRef(reference)) => {
      let iri = self.resolve(reference, line)
      self.advance()
      NamedGraph(iri)
    }
    (NQuads, BlankLabel(label)) => {
      self.advance()
      BlankGraph(self.document_blank(label))
    }
    _ => self.default_graph
  }
  self.expect(Dot)
  self.emit(graph, subject, predicate, object)
}

///|
/// ntriplesDoc ::= triple? (EOL triple)* EOL?
/// nquadsDoc ::= statement? (EOL statement)* EOL?
fn TurtleParser::line_document(
  self : TurtleParser,
) -> Unit raise TurtleParseError {
  while true {
    while self.current.token is LineEnd {
      self.advance()
    }
    if self.current.token is End {
      break
    }
    self.line_statement()
    if !(self.current.token is (LineEnd | End)) {
      raise self.unexpected("a line end after '.'")
    }
  }
}

///|
/// Parses a Turtle, TriG, N-Triples or N-Quads document. Triples outside a
/// graph block, and N-Quads statements with no graph label, go into `graph`.
/// `base` resolves relative IRIs until the document sets its own base.
fn parse_turtle_family(
  text : String,
  mode : TurtleMode,
  graph : GraphName,
  base : Iri?,
) -> Dataset raise TurtleParseError {
  Dataset(run_turtle_family(text, mode, graph, base).quads)
}

///|
/// Reads a whole document and gives the parser with its final state: the
/// quads, and the prefix declarations in the order of their first declaration
/// (`Map` keeps the order of insertion, and a new value keeps the place of its
/// key).
fn run_turtle_family(
  text : String,
  mode : TurtleMode,
  graph : GraphName,
  base : Iri?,
) -> TurtleParser raise TurtleParseError {
  let parser = TurtleParser(text, mode, graph, base)
  match mode {
    Turtle =>
      while !(parser.current.token is End) {
        if !parser.directive() {
          parser.triples(graph)
          parser.expect(Dot)
        }
      }
    TriG =>
      while !(parser.current.token is End) {
        if !parser.directive() {
          parser.trig_block()
        }
      }
    NTriples | NQuads => parser.line_document()
  }
  parser
}
