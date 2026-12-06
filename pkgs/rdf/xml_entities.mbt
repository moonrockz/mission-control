// Expansion of simple internal entities before the XML parser reads an
// RDF/XML document (design RDF-4).
//
// OWL tools write RDF/XML with an internal DTD subset that declares one
// entity for each namespace, and use `&name;` in each IRI. The XML parser
// has a budget of 262,144 characters for all entity expansions in one
// document, to stop entity expansion attacks. A large ontology file (for
// example FIBO `MarketsIndividuals.rdf`, 40,649 references) uses more than
// this budget. A simple entity has a replacement text with no markup and no
// references, so its expansion cannot grow by recursion. This file expands
// the references to simple entities before the parser reads the document,
// with its own limit for the growth of the text.

///|
/// The maximum number of UTF-16 code units that the expansion of simple
/// entities can add to one document. When the expansion adds more, the
/// reader gives the document to the XML parser without changes, and the
/// budget of the XML parser applies.
const MAX_ENTITY_GROWTH : Int32 = 16_777_216

///|
fn code_at(text : String, offset : Int32) -> Int32 {
  text[offset].to_int()
}

///|
fn starts_at(text : String, offset : Int32, prefix : String) -> Bool {
  text[offset:].has_prefix(prefix)
}

///|
/// The offset just after the first `marker` at or after `from`, or `None`
/// when the text has no `marker` there.
fn after_marker(text : String, from : Int32, marker : String) -> Int32? {
  match text[from:].find(marker) {
    Some(at) => Some(from + at + marker.length())
    None => None
  }
}

///|
fn is_xml_space(code : Int32) -> Bool {
  code == 0x20 || code == 0x09 || code == 0x0A || code == 0x0D
}

///|
fn skip_xml_space(text : String, from : Int32) -> Int32 {
  let mut offset = from
  while offset < text.length() && is_xml_space(code_at(text, offset)) {
    offset += 1
  }
  offset
}

///|
/// Returns `true` for a code unit that can be part of an entity name in a
/// reference. Code units above U+007F are accepted, because XML names can
/// have letters of all scripts.
fn is_entity_name_code(code : Int32) -> Bool {
  (code >= 'a'.to_int() && code <= 'z'.to_int()) ||
  (code >= 'A'.to_int() && code <= 'Z'.to_int()) ||
  (code >= '0'.to_int() && code <= '9'.to_int()) ||
  code == '.'.to_int() ||
  code == '-'.to_int() ||
  code == '_'.to_int() ||
  code == ':'.to_int() ||
  code > 0x7F
}

///|
/// Returns `true` for a replacement text that is simple: it has no markup,
/// no references, no quotes and no line ends. Its expansion gives the same
/// characters in element content and in attribute values, and does not
/// change the line numbers.
fn is_simple_replacement(value : String) -> Bool {
  !value
  .iter()
  .any(ch => {
    ch == '&' ||
    ch == '%' ||
    ch == '<' ||
    ch == '>' ||
    ch == '"' ||
    ch == '\'' ||
    ch == '\r' ||
    ch == '\n'
  })
}

///|
/// The offset of `<!DOCTYPE` in the prolog of `text`, or `None` when the
/// prolog has no document type declaration.
fn doctype_offset(text : String) -> Int32? {
  let mut offset = if text.length() > 0 && code_at(text, 0) == 0xFEFF {
    1
  } else {
    0
  }
  for ;; {
    offset = skip_xml_space(text, offset)
    if starts_at(text, offset, "<!DOCTYPE") {
      return Some(offset)
    }
    let next = if starts_at(text, offset, "<?") {
      after_marker(text, offset + 2, "?>")
    } else if starts_at(text, offset, "<!--") {
      after_marker(text, offset + 4, "-->")
    } else {
      None
    }
    match next {
      Some(after) => offset = after
      None => return None
    }
  }
}

///|
/// The offset just after the `>` that ends a markup declaration, with
/// quoted literals skipped, or `None` when the declaration has no end.
fn declaration_end(text : String, from : Int32) -> Int32? {
  let mut offset = from
  while offset < text.length() {
    let code = code_at(text, offset)
    if code == '"'.to_int() || code == '\''.to_int() {
      let quote = if code == '"'.to_int() { "\"" } else { "'" }
      match after_marker(text, offset + 1, quote) {
        Some(after) => offset = after
        None => return None
      }
    } else if code == '>'.to_int() {
      return Some(offset + 1)
    } else {
      offset += 1
    }
  }
  None
}

///|
/// The simple entities that the internal DTD subset declares, and the
/// offset just after the document type declaration.
priv struct SimpleEntities {
  /// Each declared general entity, with its replacement text when the text
  /// is simple. The first declaration of a name binds it (XML 1.0 4.2).
  declared : Map[String, String?]
  body_start : Int32
}

///|
/// Reads one general entity declaration that starts after `<!ENTITY` at
/// `from`. Returns the offset after the declaration, or `None` for a
/// declaration that this file does not expand: a parameter entity or an
/// external entity.
fn read_entity_declaration(
  text : String,
  from : Int32,
  declared : Map[String, String?],
) -> Int32? {
  let mut offset = skip_xml_space(text, from)
  guard offset > from && offset < text.length() else { return None }
  guard code_at(text, offset) != '%'.to_int() else { return None }
  let name_start = offset
  while offset < text.length() && !is_xml_space(code_at(text, offset)) {
    offset += 1
  }
  let name = text[name_start:offset].to_owned()
  offset = skip_xml_space(text, offset)
  guard offset < text.length() else { return None }
  let code = code_at(text, offset)
  guard code == '"'.to_int() || code == '\''.to_int() else { return None }
  let quote = if code == '"'.to_int() { "\"" } else { "'" }
  guard after_marker(text, offset + 1, quote) is Some(after_value) else {
    return None
  }
  let value = text[offset + 1:after_value - 1].to_owned()
  offset = skip_xml_space(text, after_value)
  guard offset < text.length() && code_at(text, offset) == '>'.to_int() else {
    return None
  }
  if !declared.contains(name) {
    declared[name] = if is_simple_replacement(value) {
      Some(value)
    } else {
      None
    }
  }
  Some(offset + 1)
}

///|
/// Reads the internal DTD subset of the declaration at `start`. Returns
/// `None` when the declaration has no internal subset, or when the subset
/// has a parameter entity, an external entity, or a part that this file
/// does not know. Then the document goes to the XML parser without changes.
fn read_internal_subset(text : String, start : Int32) -> SimpleEntities? {
  let mut offset = start + "<!DOCTYPE".length()
  // The name and the external identifier, up to `[` or `>`.
  for ;; {
    guard offset < text.length() else { return None }
    let code = code_at(text, offset)
    if code == '['.to_int() {
      offset += 1
      break
    } else if code == '>'.to_int() {
      return None
    } else if code == '"'.to_int() || code == '\''.to_int() {
      let quote = if code == '"'.to_int() { "\"" } else { "'" }
      guard after_marker(text, offset + 1, quote) is Some(after) else {
        return None
      }
      offset = after
    } else {
      offset += 1
    }
  }
  let declared : Map[String, String?] = Map([])
  for ;; {
    offset = skip_xml_space(text, offset)
    guard offset < text.length() else { return None }
    let next = if code_at(text, offset) == ']'.to_int() {
      let close = skip_xml_space(text, offset + 1)
      guard close < text.length() && code_at(text, close) == '>'.to_int() else {
        return None
      }
      return Some({ declared, body_start: close + 1, })
    } else if starts_at(text, offset, "<!--") {
      after_marker(text, offset + 4, "-->")
    } else if starts_at(text, offset, "<?") {
      after_marker(text, offset + 2, "?>")
    } else if starts_at(text, offset, "<!ENTITY") {
      read_entity_declaration(text, offset + "<!ENTITY".length(), declared)
    } else if starts_at(text, offset, "<!") {
      declaration_end(text, offset + 2)
    } else {
      None
    }
    match next {
      Some(after) => offset = after
      None => return None
    }
  }
}

///|
/// Expands each reference to a simple internal entity in the document body
/// of `text`. Comments, CDATA sections and processing instructions do not
/// change, because XML does not expand references in them. The prolog and
/// the document type declaration do not change, so the XML parser sees the
/// same declarations. The replacement texts have no line ends, so each line
/// keeps its number. When the expansion adds more than `max_growth` code
/// units, or the document has no simple entities, the result is `text`.
fn expand_simple_entities(
  text : String,
  max_growth~ : Int32 = MAX_ENTITY_GROWTH,
) -> String {
  guard doctype_offset(text) is Some(start) &&
    read_internal_subset(text, start) is Some(subset) &&
    subset.declared.values().any(value => value is Some(_)) else {
    return text
  }
  let out = StringBuilder()
  let mut copied = 0
  let mut growth = 0
  let mut offset = subset.body_start
  while offset < text.length() {
    let code = code_at(text, offset)
    if code == '<'.to_int() {
      let skipped = if starts_at(text, offset, "<!--") {
        after_marker(text, offset + 4, "-->")
      } else if starts_at(text, offset, "<![CDATA[") {
        after_marker(text, offset + 9, "]]>")
      } else if starts_at(text, offset, "<?") {
        after_marker(text, offset + 2, "?>")
      } else {
        Some(offset + 1)
      }
      // A section with no end goes to the XML parser as it is, and the
      // parser reports the error.
      offset = skipped.unwrap_or(text.length())
    } else if code == '&'.to_int() {
      let mut name_end = offset + 1
      while name_end < text.length() &&
            is_entity_name_code(code_at(text, name_end)) {
        name_end += 1
      }
      let replacement = if name_end > offset + 1 &&
        name_end < text.length() &&
        code_at(text, name_end) == ';'.to_int() {
        let name = text[offset + 1:name_end].to_owned()
        subset.declared.get(name).unwrap_or(None)
      } else {
        None
      }
      match replacement {
        Some(value) => {
          growth += value.length() - (name_end + 1 - offset)
          if growth > max_growth {
            return text
          }
          out.write_view(text[copied:offset])
          out.write_string(value)
          offset = name_end + 1
          copied = offset
        }
        None => offset += 1
      }
    } else {
      offset += 1
    }
  }
  out.write_view(text[copied:])
  out.to_string()
}
