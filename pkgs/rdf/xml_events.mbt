// Private XML event stream for the RDF/XML reader (design RDF-4). Only
// `xml_adapter.mbt` knows the XML parser that makes these events.

///|
/// Expanded XML name: the namespace name (empty when the name has no
/// namespace) and the local name.
priv struct XName {
  ns : String
  local_name : String
}

///|
/// One XML event. Lines are 1-based. `content_start` is the offset (in UTF-16
/// code units of the document text) just after the start tag, and
/// `content_end` is the offset of the end tag. The text between them is the
/// content of the element as written. For an empty-element tag, the two
/// offsets are equal. Adjacent text and CDATA sections give one `Text`
/// event. The stream has no comments, processing instructions or
/// declarations, and no namespace declarations in `attrs`.
priv enum XmlEvent {
  Start(
    name~ : XName,
    attrs~ : Array[(XName, String)],
    line~ : Int32,
    content_start~ : Int32,
  )
  End(content_end~ : Int32)
  Text(String, line~ : Int32)
}

///|
/// Namespace name of the `xml` prefix.
fn xml_namespace() -> String {
  "http://www.w3.org/XML/1998/namespace"
}
