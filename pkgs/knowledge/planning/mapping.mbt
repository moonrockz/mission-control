// The counterparts of a milestone: its equivalents on outside platforms, such
// as a GitHub milestone. A milestone with none is complete.

///|
/// The key of the field with the addresses of the counterparts.
let maps_to_key : String = "maps_to"

///|
/// The address of a counterpart: an `https` address with a host and a path, and
/// with no user name or password. It can be of a platform that nobody can read
/// here, so this type does not know the platforms.
#derive(Eq, Hash, Debug)
pub struct MappedAddress {
  priv text : String
}

///|
pub extend MappedAddress with Eq::{equal, not_equal}

///|
pub extend MappedAddress with Hash::{hash_combine}

///|
pub extend MappedAddress with @debug.Debug::{to_repr}

///|
/// The greatest number of characters of an address.
let max_address_length : Int32 = 2048

///|
/// Reads an address. `None` when the text does not obey the rule.
pub fn MappedAddress::parse(text : String) -> MappedAddress? {
  let text = text.trim().to_owned()
  guard text.length() <= max_address_length &&
    text.length() > 8 &&
    text[:8].to_owned().to_lower() == "https://" else {
    return None
  }
  for c in text {
    if c.is_whitespace() || c.to_int() < 33 || c.to_int() is (127..<=159) {
      return None
    }
  }
  let rest = text[8:].to_owned()
  guard rest.find("/") is Some(slash) && slash > 0 else { return None }
  let host = rest[:slash].to_owned()
  let path = rest[slash + 1:].to_owned()
  // A `?` or a `#` before the first `/` ends the host, so there is no path.
  if host.iter().any(c => c is ('@' | '?' | '#' | '\\')) {
    return None
  }
  if path.is_empty() || path.has_prefix("?") || path.has_prefix("#") {
    return None
  }
  Some({ text, })
}

///|
/// The address as the document has it.
pub fn MappedAddress::to_string(self : MappedAddress) -> String {
  self.text
}

///|
/// The correct addresses of a milestone document, each text one time.
fn mapped_addresses(doc : @okf.Document) -> ReadOnlyArray[MappedAddress] {
  field_texts(doc, maps_to_key)
  .iter()
  .filter_map(MappedAddress::parse)
  .collect()
  |> ReadOnlyArray::from_array
}

///|
/// Why the field `maps_to` of a document cannot change.
#derive(Eq, Debug)
pub(all) suberror MappingEditError {
  /// The text has no frontmatter, or its frontmatter is not correct.
  BrokenDocument(String)
  /// The field has an entry that is not a text.
  EntryIsNotText
}

///|
pub extend MappingEditError with Eq::{equal, not_equal}

///|
pub extend MappingEditError with @debug.Debug::{to_repr}

///|
/// The reason for a person.
pub fn MappingEditError::message(self : MappingEditError) -> String {
  match self {
    BrokenDocument(detail) =>
      "The fields at the top of the document are not correct: \{detail}"
    EntryIsNotText =>
      "The field `maps_to` has an entry that is not a text. Correct it in an editor."
  }
}

///|
/// One change of the field `maps_to`: the new text of the document, and the
/// lines of the field before and after.
#derive(Eq, Debug)
pub struct MappingEdit {
  text : String
  before : ReadOnlyArray[String]
  after : ReadOnlyArray[String]
}

///|
pub extend MappingEdit with Eq::{equal, not_equal}

///|
pub extend MappingEdit with @debug.Debug::{to_repr}

///|
/// True when the change writes a different text.
pub fn MappingEdit::is_changed(self : MappingEdit) -> Bool {
  self.before != self.after
}

///|
/// The fields of a document text.
fn metadata_of(text : String) -> @okf.Metadata raise MappingEditError {
  match @okf.split_header(text).shape {
    Block(raw~) =>
      @okf.Metadata(raw) catch {
        InvalidYaml(line~, message~, ..) =>
          raise BrokenDocument("line \{line}: \{message}")
        Unterminated => raise BrokenDocument("the block has no end")
      }
    NoBlock => raise BrokenDocument("the document has no block of fields")
    Unterminated => raise BrokenDocument("the block has no end")
  }
}

///|
/// The lines of the field in the document.
fn mapping_lines(metadata : @okf.Metadata) -> ReadOnlyArray[String] {
  let lines = @okf.split_lines(metadata.raw()).map(line => line.text)
  match
    @okf.scan_entries(metadata.raw())
    .iter()
    .find_first(entry => entry.key == maps_to_key) {
    Some(entry) =>
      ReadOnlyArray::from_array(
        lines[entry.first_line:entry.last_line + 1].to_owned(),
      )
    None => []
  }
}

///|
/// The entries of the field, also the ones that are not correct addresses.
fn mapping_entries(
  metadata : @okf.Metadata,
) -> Array[String] raise MappingEditError {
  match metadata.get(maps_to_key) {
    None | Some(Null) => []
    Some(Scalar(text)) => if text.trim().is_empty() { [] } else { [text] }
    Some(Seq(items)) => {
      let out : Array[String] = []
      for item in items {
        guard item is Scalar(text) else { raise EntryIsNotText }
        out.push(text)
      }
      out
    }
    Some(_) => raise EntryIsNotText
  }
}

///|
/// The correct addresses in the text of a milestone document.
pub fn mapped_in(
  text : String,
) -> ReadOnlyArray[MappedAddress] raise MappingEditError {
  ReadOnlyArray::from_array(
    mapping_entries(metadata_of(text)).filter_map(MappedAddress::parse),
  )
}

///|
/// The text of each field except `maps_to`, then the text after the fields.
fn other_parts(text : String) -> Array[String] raise MappingEditError {
  let metadata = metadata_of(text)
  let lines = @okf.split_lines(metadata.raw()).map(line => line.text)
  let parts : Array[String] = []
  for entry in @okf.scan_entries(metadata.raw()) {
    if entry.key != maps_to_key {
      parts.push(lines[entry.first_line:entry.last_line + 1].join("\n"))
    }
  }
  parts.push(@okf.split_header(text).body)
  parts
}

///|
/// Adds and removes entries of the field `maps_to` in the text of a milestone
/// document. Each other byte of the text stays the same. An entry that the
/// change does not name also stays, when it is not a correct address. With no
/// entry left, the field goes away.
pub fn edit_mapping(
  text : String,
  add~ : ReadOnlyArray[MappedAddress] = [],
  remove~ : ReadOnlyArray[MappedAddress] = [],
) -> MappingEdit raise MappingEditError {
  let metadata = metadata_of(text)
  let before = mapping_lines(metadata)
  let entries = mapping_entries(metadata)
  let next = entries.filter(entry => {
    !remove.iter().any(address => address.text == entry.trim().to_owned())
  })
  for address in add {
    if !next.iter().any(entry => entry.trim().to_owned() == address.text) {
      next.push(address.text)
    }
  }
  if next == entries {
    return { text, before, after: before, }
  }
  let key = @okf.FieldKey(maps_to_key) catch {
    _ => abort("maps_to is a valid OKF field key")
  }
  let edited = @edit.set_raw_keys(text, [
    (key, if next.is_empty() { None } else { Some(@edit.RawYaml::list(next)) }),
  ]) catch {
    _ => raise BrokenDocument("the block has no end")
  }
  let changed = metadata_of(edited.text)
  guard mapping_entries(changed) == next &&
    other_parts(edited.text) == other_parts(text) else {
    raise BrokenDocument(
      "the change is not possible without a change of a different field",
    )
  }
  let after = mapping_lines(changed)
  { text: edited.text, before, after, }
}
