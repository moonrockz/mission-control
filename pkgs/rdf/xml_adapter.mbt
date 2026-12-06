// Adapter from `Milky2018/xml` to the private XML event stream. This is the
// only file that names `@xml` (design RDF-4).

///|
fn xname_of(name : @xml.XmlName) -> XName {
  {
    ns: name.namespace_uri.unwrap_or(""),
    local_name: name.local_name,
    prefix: name.prefix.unwrap_or(""),
  }
}

///|
/// Returns `true` for an attribute with a reserved XML name that RDF/XML
/// removes (RDF 1.1 XML Syntax 6.1.2): a prefix that starts with `xml`, or
/// no prefix and a local name that starts with `xml`. Names in the `xml`
/// namespace stay, because the reader needs `xml:lang` and `xml:base`.
fn is_removed_xml_name(name : @xml.XmlName) -> Bool {
  match name.prefix {
    Some("xml") => false
    Some(prefix) => ascii_lower(prefix).has_prefix("xml")
    None => ascii_lower(name.local_name).has_prefix("xml")
  }
}

///|
fn start_event(
  element : @xml.NamespaceElement,
  span : @xml.SourceSpan,
) -> XmlEvent {
  let attrs : Array[(XName, String)] = []
  for attribute in element.attributes {
    if !is_removed_xml_name(attribute.name) {
      attrs.push((xname_of(attribute.name), attribute.value))
    }
  }
  let declares = element.namespace_declarations.map(declaration => {
    declaration.prefix.unwrap_or("")
  })
  Start(
    name=xname_of(element.name),
    attrs~,
    declares~,
    line=span.start.line,
    name_end=span.start.offset + 1 + element.name.qualified_name.length(),
    content_start=span.end.offset,
  )
}

///|
/// Adds text to the stream. Text right after other text joins it.
fn push_text(events : Array[XmlEvent], text : String, line : Int32) -> Unit {
  match events.last() {
    Some(Text(previous, line=first_line)) => {
      ignore(events.pop())
      events.push(Text(previous + text, line=first_line))
    }
    _ => events.push(Text(text, line~))
  }
}

///|
/// Returns `true` when an end tag (`</`) starts at the UTF-16 offset
/// `offset` of `text`.
fn starts_end_tag(text : String, offset : Int32) -> Bool {
  offset >= 0 &&
  offset + 1 < text.length() &&
  text.code_unit_at(offset) == '<'.to_int().to_uint16() &&
  text.code_unit_at(offset + 1) == '/'.to_int().to_uint16()
}

///|
/// Reads `text` as a namespace-aware XML 1.0 document and gives its events.
/// An XML error gives `Xml` with the line of the error. For an error in an
/// end tag (for example a name that does not match), the line is the line of
/// the open element that the end tag closes.
/// An element deeper than `max_nesting_depth` gives `Xml` with the line
/// of its start tag.
fn xml_events(text : String) -> Array[XmlEvent] raise RdfXmlParseError {
  let reader = @xml.NamespaceReader::from_string(text)
  let events : Array[XmlEvent] = []
  let open_lines : Array[Int32] = []
  for ;; {
    let event = reader.read_event() catch {
      At(error~, span~) => {
        // The span of an error in a tag starts at its `<`.
        let unclosed = error is UnmatchedTag(_) ||
          starts_end_tag(text, span.start.offset)
        let line = if unclosed {
          open_lines.last().unwrap_or(span.start.line)
        } else {
          span.start.line
        }
        raise Xml(line~, detail=error.to_string())
      }
    }
    let span = event.span
    if event.kind is (Start(_) | Empty(_)) &&
      open_lines.length() >= max_nesting_depth {
      raise Xml(
        line=span.start.line,
        detail="nesting deeper than \{max_nesting_depth}",
      )
    }
    match event.kind {
      Start(element) => {
        open_lines.push(span.start.line)
        events.push(start_event(element, span))
      }
      Empty(element) => {
        events.push(start_event(element, span))
        events.push(End(content_end=span.end.offset))
      }
      End(_) => {
        ignore(open_lines.pop())
        events.push(End(content_end=span.start.offset))
      }
      Text(content) | CData(content) =>
        push_text(events, content, span.start.line)
      Comment(_) | PI(_) | Decl(_) | DocType(_) => ()
      Eof => break
    }
  }
  events
}
