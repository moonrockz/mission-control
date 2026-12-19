// The documents that say what a team aims for: milestones, workstreams and
// roadmaps. The profile, the server and the command read them with the
// functions of this package, so each of them gives the same answer.

///|
/// The built-in types of planning documents.
#derive(Eq, Debug)
pub(all) enum PlanningDocType {
  Milestone
  Roadmap
  Workstream
}

///|
/// The built-in type that a built-in class of the vocabulary gives a document,
/// if any.
pub fn PlanningDocType::of_class(iri : String) -> PlanningDocType? {
  match iri {
    "urn:mc:vocab#Milestone" => Some(Milestone)
    "urn:mc:vocab#Roadmap" => Some(Roadmap)
    "urn:mc:vocab#Workstream" => Some(Workstream)
    _ => None
  }
}

///|
/// The name of the type, as a document writes it.
pub fn PlanningDocType::name(self : PlanningDocType) -> String {
  match self {
    Milestone => "Milestone"
    Roadmap => "Roadmap"
    Workstream => "Workstream"
  }
}

///|
/// Every built-in type of a planning document.
pub fn PlanningDocType::all() -> ReadOnlyArray[PlanningDocType] {
  [Milestone, Roadmap, Workstream]
}

///|
/// The type that a name gives, without regard to case. With the declared types
/// of a workspace, the name of a declared subtype gives its built-in ancestor.
/// A built-in name always is the built-in type.
pub fn PlanningDocType::of_name(
  name : String,
  types~ : @types.TypeIndex = @types.TypeIndex::empty(),
) -> PlanningDocType? {
  let lower = name.trim().to_owned().to_lower()
  match
    PlanningDocType::all()
    .iter()
    .find_first(known => known.name().to_lower() == lower) {
    Some(known) => Some(known)
    None =>
      types
      .resolve(name)
      .bind(declared => PlanningDocType::of_class(declared.ancestor()))
  }
}

///|
/// The planning type of a document, if any.
pub fn doc_type(
  doc : @okf.Document,
  types~ : @types.TypeIndex = @types.TypeIndex::empty(),
) -> PlanningDocType? {
  guard doc.is_concept() else { return None }
  doc
  .metadata()
  .text("type")
  .bind(name => PlanningDocType::of_name(name, types~))
}

///|
/// The declared type of a document that has the meaning of a planning type.
/// `None` for a document of a built-in type.
pub fn declared_type(
  doc : @okf.Document,
  types : @types.TypeIndex,
) -> @types.DeclaredType? {
  guard doc.is_concept() else { return None }
  guard doc.metadata().text("type") is Some(name) else { return None }
  guard types.resolve(name) is Some(declared) else { return None }
  if PlanningDocType::of_class(declared.ancestor()) is Some(_) {
    Some(declared)
  } else {
    None
  }
}

///|
/// The identifier of a milestone or of a workstream: 1 to 64 ASCII letters,
/// digits, `-` or `_`, with a letter or a digit first. The ledger has the same
/// rule for an effort and for a milestone.
#derive(Eq, Hash, Debug)
pub struct PlanningId {
  priv text : String
}

///|
pub extend PlanningId with Eq::{equal, not_equal}

///|
pub extend PlanningId with Hash::{hash_combine}

///|
pub extend PlanningId with @debug.Debug::{to_repr}

///|
/// Reads an identifier. `None` when the text does not obey the rule.
pub fn PlanningId::parse(text : String) -> PlanningId? {
  let mut count = 0
  for c in text {
    let alnum = (c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= '0' && c <= '9')
    if !alnum && (count == 0 || !(c == '-' || c == '_')) {
      return None
    }
    count += 1
  }
  if count >= 1 && count <= 64 {
    Some({ text, })
  } else {
    None
  }
}

///|
/// The identifier as the document has it.
pub fn PlanningId::to_string(self : PlanningId) -> String {
  self.text
}

///|
/// The valid identifier of a milestone or of a workstream.
pub fn document_id(doc : @okf.Document) -> PlanningId? {
  field_text(doc, "id").bind(PlanningId::parse)
}

///|
/// The text of a field without the spaces around it. `None` when the field has
/// no text.
fn field_text(doc : @okf.Document, key : String) -> String? {
  match doc.metadata().text(key) {
    Some(raw) => {
      let text = raw.trim().to_owned()
      if text.is_empty() {
        None
      } else {
        Some(text)
      }
    }
    None => None
  }
}

///|
/// The texts of a field without empty and repeated ones.
fn field_texts(doc : @okf.Document, key : String) -> ReadOnlyArray[String] {
  let out : Array[String] = []
  if doc.metadata().get(key) is Some(value) {
    for raw in value.as_texts() {
      let text = raw.trim().to_owned()
      if !text.is_empty() && !out.contains(text) {
        out.push(text)
      }
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// The date that a team expects to reach a milestone: a day or a month.
#derive(Eq, Debug)
pub struct TargetDate {
  priv text : String
}

///|
pub extend TargetDate with Eq::{equal, not_equal}

///|
pub extend TargetDate with @debug.Debug::{to_repr}

///|
/// Reads `YYYY-MM-DD` or `YYYY-MM`.
pub fn TargetDate::parse(text : String) -> TargetDate? {
  if @product.is_valid_iso_date(text) {
    Some({ text: text.trim().to_owned(), })
  } else {
    None
  }
}

///|
/// The date as the document has it.
pub fn TargetDate::to_string(self : TargetDate) -> String {
  self.text
}

///|
/// True when the target is before the day `today`, which has the form
/// `YYYY-MM-DD`. A month ends with its last day.
pub fn TargetDate::is_before(self : TargetDate, today : String) -> Bool {
  // The character order of ISO dates is their time order. A month is compared
  // with the month of the day, so its last day is not in the past.
  let length = self.text.length()
  guard today.length() >= length else { return false }
  self.text.lexical_compare(today[:length].to_owned()) < 0
}

///|
/// What a milestone document says.
#derive(Eq, Debug)
pub(all) struct Milestone {
  id : PlanningId?
  title : String
  owner : String?
  target : TargetDate?
  /// The list items of the section `Conditions`.
  conditions : ReadOnlyArray[String]
  /// The path of the workstream, as the document has it.
  workstream : String?
  /// The paths of the products, as the document has them.
  products : ReadOnlyArray[String]
  /// The addresses of its equivalents on outside platforms. A milestone with
  /// none is complete.
  maps_to : ReadOnlyArray[MappedAddress]
}

///|
pub extend Milestone with Eq::{equal, not_equal}

///|
pub extend Milestone with @debug.Debug::{to_repr}

///|
/// Reads a milestone. A field that is not valid is absent.
pub fn Milestone::of_document(doc : @okf.Document) -> Milestone {
  {
    id: document_id(doc),
    title: doc.display_title(),
    owner: field_text(doc, "owner"),
    target: field_text(doc, "target").bind(TargetDate::parse),
    conditions: conditions_of(doc),
    workstream: field_text(doc, "workstream"),
    products: field_texts(doc, "products"),
    maps_to: mapped_addresses(doc),
  }
}

///|
/// What a workstream document says.
#derive(Eq, Debug)
pub(all) struct Workstream {
  id : PlanningId?
  title : String
  owner : String?
}

///|
pub extend Workstream with Eq::{equal, not_equal}

///|
pub extend Workstream with @debug.Debug::{to_repr}

///|
/// Reads a workstream. A field that is not valid is absent.
pub fn Workstream::of_document(doc : @okf.Document) -> Workstream {
  {
    id: document_id(doc),
    title: doc.display_title(),
    owner: field_text(doc, "owner"),
  }
}

///|
/// How sure a team is that it reaches a milestone of a roadmap.
#derive(Eq, Debug)
pub(all) enum Confidence {
  High
  Medium
  Low
  /// A word of the team, as the document has it.
  Custom(String)
}

///|
pub extend Confidence with Eq::{equal, not_equal}

///|
pub extend Confidence with @debug.Debug::{to_repr}

///|
pub fn Confidence::of_text(text : String) -> Confidence? {
  let word = text.trim().to_owned()
  match word.to_lower() {
    "" => None
    "high" => Some(High)
    "medium" => Some(Medium)
    "low" => Some(Low)
    _ => Some(Custom(word))
  }
}

///|
/// The text that a view shows.
pub fn Confidence::label(self : Confidence) -> String {
  match self {
    High => "high"
    Medium => "medium"
    Low => "low"
    Custom(word) => word
  }
}

///|
/// One entry of a roadmap. `target` is the path of the milestone as the
/// document has it, and is empty when the entry has none.
#derive(Eq, Debug)
pub(all) struct RoadmapEntry {
  target : String
  confidence : Confidence?
}

///|
pub extend RoadmapEntry with Eq::{equal, not_equal}

///|
pub extend RoadmapEntry with @debug.Debug::{to_repr}

///|
/// What a roadmap document says. The entries have the order of the document.
#derive(Eq, Debug)
pub(all) struct Roadmap {
  title : String
  owner : String?
  entries : ReadOnlyArray[RoadmapEntry]
}

///|
pub extend Roadmap with Eq::{equal, not_equal}

///|
pub extend Roadmap with @debug.Debug::{to_repr}

///|
/// Reads a roadmap. An entry that names no milestone stays in the list, so the
/// profile can report it.
pub fn Roadmap::of_document(doc : @okf.Document) -> Roadmap {
  let entries : Array[RoadmapEntry] = []
  let add = (value : @okf.Value) => {
    match value {
      Scalar(path) =>
        entries.push({ target: path.trim().to_owned(), confidence: None, })
      Mapping(fields) => {
        let target = match fields.text("milestone") {
          Some(path) => path.trim().to_owned()
          None => ""
        }
        entries.push({
          target,
          confidence: fields.text("confidence").bind(Confidence::of_text),
        })
      }
      Seq(_) | Null => entries.push({ target: "", confidence: None, })
    }
  }
  match doc.metadata().get("milestones") {
    Some(Seq(values)) =>
      for value in values {
        add(value)
      }
    Some(Null) | None => ()
    Some(value) => add(value)
  }
  {
    title: doc.display_title(),
    owner: field_text(doc, "owner"),
    entries: ReadOnlyArray::from_array(entries),
  }
}

///|
/// The level and the text of an ATX heading.
fn heading_of(line : String) -> (Int32, String)? {
  let text = line.trim().to_owned()
  let mut level = 0
  while level < text.length() && text[level] == '#' {
    level += 1
  }
  guard level >= 1 && level <= 6 && level < text.length() else { return None }
  guard text[level] == ' ' || text[level] == '\t' else { return None }
  let mut name = text[level:].trim().to_owned()
  while name.has_suffix("#") {
    name = name[:name.length() - 1].to_owned()
  }
  Some((level, name.trim().to_owned()))
}

///|
/// The width of the space before a list item, and its text. A tab goes to the
/// next multiple of four columns, as in Markdown.
fn list_item_of(line : String) -> (Int32, String)? {
  let mut indent = 0
  let mut start = 0
  while start < line.length() && (line[start] == ' ' || line[start] == '\t') {
    indent = if line[start] == '\t' { (indent / 4 + 1) * 4 } else { indent + 1 }
    start += 1
  }
  let text = line[start:].to_owned()
  for mark in ["- ", "* ", "+ "] {
    if text.has_prefix(mark) {
      return Some((indent, text[mark.length():].trim().to_owned()))
    }
  }
  let mut digits = 0
  while digits < text.length() && text[digits] >= '0' && text[digits] <= '9' {
    digits += 1
  }
  if digits > 0 && digits + 1 < text.length() {
    let mark = text[digits]
    if (mark == '.' || mark == ')') && text[digits + 1] == ' ' {
      return Some((indent, text[digits + 2:].trim().to_owned()))
    }
  }
  None
}

///|
/// The list items of the section `Conditions`. An item below an item, and a
/// line that continues an item, are part of that item.
fn conditions_of(doc : @okf.Document) -> ReadOnlyArray[String] {
  let out : Array[String] = []
  let mut section : Int32? = None
  let mut first_indent : Int32? = None
  let mut open = false
  for pair in doc.prose_lines() {
    let line = pair.1
    if heading_of(line) is Some((level, name)) {
      match section {
        Some(own) if level <= own => break
        Some(_) => open = false
        None => if name.to_lower() == "conditions" { section = Some(level) }
      }
      continue
    }
    guard section is Some(_) else { continue }
    let text = line.trim().to_owned()
    if text.is_empty() {
      continue
    }
    match list_item_of(line) {
      Some((indent, item)) => {
        let top = first_indent is None ||
          (first_indent is Some(first) && indent <= first)
        if top {
          first_indent = Some(indent)
          open = !item.is_empty()
          if open {
            out.push(item)
          }
        } else if open {
          out[out.length() - 1] = "\{out[out.length() - 1]} \{item}"
        }
      }
      None =>
        if open && (line.has_prefix(" ") || line.has_prefix("\t")) {
          out[out.length() - 1] = "\{out[out.length() - 1]} \{text}"
        } else {
          open = false
        }
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
pub extend PlanningDocType with Eq::{equal, not_equal}

///|
pub extend PlanningDocType with @debug.Debug::{to_repr}
