// Pure MoonBit Turtle 1.1 serializer and parser.

///|
/// Typed parse error for Turtle documents with 1-based line number.
#derive(Eq, Debug)
pub suberror TurtleParseError {
  UnexpectedEnd(line~ : Int32, expected~ : String)
  UnexpectedToken(line~ : Int32, found~ : String, expected~ : String)
  UndeclaredPrefix(line~ : Int32, prefix~ : String)
  InvalidTerm(line~ : Int32, detail~ : String)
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
  if local_part.is_empty() {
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
priv struct TurtleLexer {
  chars : Array[Char]
  mut pos : Int32
  mut line : Int32
}

///|
fn TurtleLexer::new(input : String) -> TurtleLexer {
  let chars : Array[Char] = []
  for ch in input {
    chars.push(ch)
  }
  { chars, pos: 0, line: 1, }
}

///|
fn TurtleLexer::peek(self : TurtleLexer) -> Char? {
  if self.pos < self.chars.length() {
    Some(self.chars[self.pos])
  } else {
    None
  }
}

///|
fn TurtleLexer::peek_at(self : TurtleLexer, offset : Int32) -> Char? {
  let idx = self.pos + offset
  if idx >= 0 && idx < self.chars.length() {
    Some(self.chars[idx])
  } else {
    None
  }
}

///|
fn TurtleLexer::advance(self : TurtleLexer) -> Char? {
  if self.pos < self.chars.length() {
    let ch = self.chars[self.pos]
    self.pos += 1
    if ch == '\n' {
      self.line += 1
    }
    Some(ch)
  } else {
    None
  }
}

///|
fn TurtleLexer::skip_ws_and_comments(self : TurtleLexer) -> Unit {
  while self.pos < self.chars.length() {
    let ch = self.chars[self.pos]
    if ch == ' ' || ch == '\t' || ch == '\r' || ch == '\n' {
      ignore(self.advance())
    } else if ch == '#' {
      while self.pos < self.chars.length() && self.chars[self.pos] != '\n' {
        ignore(self.advance())
      }
    } else {
      break
    }
  }
}

///|
fn TurtleLexer::read_iri_ref(self : TurtleLexer) -> Iri raise TurtleParseError {
  let start_line = self.line
  guard self.advance() == Some('<') else {
    raise UnexpectedToken(line=start_line, found="?", expected="'<'")
  }
  let buf = StringBuilder()
  while self.pos < self.chars.length() {
    match self.advance() {
      Some('>') => {
        let raw = buf.to_string()
        return Iri(raw) catch {
          _ => raise InvalidTerm(line=start_line, detail="Invalid IRI <\{raw}>")
        }
      }
      Some('\n') =>
        raise UnexpectedEnd(line=start_line, expected="closing '>' for IRI")
      Some(ch) => buf.write_char(ch)
      None => break
    }
  }
  raise UnexpectedEnd(line=start_line, expected="closing '>' for IRI")
}

///|
fn TurtleLexer::read_string_literal(
  self : TurtleLexer,
) -> String raise TurtleParseError {
  let start_line = self.line
  let is_triple = self.peek_at(0) == Some('"') &&
    self.peek_at(1) == Some('"') &&
    self.peek_at(2) == Some('"')
  if is_triple {
    ignore(self.advance())
    ignore(self.advance())
    ignore(self.advance())
  } else {
    guard self.advance() == Some('"') else {
      raise UnexpectedToken(line=start_line, found="?", expected="\"\"\"")
    }
  }
  let buf = StringBuilder()
  while self.pos < self.chars.length() {
    if is_triple &&
      self.peek_at(0) == Some('"') &&
      self.peek_at(1) == Some('"') &&
      self.peek_at(2) == Some('"') {
      ignore(self.advance())
      ignore(self.advance())
      ignore(self.advance())
      return buf.to_string()
    }
    match self.advance() {
      Some('"') if !is_triple => return buf.to_string()
      Some('\\') =>
        match self.advance() {
          Some('n') => buf.write_char('\n')
          Some('r') => buf.write_char('\r')
          Some('t') => buf.write_char('\t')
          Some('b') => buf.write_char('\u{08}')
          Some('f') => buf.write_char('\u{0C}')
          Some('"') => buf.write_char('"')
          Some('\'') => buf.write_char('\'')
          Some('\\') => buf.write_char('\\')
          Some('u') => buf.write_char(self.read_unicode_escape(4, start_line))
          Some('U') => buf.write_char(self.read_unicode_escape(8, start_line))
          Some(other) =>
            raise InvalidTerm(
              line=start_line,
              detail="unsupported Turtle string escape: \\\{other}",
            )
          None =>
            raise UnexpectedEnd(line=start_line, expected="escape character")
        }
      Some('\n') if !is_triple =>
        raise UnexpectedEnd(line=start_line, expected="closing quote")
      Some(ch) => buf.write_char(ch)
      None => break
    }
  }
  raise UnexpectedEnd(line=start_line, expected="closing quote")
}

///|
fn TurtleLexer::read_unicode_escape(
  self : TurtleLexer,
  digits : Int32,
  line : Int32,
) -> Char raise TurtleParseError {
  let mut code = 0
  for _ in 0..<digits {
    match self.advance() {
      Some(ch) => {
        let nibble = if ch >= '0' && ch <= '9' {
          ch.to_int() - '0'.to_int()
        } else if ch >= 'a' && ch <= 'f' {
          10 + (ch.to_int() - 'a'.to_int())
        } else if ch >= 'A' && ch <= 'F' {
          10 + (ch.to_int() - 'A'.to_int())
        } else {
          raise InvalidTerm(
            line~,
            detail="invalid hex digit '\{ch}' in Turtle Unicode escape",
          )
        }
        code = (code << 4) | nibble
      }
      None =>
        raise UnexpectedEnd(line~, expected="\{digits} hex digits in escape")
    }
  }
  if code < 0 || code > 0x10FFFF || (code >= 0xD800 && code <= 0xDFFF) {
    raise InvalidTerm(
      line~,
      detail="invalid Unicode scalar value U+\{code} in Turtle escape",
    )
  }
  match code.to_char() {
    Some(ch) => ch
    None =>
      raise InvalidTerm(
        line~,
        detail="invalid Unicode scalar value U+\{code} in Turtle escape",
      )
  }
}

///|
fn is_bare_delim(ch : Char) -> Bool {
  ch == ' ' ||
  ch == '\t' ||
  ch == '\r' ||
  ch == '\n' ||
  ch == ';' ||
  ch == ',' ||
  ch == '.' ||
  ch == '#' ||
  ch == '<' ||
  ch == '>' ||
  ch == '"' ||
  ch == '^'
}

///|
fn TurtleLexer::read_bare_token(self : TurtleLexer) -> String {
  let buf = StringBuilder()
  while self.pos < self.chars.length() {
    let ch = self.chars[self.pos]
    if is_bare_delim(ch) {
      break
    }
    buf.write_char(ch)
    ignore(self.advance())
  }
  buf.to_string()
}

///|
fn resolve_prefixed_name(
  token : String,
  prefixes : Map[String, Iri],
  line : Int32,
) -> Iri raise TurtleParseError {
  guard token.find(":") is Some(colon) else {
    raise UnexpectedToken(line~, found=token, expected="prefixed name or IRI")
  }
  let prefix = token[:colon].to_owned()
  let local_part = token[colon + 1:].to_owned()
  guard prefixes.get(prefix) is Some(ns) else {
    raise UndeclaredPrefix(line~, prefix~)
  }
  let full = ns.as_str() + local_part
  Iri(full) catch {
    _ => raise InvalidTerm(line~, detail="Invalid expanded IRI \{full}")
  }
}

///|
fn parse_iri_or_qname(
  lex : TurtleLexer,
  prefixes : Map[String, Iri],
) -> Iri raise TurtleParseError {
  lex.skip_ws_and_comments()
  let line = lex.line
  match lex.peek() {
    Some('<') => lex.read_iri_ref()
    Some(_) => {
      let tok = lex.read_bare_token()
      if tok.is_empty() {
        raise UnexpectedToken(line~, found="", expected="IRI or prefixed name")
      }
      resolve_prefixed_name(tok, prefixes, line)
    }
    None => raise UnexpectedEnd(line~, expected="IRI or prefixed name")
  }
}

///|
fn parse_subject(
  lex : TurtleLexer,
  prefixes : Map[String, Iri],
) -> Subject raise TurtleParseError {
  lex.skip_ws_and_comments()
  let line = lex.line
  match lex.peek() {
    Some('<') => IriSubject(lex.read_iri_ref())
    Some(_) => {
      let tok = lex.read_bare_token()
      if tok.has_prefix("_:") {
        let label = tok[2:].to_owned()
        let bnode = BlankNodeId(label) catch {
          _ => raise InvalidTerm(line~, detail="Invalid blank node \{tok}")
        }
        BlankSubject(bnode)
      } else {
        IriSubject(resolve_prefixed_name(tok, prefixes, line))
      }
    }
    None => raise UnexpectedEnd(line~, expected="subject")
  }
}

///|
fn parse_predicate(
  lex : TurtleLexer,
  prefixes : Map[String, Iri],
) -> Iri raise TurtleParseError {
  lex.skip_ws_and_comments()
  let line = lex.line
  match lex.peek() {
    Some('<') => lex.read_iri_ref()
    Some(_) => {
      let tok = lex.read_bare_token()
      if tok == "a" {
        Iri::rdf_type()
      } else {
        resolve_prefixed_name(tok, prefixes, line)
      }
    }
    None => raise UnexpectedEnd(line~, expected="predicate")
  }
}

///|
fn is_signed_digits(tok : String) -> Bool {
  if tok.is_empty() {
    return false
  }
  let mut idx = 0
  let mut digits = 0
  for ch in tok {
    if idx == 0 && (ch == '-' || ch == '+') {
      idx += 1
      continue
    }
    if ch < '0' || ch > '9' {
      return false
    }
    digits += 1
    idx += 1
  }
  digits > 0
}

///|
fn parse_object(
  lex : TurtleLexer,
  prefixes : Map[String, Iri],
) -> ObjectTerm raise TurtleParseError {
  lex.skip_ws_and_comments()
  let line = lex.line
  match lex.peek() {
    Some('<') => IriObject(lex.read_iri_ref())
    Some('"') => {
      let value = lex.read_string_literal()
      match lex.peek() {
        Some('@') => {
          ignore(lex.advance())
          let raw_lang = lex.read_bare_token()
          let lang = LangTag(raw_lang) catch {
            _ =>
              raise InvalidTerm(
                line~,
                detail="Invalid language tag @\{raw_lang}",
              )
          }
          LiteralObject(LangString(value~, lang~))
        }
        Some('^') if lex.peek_at(1) == Some('^') => {
          ignore(lex.advance())
          ignore(lex.advance())
          let datatype = parse_iri_or_qname(lex, prefixes)
          if datatype == Iri::xsd_string() {
            LiteralObject(Plain(value))
          } else {
            LiteralObject(Typed(value~, datatype~))
          }
        }
        _ => LiteralObject(Plain(value))
      }
    }
    Some(_) => {
      let tok = lex.read_bare_token()
      if tok == "true" || tok == "false" {
        LiteralObject(Typed(value=tok, datatype=Iri::xsd_boolean()))
      } else if is_signed_digits(tok) {
        LiteralObject(Typed(value=tok, datatype=Iri::xsd_integer()))
      } else if tok.has_prefix("_:") {
        let label = tok[2:].to_owned()
        let bnode = BlankNodeId(label) catch {
          _ => raise InvalidTerm(line~, detail="Invalid blank node \{tok}")
        }
        BlankObject(bnode)
      } else {
        IriObject(resolve_prefixed_name(tok, prefixes, line))
      }
    }
    None => raise UnexpectedEnd(line~, expected="object")
  }
}

///|
/// Parses a Turtle 1.1 document into an immutable `Dataset` in `graph`.
pub fn parse_turtle(
  input : String,
  graph~ : GraphName = DefaultGraph,
) -> Dataset raise TurtleParseError {
  let lex = TurtleLexer::new(input)
  let prefixes : Map[String, Iri] = Map([])
  let quads : Array[Quad] = []
  while true {
    lex.skip_ws_and_comments()
    guard lex.peek() is Some(_) else { break }
    let line = lex.line
    // Check @prefix or SPARQL-style PREFIX directive.
    if lex.peek() == Some('@') {
      let directive = lex.read_bare_token()
      if directive == "@prefix" {
        lex.skip_ws_and_comments()
        let p_tok = lex.read_bare_token()
        guard p_tok.has_suffix(":") else {
          raise UnexpectedToken(
            line~,
            found=p_tok,
            expected="prefix ending with ':'",
          )
        }
        let prefix = p_tok[:p_tok.length() - 1].to_owned()
        lex.skip_ws_and_comments()
        let ns = lex.read_iri_ref()
        lex.skip_ws_and_comments()
        guard lex.advance() == Some('.') else {
          raise UnexpectedToken(
            line=lex.line,
            found="?",
            expected="'.' after @prefix",
          )
        }
        prefixes[prefix] = ns
        continue
      } else {
        raise UnexpectedToken(
          line~,
          found=directive,
          expected="'@prefix' or triple subject",
        )
      }
    }
    // Check SPARQL-style PREFIX (case-insensitive) by peeking word.
    let saved_pos = lex.pos
    let saved_line = lex.line
    if lex.peek() != Some('<') {
      let word = lex.read_bare_token()
      if word == "PREFIX" || word == "prefix" {
        lex.skip_ws_and_comments()
        let p_tok = lex.read_bare_token()
        guard p_tok.has_suffix(":") else {
          raise UnexpectedToken(
            line=saved_line,
            found=p_tok,
            expected="prefix ending with ':'",
          )
        }
        let prefix = p_tok[:p_tok.length() - 1].to_owned()
        lex.skip_ws_and_comments()
        let ns = lex.read_iri_ref()
        prefixes[prefix] = ns
        continue
      }
      lex.pos = saved_pos
      lex.line = saved_line
    }
    let subject = parse_subject(lex, prefixes)
    while true {
      let predicate = parse_predicate(lex, prefixes)
      while true {
        let object = parse_object(lex, prefixes)
        quads.push(Quad(graph~, subject~, predicate~, object~))
        lex.skip_ws_and_comments()
        if lex.peek() == Some(',') {
          ignore(lex.advance())
          continue
        }
        break
      }
      lex.skip_ws_and_comments()
      if lex.peek() == Some(';') {
        ignore(lex.advance())
        lex.skip_ws_and_comments()
        if lex.peek() == Some('.') {
          ignore(lex.advance())
          break
        }
        continue
      }
      guard lex.advance() == Some('.') else {
        raise UnexpectedToken(
          line=lex.line,
          found="?",
          expected="';', ',', or '.'",
        )
      }
      break
    }
  }
  Dataset(quads)
}
