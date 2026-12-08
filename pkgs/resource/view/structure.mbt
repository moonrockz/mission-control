// Structure domain types: MediaType, SelectorScheme, Selector, PartKey,
// PartKind, Part, PartDraft, Outline, and OutlineDigest.

///|
/// The rule that a media type broke.
#derive(Eq, Debug)
pub(all) enum MediaTypeRule {
  Empty
  MissingSeparator
  ExtraSeparator
  EmptyType
  EmptySubtype
  InvalidCharacter
}

///|
pub extend MediaTypeRule with Eq::{equal, not_equal}

///|
pub extend MediaTypeRule with @debug.Debug::{to_repr}

///|
/// Raised when a media type string is not valid.
#derive(Eq, Debug)
pub(all) suberror MediaTypeError {
  InvalidMediaType(input~ : String, rule~ : MediaTypeRule)
}

///|
pub extend MediaTypeError with Eq::{equal, not_equal}

///|
pub extend MediaTypeError with @debug.Debug::{to_repr}

///|
/// A validated media type in canonical ASCII lower case, such as `text/markdown`.
#derive(Eq, Compare, Hash, Debug)
pub struct MediaType {
  priv value : String
}

///|
pub extend MediaType with Eq::{equal, not_equal}

///|
pub extend MediaType with Compare::{compare}

///|
pub extend MediaType with Hash::{hash_combine}

///|
pub extend MediaType with @debug.Debug::{to_repr}

///|
fn is_media_token_char(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') ||
  (ch >= 'A' && ch <= 'Z') ||
  (ch >= '0' && ch <= '9') ||
  ch == '-' ||
  ch == '.' ||
  ch == '+' ||
  ch == '_'
}

///|
/// Parses a media type of the form `<type>/<subtype>` into canonical ASCII lower case.
pub fn MediaType::MediaType(text : String) -> MediaType raise MediaTypeError {
  if text.is_empty() {
    raise InvalidMediaType(input=text, rule=Empty)
  }
  guard text.find("/") is Some(slash) else {
    raise InvalidMediaType(input=text, rule=MissingSeparator)
  }
  let left = text.unsafe_substring(start=0, end=slash)
  let right = text.unsafe_substring(start=slash + 1, end=text.length())
  if right.contains("/") {
    raise InvalidMediaType(input=text, rule=ExtraSeparator)
  }
  if left.is_empty() {
    raise InvalidMediaType(input=text, rule=EmptyType)
  }
  if right.is_empty() {
    raise InvalidMediaType(input=text, rule=EmptySubtype)
  }
  if !left.iter().all(is_media_token_char) ||
    !right.iter().all(is_media_token_char) {
    raise InvalidMediaType(input=text, rule=InvalidCharacter)
  }
  { value: ascii_lower(text), }
}

///|
/// The Markdown media type `text/markdown`.
pub fn MediaType::markdown() -> MediaType {
  { value: "text/markdown", }
}

///|
/// The canonical media type text.
pub fn MediaType::as_str(self : MediaType) -> String {
  self.value
}

///|
pub impl Show for MediaType with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// The rule that a selector scheme broke.
#derive(Eq, Debug)
pub(all) enum SelectorSchemeRule {
  Empty
  InvalidCharacter
}

///|
pub extend SelectorSchemeRule with Eq::{equal, not_equal}

///|
pub extend SelectorSchemeRule with @debug.Debug::{to_repr}

///|
/// Raised when a selector scheme name is not valid.
#derive(Eq, Debug)
pub(all) suberror SelectorSchemeError {
  InvalidSelectorScheme(input~ : String, rule~ : SelectorSchemeRule)
}

///|
pub extend SelectorSchemeError with Eq::{equal, not_equal}

///|
pub extend SelectorSchemeError with @debug.Debug::{to_repr}

///|
/// A validated name for a provider-specific selector scheme, such as
/// `office.selector/1`.
#derive(Eq, Compare, Hash, Debug)
pub struct SelectorScheme {
  priv value : String
}

///|
pub extend SelectorScheme with Eq::{equal, not_equal}

///|
pub extend SelectorScheme with Compare::{compare}

///|
pub extend SelectorScheme with Hash::{hash_combine}

///|
pub extend SelectorScheme with @debug.Debug::{to_repr}

///|
/// Parses a selector scheme name. Must be non-empty printable ASCII without
/// white space or control characters.
pub fn SelectorScheme::SelectorScheme(
  text : String,
) -> SelectorScheme raise SelectorSchemeError {
  if text.is_empty() {
    raise InvalidSelectorScheme(input=text, rule=Empty)
  }
  for ch in text {
    let cp = ch.to_int()
    if cp <= 32 || cp >= 127 {
      raise InvalidSelectorScheme(input=text, rule=InvalidCharacter)
    }
  }
  { value: text, }
}

///|
/// The scheme name text.
pub fn SelectorScheme::as_str(self : SelectorScheme) -> String {
  self.value
}

///|
pub impl Show for SelectorScheme with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Where a part is in its resource.
///
/// For `Scheme(_, value)`, `value` is opaque provider text with no library
/// rules: the library keeps it unchanged and does not interpret it.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum Selector {
  /// A range in Unicode code points of the normalized document text.
  TextSpan(@text.TextRange)
  /// A provider-specific selector in a named scheme.
  Scheme(SelectorScheme, String)
}

///|
pub extend Selector with Eq::{equal, not_equal}

///|
pub extend Selector with Compare::{compare}

///|
pub extend Selector with Hash::{hash_combine}

///|
pub extend Selector with @debug.Debug::{to_repr}

///|
/// The rule that a part key broke.
#derive(Eq, Debug)
pub(all) enum PartKeyRule {
  Empty
  EmptySegment
  InvalidSegment
  NegativeIndex
}

///|
pub extend PartKeyRule with Eq::{equal, not_equal}

///|
pub extend PartKeyRule with @debug.Debug::{to_repr}

///|
/// Raised when a part key string or segment list is not valid.
#derive(Eq, Debug)
pub(all) suberror PartKeyError {
  InvalidPartKey(input~ : String, rule~ : PartKeyRule)
}

///|
pub extend PartKeyError with Eq::{equal, not_equal}

///|
pub extend PartKeyError with @debug.Debug::{to_repr}

///|
/// The place of a part in an outline tree, written as dot-separated
/// zero-based indexes such as `0`, `0.2`, or `0.0.1`.
///
/// Total order is lexicographic over the integer indexes, which matches the
/// pre-order traversal of the outline tree.
#derive(Eq, Hash, Debug)
pub struct PartKey {
  priv segments : ReadOnlyArray[Int32]
  priv text : String
}

///|
pub extend PartKey with Eq::{equal, not_equal}

///|
pub extend PartKey with Hash::{hash_combine}

///|
pub extend PartKey with @debug.Debug::{to_repr}

///|
pub impl Compare for PartKey with fn compare(self, other) {
  let n = if self.segments.length() < other.segments.length() {
    self.segments.length()
  } else {
    other.segments.length()
  }
  for i in 0..<n {
    let cmp = self.segments[i].compare(other.segments[i])
    if cmp != 0 {
      return cmp
    }
  }
  self.segments.length().compare(other.segments.length())
}

///|
pub extend PartKey with Compare::{compare, op_lt, op_le, op_gt, op_ge}

///|
fn format_segments(segments : ArrayView[Int32]) -> String {
  let out = StringBuilder()
  for i, seg in segments {
    if i > 0 {
      out.write_char('.')
    }
    out.write_string(seg.to_string())
  }
  out.to_string()
}

///|
fn parse_segment(text : String, full : String) -> Int32 raise PartKeyError {
  if text.is_empty() {
    raise InvalidPartKey(input=full, rule=EmptySegment)
  }
  if text.length() > 1 && text.code_unit_at(0) == '0' {
    raise InvalidPartKey(input=full, rule=InvalidSegment)
  }
  let mut acc : Int64 = 0
  for ch in text {
    if ch < '0' || ch > '9' {
      raise InvalidPartKey(input=full, rule=InvalidSegment)
    }
    acc = acc * 10L + (ch.to_int() - '0'.to_int()).to_int64()
    if acc > 2147483647L {
      raise InvalidPartKey(input=full, rule=InvalidSegment)
    }
  }
  acc.to_int()
}

///|
/// Parses a canonical part key such as `0.0.1`.
pub fn PartKey::PartKey(text : String) -> PartKey raise PartKeyError {
  if text.is_empty() {
    raise InvalidPartKey(input=text, rule=Empty)
  }
  let segments : Array[Int32] = []
  for part in text.split(".") {
    segments.push(parse_segment(part.to_owned(), text))
  }
  { segments: ReadOnlyArray::from_array(segments[:]), text, }
}

///|
/// Constructs a part key from non-negative integer indexes.
pub fn PartKey::of_segments(
  segments : ArrayView[Int32],
) -> PartKey raise PartKeyError {
  if segments.is_empty() {
    raise InvalidPartKey(input="", rule=Empty)
  }
  for seg in segments {
    if seg < 0 {
      raise InvalidPartKey(input=format_segments(segments), rule=NegativeIndex)
    }
  }
  let copied = ReadOnlyArray::from_array(segments)
  { segments: copied, text: format_segments(segments), }
}

///|
/// Constructs a root-level part key from a non-negative index.
pub fn PartKey::root(index : Int32) -> PartKey raise PartKeyError {
  PartKey::of_segments([index])
}

///|
/// Constructs a direct child key under this key.
pub fn PartKey::child(
  self : PartKey,
  index : Int32,
) -> PartKey raise PartKeyError {
  if index < 0 {
    raise InvalidPartKey(input="\{self.text}.\{index}", rule=NegativeIndex)
  }
  let next : Array[Int32] = []
  for seg in self.segments {
    next.push(seg)
  }
  next.push(index)
  {
    segments: ReadOnlyArray::from_array(next[:]),
    text: "\{self.text}.\{index}",
  }
}

///|
/// The canonical text form of the part key.
pub fn PartKey::as_str(self : PartKey) -> String {
  self.text
}

///|
/// The integer index at each level from the root.
pub fn PartKey::segments(self : PartKey) -> ReadOnlyArray[Int32] {
  self.segments
}

///|
/// The number of levels in the key (1 for a root part).
pub fn PartKey::depth(self : PartKey) -> Int32 {
  self.segments.length()
}

///|
/// The key of the immediate parent part, or `None` for a root part.
pub fn PartKey::parent(self : PartKey) -> PartKey? {
  let n = self.segments.length()
  if n <= 1 {
    return None
  }
  let parent_segs : Array[Int32] = []
  for i in 0..<(n - 1) {
    parent_segs.push(self.segments[i])
  }
  let ro = ReadOnlyArray::from_array(parent_segs[:])
  Some({ segments: ro, text: format_segments(parent_segs[:]), })
}

///|
/// True when `self` is a strict ancestor of `other`.
pub fn PartKey::is_ancestor_of(self : PartKey, other : PartKey) -> Bool {
  let n = self.segments.length()
  if n >= other.segments.length() {
    return false
  }
  for i in 0..<n {
    if self.segments[i] != other.segments[i] {
      return false
    }
  }
  true
}

///|
pub impl Show for PartKey with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// The structural kind of a part in an outline.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum PartKind {
  /// A document section started by a direct heading at `level` (1 or greater).
  Section(level~ : Int32)
  /// A heading inside a container such as a block quote or list item.
  Heading(level~ : Int32)
  Paragraph
  List
  ListItem
  Table
  CodeBlock
  Quote
  /// A provider-specific part kind with a non-empty name.
  Custom(String)
}

///|
pub extend PartKind with Eq::{equal, not_equal}

///|
pub extend PartKind with Compare::{compare}

///|
pub extend PartKind with Hash::{hash_combine}

///|
pub extend PartKind with @debug.Debug::{to_repr}

///|
/// The canonical kebab-case name of the part kind (or the custom name).
pub fn PartKind::kind_name(self : PartKind) -> String {
  match self {
    Section(..) => "section"
    Heading(..) => "heading"
    Paragraph => "paragraph"
    List => "list"
    ListItem => "list-item"
    Table => "table"
    CodeBlock => "code-block"
    Quote => "quote"
    Custom(name) => name
  }
}

///|
/// Raised when parts break an invariant of `Part` or `Outline`.
#derive(Eq, Debug)
pub(all) suberror OutlineError {
  /// The length of the resource text in code points is negative.
  NegativeTextLength(text_length~ : Int32)
  /// A section or heading level is less than 1.
  InvalidLevel(key~ : PartKey, level~ : Int32)
  /// A custom part kind has an empty name.
  EmptyCustomKind(key~ : PartKey)
  /// A section part has no title.
  MissingSectionTitle(key~ : PartKey)
  /// A non-section part has a title.
  UnexpectedTitle(key~ : PartKey)
  /// A part carries a key that does not match its place in the outline tree.
  UnexpectedPartKey(expected~ : PartKey, actual~ : PartKey)
  /// A part's text range ends past the end of the resource text.
  RangePastTextEnd(
    key~ : PartKey,
    range~ : @text.TextRange,
    text_length~ : Int32,
  )
  /// A child part's text range is not inside its parent's text range.
  RangeOutsideParent(
    key~ : PartKey,
    range~ : @text.TextRange,
    parent~ : @text.TextRange,
  )
  /// A sibling part's text range starts before the end of the previous sibling.
  RangeOutOfOrder(
    key~ : PartKey,
    range~ : @text.TextRange,
    previous~ : @text.TextRange,
  )
}

///|
pub extend OutlineError with Eq::{equal, not_equal}

///|
pub extend OutlineError with @debug.Debug::{to_repr}

///|
/// One validated part of a resource outline.
#derive(Eq, Debug)
pub struct Part {
  priv key : PartKey
  priv kind : PartKind
  priv title : String?
  priv selector : Selector
  priv parts : ReadOnlyArray[Part]
}

///|
pub extend Part with Eq::{equal, not_equal}

///|
pub extend Part with @debug.Debug::{to_repr}

///|
fn validate_part_fields(
  key : PartKey,
  kind : PartKind,
  title : String?,
) -> Unit raise OutlineError {
  match kind {
    Section(level~) => {
      if level < 1 {
        raise InvalidLevel(key~, level~)
      }
      if title is None {
        raise MissingSectionTitle(key~)
      }
    }
    Heading(level~) => {
      if level < 1 {
        raise InvalidLevel(key~, level~)
      }
      if title is Some(_) {
        raise UnexpectedTitle(key~)
      }
    }
    Custom(name) => {
      if name.is_empty() {
        raise EmptyCustomKind(key~)
      }
      if title is Some(_) {
        raise UnexpectedTitle(key~)
      }
    }
    Paragraph | List | ListItem | Table | CodeBlock | Quote =>
      if title is Some(_) {
        raise UnexpectedTitle(key~)
      }
  }
}

///|
/// Constructs a validated `Part`. Section parts require a `title`; all other
/// kinds forbid a `title`.
pub fn Part::Part(
  key~ : PartKey,
  kind~ : PartKind,
  title? : String,
  selector~ : Selector,
  parts~ : ArrayView[Part] = [],
) -> Part raise OutlineError {
  validate_part_fields(key, kind, title)
  { key, kind, title, selector, parts: ReadOnlyArray::from_array(parts), }
}

///|
/// The key of this part in its outline.
pub fn Part::key(self : Part) -> PartKey {
  self.key
}

///|
/// The structural kind of this part.
pub fn Part::kind(self : Part) -> PartKind {
  self.kind
}

///|
/// The title of this part (`Some` for sections, `None` for all other kinds).
pub fn Part::title(self : Part) -> String? {
  self.title
}

///|
/// Where this part is in the resource.
pub fn Part::selector(self : Part) -> Selector {
  self.selector
}

///|
/// The direct child parts of this part, in outline order.
pub fn Part::parts(self : Part) -> ReadOnlyArray[Part] {
  self.parts
}

///|
/// An unkeyed part tree node used by structure providers when building an
/// `Outline` with automatic canonical part keys (`Outline::from_drafts`).
#derive(Eq, Debug)
pub struct PartDraft {
  kind : PartKind
  title : String?
  selector : Selector
  parts : ReadOnlyArray[PartDraft]
}

///|
pub extend PartDraft with Eq::{equal, not_equal}

///|
pub extend PartDraft with @debug.Debug::{to_repr}

///|
/// Creates an unkeyed part draft for `Outline::from_drafts`.
pub fn PartDraft::PartDraft(
  kind~ : PartKind,
  title? : String,
  selector~ : Selector,
  parts~ : ArrayView[PartDraft] = [],
) -> PartDraft {
  { kind, title, selector, parts: ReadOnlyArray::from_array(parts), }
}

///|
/// A flat part entry `(key, kind, title, selector)` used when reconstructing
/// an `Outline` from a serialized pre-order list (`Outline::from_flat`).
#derive(Eq, Debug)
pub struct FlatPart {
  key : PartKey
  kind : PartKind
  title : String?
  selector : Selector
}

///|
pub extend FlatPart with Eq::{equal, not_equal}

///|
pub extend FlatPart with @debug.Debug::{to_repr}

///|
/// Creates a flat part descriptor for `Outline::from_flat`.
pub fn FlatPart::FlatPart(
  key~ : PartKey,
  kind~ : PartKind,
  title? : String,
  selector~ : Selector,
) -> FlatPart {
  { key, kind, title, selector, }
}

///|
/// A fingerprint of the key, kind, title, and selector of every part in an
/// outline, in outline order.
#derive(Eq, Compare, Hash, Debug)
pub struct OutlineDigest {
  priv value : @text.Fingerprint
}

///|
pub extend OutlineDigest with Eq::{equal, not_equal}

///|
pub extend OutlineDigest with Compare::{compare}

///|
pub extend OutlineDigest with Hash::{hash_combine}

///|
pub extend OutlineDigest with @debug.Debug::{to_repr}

///|
/// The canonical fingerprint string of the outline digest.
pub fn OutlineDigest::as_str(self : OutlineDigest) -> String {
  self.value.as_str()
}

///|
pub impl Show for OutlineDigest with fn output(self, logger) {
  logger.write_string(self.value.as_str())
}

///|
/// The validated, ordered tree of parts of one resource.
#derive(Eq, Debug)
pub struct Outline {
  priv text_length : Int32
  priv parts : ReadOnlyArray[Part]
}

///|
pub extend Outline with Eq::{equal, not_equal}

///|
pub extend Outline with @debug.Debug::{to_repr}

///|
fn validate_part_list(
  parts : ArrayView[Part],
  parent_key : PartKey?,
  parent_range : @text.TextRange?,
  text_length : Int32,
) -> Unit raise OutlineError {
  let mut prev_range : @text.TextRange? = None
  for index, part in parts {
    let expected_key = match parent_key {
      None =>
        PartKey::root(index) catch {
          _ => abort("loop index is non-negative")
        }
      Some(pk) =>
        pk.child(index) catch {
          _ => abort("loop index is non-negative")
        }
    }
    if part.key != expected_key {
      raise UnexpectedPartKey(expected=expected_key, actual=part.key)
    }
    validate_part_fields(part.key, part.kind, part.title)
    let child_parent_range : @text.TextRange? = match part.selector {
      TextSpan(range) => {
        if range.end() > text_length {
          raise RangePastTextEnd(key=part.key, range~, text_length~)
        }
        if parent_range is Some(pr) {
          if range.start() < pr.start() || range.end() > pr.end() {
            raise RangeOutsideParent(key=part.key, range~, parent=pr)
          }
        }
        if prev_range is Some(prev) {
          if range.start() < prev.end() {
            raise RangeOutOfOrder(key=part.key, range~, previous=prev)
          }
        }
        prev_range = Some(range)
        Some(range)
      }
      Scheme(_, _) => None
    }
    validate_part_list(
      part.parts[:],
      Some(part.key),
      child_parent_range,
      text_length,
    )
  }
}

///|
/// Constructs a validated `Outline` for a resource text of `text_length` code points.
///
/// Refuses negative `text_length`, mismatched part keys, ranges ending after
/// `text_length`, child ranges outside their parent's range, and sibling ranges
/// that overlap or are out of order.
pub fn Outline::Outline(
  text_length~ : Int32,
  parts~ : ArrayView[Part],
) -> Outline raise OutlineError {
  if text_length < 0 {
    raise NegativeTextLength(text_length~)
  }
  validate_part_list(parts, None, None, text_length)
  { text_length, parts: ReadOnlyArray::from_array(parts), }
}

///|
/// An outline without parts for a text of `text_length` code points.
pub fn Outline::empty(text_length~ : Int32) -> Outline raise OutlineError {
  if text_length < 0 {
    raise NegativeTextLength(text_length~)
  }
  { text_length, parts: [], }
}

///|
/// An outline without parts for `text` (total constructor).
pub fn Outline::empty_for(text : @text.DocumentText) -> Outline {
  { text_length: text.length(), parts: [], }
}

///|
fn key_drafts(
  drafts : ArrayView[PartDraft],
  parent_key : PartKey?,
) -> Array[Part] raise OutlineError {
  let out : Array[Part] = []
  for index, draft in drafts {
    let key = match parent_key {
      None =>
        PartKey::root(index) catch {
          _ => abort("loop index is non-negative")
        }
      Some(pk) =>
        pk.child(index) catch {
          _ => abort("loop index is non-negative")
        }
    }
    let children = key_drafts(draft.parts[:], Some(key))
    let part = match draft.title {
      Some(t) =>
        Part::Part(
          key~,
          kind=draft.kind,
          title=t,
          selector=draft.selector,
          parts=children[:],
        )
      None =>
        Part::Part(
          key~,
          kind=draft.kind,
          selector=draft.selector,
          parts=children[:],
        )
    }
    out.push(part)
  }
  out
}

///|
/// Assigns canonical part keys to `drafts` and validates the resulting outline.
pub fn Outline::from_drafts(
  text_length~ : Int32,
  drafts~ : ArrayView[PartDraft],
) -> Outline raise OutlineError {
  if text_length < 0 {
    raise NegativeTextLength(text_length~)
  }
  let parts = key_drafts(drafts, None)
  Outline(text_length~, parts=parts[:])
}

///|
priv struct MutableFlatNode {
  entry : FlatPart
  children : Array[MutableFlatNode]
}

///|
fn freeze_flat_node(node : MutableFlatNode) -> Part raise OutlineError {
  let children : Array[Part] = []
  for child in node.children {
    children.push(freeze_flat_node(child))
  }
  match node.entry.title {
    Some(t) =>
      Part::Part(
        key=node.entry.key,
        kind=node.entry.kind,
        title=t,
        selector=node.entry.selector,
        parts=children[:],
      )
    None =>
      Part::Part(
        key=node.entry.key,
        kind=node.entry.kind,
        selector=node.entry.selector,
        parts=children[:],
      )
  }
}

///|
/// Reconstructs and validates a tree `Outline` from a flat pre-order list of
/// parts (for example, decoded from a wire DTO).
pub fn Outline::from_flat(
  text_length~ : Int32,
  flat_parts~ : ArrayView[FlatPart],
) -> Outline raise OutlineError {
  if text_length < 0 {
    raise NegativeTextLength(text_length~)
  }
  let roots : Array[MutableFlatNode] = []
  let by_key : Map[PartKey, MutableFlatNode] = Map([])
  for entry in flat_parts {
    let node : MutableFlatNode = { entry, children: [], }
    match entry.key.parent() {
      None => {
        let expected = PartKey::root(roots.length()) catch {
          _ => abort("length is non-negative")
        }
        if entry.key != expected {
          raise UnexpectedPartKey(expected~, actual=entry.key)
        }
        roots.push(node)
      }
      Some(parent_key) =>
        match by_key.get(parent_key) {
          None => {
            let expected = PartKey::root(roots.length()) catch {
              _ => abort("length is non-negative")
            }
            raise UnexpectedPartKey(expected~, actual=entry.key)
          }
          Some(parent_node) => {
            let expected = parent_key.child(parent_node.children.length()) catch {
              _ => abort("length is non-negative")
            }
            if entry.key != expected {
              raise UnexpectedPartKey(expected~, actual=entry.key)
            }
            parent_node.children.push(node)
          }
        }
    }
    by_key[entry.key] = node
  }
  let parts : Array[Part] = []
  for root in roots {
    parts.push(freeze_flat_node(root))
  }
  Outline(text_length~, parts=parts[:])
}

///|
/// The length of the resource text in code points.
pub fn Outline::text_length(self : Outline) -> Int32 {
  self.text_length
}

///|
/// The root-level parts of the outline, in order.
pub fn Outline::parts(self : Outline) -> ReadOnlyArray[Part] {
  self.parts
}

///|
/// True when the outline has no parts.
pub fn Outline::is_empty(self : Outline) -> Bool {
  self.parts.is_empty()
}

///|
fn collect_parts(parts : ReadOnlyArray[Part], out : Array[Part]) -> Unit {
  for part in parts {
    out.push(part)
    collect_parts(part.parts, out)
  }
}

///|
/// Every part of the outline in pre-order (document order).
pub fn Outline::all_parts(self : Outline) -> ReadOnlyArray[Part] {
  let out : Array[Part] = []
  collect_parts(self.parts, out)
  ReadOnlyArray::from_array(out[:])
}

///|
/// Looks up a part by its key, or returns `None` when absent.
pub fn Outline::part(self : Outline, key : PartKey) -> Part? {
  let segs = key.segments()
  let mut current_list = self.parts
  let mut found : Part? = None
  for seg in segs {
    if seg < 0 || seg >= current_list.length() {
      return None
    }
    let part = current_list[seg]
    found = Some(part)
    current_list = part.parts
  }
  found
}

///|
/// The strict ancestor parts of `key`, ordered from the root ancestor down to
/// the immediate parent. Empty for a root part or unknown key.
pub fn Outline::ancestors_of(
  self : Outline,
  key : PartKey,
) -> ReadOnlyArray[Part] {
  let segs = key.segments()
  if segs.length() <= 1 {
    return []
  }
  let out : Array[Part] = []
  let mut current_list = self.parts
  for i in 0..<segs.length() {
    let seg = segs[i]
    if seg < 0 || seg >= current_list.length() {
      return []
    }
    let part = current_list[seg]
    if i + 1 < segs.length() {
      out.push(part)
    }
    current_list = part.parts
  }
  ReadOnlyArray::from_array(out[:])
}

///|
fn write_digest_str(buf : StringBuilder, s : String) -> Unit {
  let encoded = percent_encode_component(s)
  buf.write_string(encoded.length().to_string())
  buf.write_char(':')
  buf.write_string(encoded)
  buf.write_char(';')
}

///|
fn write_part_digest(buf : StringBuilder, part : Part) -> Unit {
  buf.write_string(part.key.as_str())
  buf.write_char('|')
  match part.kind {
    Section(level~) => buf.write_string("section:\{level}")
    Heading(level~) => buf.write_string("heading:\{level}")
    Paragraph => buf.write_string("paragraph")
    List => buf.write_string("list")
    ListItem => buf.write_string("list-item")
    Table => buf.write_string("table")
    CodeBlock => buf.write_string("code-block")
    Quote => buf.write_string("quote")
    Custom(name) => {
      buf.write_string("custom:")
      write_digest_str(buf, name)
    }
  }
  buf.write_char('|')
  match part.title {
    None => buf.write_char('-')
    Some(t) => {
      buf.write_char('+')
      write_digest_str(buf, t)
    }
  }
  buf.write_char('|')
  match part.selector {
    TextSpan(r) => buf.write_string("span:\{r.start()}..\{r.end()}")
    Scheme(scheme, value) => {
      buf.write_string("scheme:")
      write_digest_str(buf, scheme.as_str())
      write_digest_str(buf, value)
    }
  }
  buf.write_char('\n')
  for child in part.parts {
    write_part_digest(buf, child)
  }
}

///|
/// Computes the deterministic digest of the key, kind, title, and selector of
/// every part in the outline, in outline order.
pub fn Outline::digest(self : Outline) -> OutlineDigest {
  let buf = StringBuilder()
  buf.write_string("outline:v1\n")
  for part in self.parts {
    write_part_digest(buf, part)
  }
  { value: @text.fingerprint(@text.document_text(buf.to_string())), }
}
