// Validated sync identifiers, portable product/intent URIs, semantic drift
// fingerprints, exact-byte concurrency digests, and canonical draft digests.
// Pure, zero-I/O, four-target.

///|
/// Normalizes Windows CRLF (`\r\n`) line endings to Unix LF (`\n`).
pub fn normalize_lf(text : String) -> String {
  text.replace_all(old="\r\n", new="\n")
}

///|
/// Computes FNV-1a 64-bit over raw bytes and formats it as 16 lowercase hex
/// characters.
fn fnv1a64_hex_bytes(bytes : Bytes) -> String {
  let mut hash : UInt64 = 0xcbf29ce484222325UL
  let prime : UInt64 = 0x100000001b3UL
  for b in bytes {
    hash = hash ^ b.to_uint64()
    hash = hash * prime
  }
  let digits = "0123456789abcdef"
  let sb = StringBuilder()
  for i = 15; i >= 0; i = i - 1 {
    let shift = i * 4
    let nibble = ((hash >> shift) & 0x0fUL).to_int()
    sb.write_char(digits.code_unit_at(nibble).to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
fn is_ascii_digit(ch : Char) -> Bool {
  ch >= '0' && ch <= '9'
}

///|
fn is_hex16_lower(text : String) -> Bool {
  if text.length() != 16 {
    return false
  }
  for ch in text {
    if !is_lower_hex(ch) {
      return false
    }
  }
  true
}

///|
fn parse_non_neg_decimal(text : String) -> Int32? {
  if text.is_empty() || text.length() > 9 {
    return None
  }
  if text.length() > 1 && text.has_prefix("0") {
    return None
  }
  let mut n = 0
  for ch in text {
    if !is_ascii_digit(ch) {
      return None
    }
    n = n * 10 + (ch.to_int() - '0'.to_int())
  }
  Some(n)
}

///|
/// Reason why a `SemanticFingerprint`, `ExactByteDigest`, or `DraftDigest`
/// failed parsing.
#derive(Eq, Debug)
pub(all) enum SyncDigestRule {
  MissingPrefix
  InvalidHex
  MissingLength
  InvalidLength
}

///|
pub extend SyncDigestRule with Eq::{equal, not_equal}

///|
pub extend SyncDigestRule with @debug.Debug::{to_repr}

///|
/// Parse error for `SemanticFingerprint`, `ExactByteDigest`, and `DraftDigest`.
#derive(Eq, Debug)
pub suberror SyncDigestError {
  InvalidSemanticFingerprint(input~ : String, rule~ : SyncDigestRule)
  InvalidExactByteDigest(input~ : String, rule~ : SyncDigestRule)
  InvalidDraftDigest(input~ : String, rule~ : SyncDigestRule)
}

///|
pub extend SyncDigestError with Eq::{equal, not_equal}

///|
pub extend SyncDigestError with @debug.Debug::{to_repr}

///|
/// Semantic content fingerprint (`fnv1a64:<16-lowercase-hex>`) computed over
/// LF-normalized UTF-8 text (excluding `x-intent-sync` on product intent
/// documents). Used strictly for drift classification.
#derive(Eq, Compare, Hash, Debug)
pub struct SemanticFingerprint {
  priv value : String
}

///|
pub extend SemanticFingerprint with Eq::{equal, not_equal}

///|
pub extend SemanticFingerprint with Compare::{compare}

///|
pub extend SemanticFingerprint with Hash::{hash_combine}

///|
pub extend SemanticFingerprint with @debug.Debug::{to_repr}

///|
/// Parses a validated `fnv1a64:<16-lowercase-hex>` semantic fingerprint.
pub fn SemanticFingerprint::SemanticFingerprint(
  text : String,
) -> SemanticFingerprint raise SyncDigestError {
  guard text.strip_prefix("fnv1a64:") is Some(rest) else {
    raise InvalidSemanticFingerprint(input=text, rule=MissingPrefix)
  }
  let hex = rest.to_owned()
  guard is_hex16_lower(hex) else {
    raise InvalidSemanticFingerprint(input=text, rule=InvalidHex)
  }
  { value: text, }
}

///|
/// Computes a `SemanticFingerprint` over LF-normalized UTF-8 text.
pub fn SemanticFingerprint::of_text(text : String) -> SemanticFingerprint {
  let normalized = normalize_lf(text)
  let hex = fnv1a64_hex_bytes(@utf8.encode(normalized))
  { value: "fnv1a64:\{hex}", }
}

///|
/// Computes a `SemanticFingerprint` for a product intent document after
/// LF-normalizing and stripping any `x-intent-sync` frontmatter block so
/// recording sync links never creates a hash cycle.
pub fn SemanticFingerprint::of_product_document(
  text : String,
) -> SemanticFingerprint {
  SemanticFingerprint::of_text(strip_intent_sync_frontmatter(text))
}

///|
/// Computes a `SemanticFingerprint` over a set of framework artifact files by
/// sorting `(DocumentPath, LF-normalized text)` pairs with NUL separators.
pub fn SemanticFingerprint::of_framework_files(
  files : ArrayView[(DocumentPath, String)],
) -> SemanticFingerprint {
  let sorted : Array[(DocumentPath, String)] = []
  for pair in files {
    sorted.push((pair.0, normalize_lf(pair.1)))
  }
  sorted.sort_by((a, b) => a.0.compare(b.0))
  let sb = StringBuilder()
  for pair in sorted {
    sb.write_string(pair.0.as_str())
    sb.write_char('\u{0000}')
    sb.write_string(pair.1)
    sb.write_char('\u{0000}')
  }
  let hex = fnv1a64_hex_bytes(@utf8.encode(sb.to_string()))
  { value: "fnv1a64:\{hex}", }
}

///|
/// Returns the canonical `fnv1a64:<16-hex>` string representation.
pub fn SemanticFingerprint::as_str(self : SemanticFingerprint) -> String {
  self.value
}

///|
pub impl Show for SemanticFingerprint with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Raw unnormalized byte digest (`fnv1a64:<16-lowercase-hex>:<byte-len>`) used
/// strictly for compare-and-swap concurrency verification. Includes
/// `x-intent-sync` metadata and exact CRLF/LF byte sequences.
#derive(Eq, Compare, Hash, Debug)
pub struct ExactByteDigest {
  priv value : String
  priv byte_len : Int32
}

///|
pub extend ExactByteDigest with Eq::{equal, not_equal}

///|
pub extend ExactByteDigest with Compare::{compare}

///|
pub extend ExactByteDigest with Hash::{hash_combine}

///|
pub extend ExactByteDigest with @debug.Debug::{to_repr}

///|
/// Parses a validated `fnv1a64:<16-lowercase-hex>:<byte-len>` digest.
pub fn ExactByteDigest::ExactByteDigest(
  text : String,
) -> ExactByteDigest raise SyncDigestError {
  guard text.strip_prefix("fnv1a64:") is Some(rest) else {
    raise InvalidExactByteDigest(input=text, rule=MissingPrefix)
  }
  let body = rest.to_owned()
  guard body.split_once(":") is Some((hex_view, len_view)) else {
    raise InvalidExactByteDigest(input=text, rule=MissingLength)
  }
  let hex = hex_view.to_owned()
  let len_str = len_view.to_owned()
  guard is_hex16_lower(hex) else {
    raise InvalidExactByteDigest(input=text, rule=InvalidHex)
  }
  guard parse_non_neg_decimal(len_str) is Some(byte_len) else {
    raise InvalidExactByteDigest(input=text, rule=InvalidLength)
  }
  { value: text, byte_len, }
}

///|
/// Computes an `ExactByteDigest` over raw unnormalized bytes without decoding
/// or normalizing line endings.
pub fn ExactByteDigest::of_bytes(bytes : Bytes) -> ExactByteDigest {
  let hex = fnv1a64_hex_bytes(bytes)
  let byte_len = bytes.length()
  { value: "fnv1a64:\{hex}:\{byte_len}", byte_len, }
}

///|
/// Computes an `ExactByteDigest` over exact raw UTF-8 bytes of `text`.
pub fn ExactByteDigest::of_utf8(text : String) -> ExactByteDigest {
  ExactByteDigest::of_bytes(@utf8.encode(text))
}

///|
/// Returns the canonical `fnv1a64:<16-hex>:<len>` string representation.
pub fn ExactByteDigest::as_str(self : ExactByteDigest) -> String {
  self.value
}

///|
/// Returns the exact raw byte count committed by this digest.
pub fn ExactByteDigest::byte_length(self : ExactByteDigest) -> Int32 {
  self.byte_len
}

///|
pub impl Show for ExactByteDigest with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Canonical reconcile draft digest (`fnv1a64:<16-lowercase-hex>:<byte-len>`)
/// committing to link identity, sorted planned file writes, sorted expected
/// exact-byte tokens, and normalized conflict resolutions.
#derive(Eq, Compare, Hash, Debug)
pub struct DraftDigest {
  priv value : String
}

///|
pub extend DraftDigest with Eq::{equal, not_equal}

///|
pub extend DraftDigest with Compare::{compare}

///|
pub extend DraftDigest with Hash::{hash_combine}

///|
pub extend DraftDigest with @debug.Debug::{to_repr}

///|
/// Parses a validated `fnv1a64:<16-lowercase-hex>:<byte-len>` draft digest.
pub fn DraftDigest::DraftDigest(
  text : String,
) -> DraftDigest raise SyncDigestError {
  guard text.strip_prefix("fnv1a64:") is Some(rest) else {
    raise InvalidDraftDigest(input=text, rule=MissingPrefix)
  }
  let body = rest.to_owned()
  guard body.split_once(":") is Some((hex_view, len_view)) else {
    raise InvalidDraftDigest(input=text, rule=MissingLength)
  }
  let hex = hex_view.to_owned()
  let len_str = len_view.to_owned()
  guard is_hex16_lower(hex) else {
    raise InvalidDraftDigest(input=text, rule=InvalidHex)
  }
  guard parse_non_neg_decimal(len_str) is Some(_) else {
    raise InvalidDraftDigest(input=text, rule=InvalidLength)
  }
  { value: text, }
}

///|
/// Returns the canonical `fnv1a64:<16-hex>:<len>` string representation.
pub fn DraftDigest::as_str(self : DraftDigest) -> String {
  self.value
}

///|
pub impl Show for DraftDigest with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Reason why a `ProductUrn` failed validation.
#derive(Eq, Debug)
pub(all) enum ProductUrnRule {
  MissingPrefix
  TooShort
  TooLong
  InvalidCharacter
}

///|
pub extend ProductUrnRule with Eq::{equal, not_equal}

///|
pub extend ProductUrnRule with @debug.Debug::{to_repr}

///|
/// Parse error for `ProductUrn`.
#derive(Eq, Debug)
pub suberror ProductUrnError {
  InvalidProductUrn(input~ : String, rule~ : ProductUrnRule)
}

///|
pub extend ProductUrnError with Eq::{equal, not_equal}

///|
pub extend ProductUrnError with @debug.Debug::{to_repr}

///|
/// Stable logical product URN (for example `urn:mc:product:billing`),
/// independent of absolute local checkout directory paths.
#derive(Eq, Compare, Hash, Debug)
pub struct ProductUrn {
  priv value : String
}

///|
pub extend ProductUrn with Eq::{equal, not_equal}

///|
pub extend ProductUrn with Compare::{compare}

///|
pub extend ProductUrn with Hash::{hash_combine}

///|
pub extend ProductUrn with @debug.Debug::{to_repr}

///|
/// Parses a validated logical product URN starting with `"urn:"`.
pub fn ProductUrn::ProductUrn(
  text : String,
) -> ProductUrn raise ProductUrnError {
  guard text.has_prefix("urn:") else {
    raise InvalidProductUrn(input=text, rule=MissingPrefix)
  }
  if text.length() < 6 {
    raise InvalidProductUrn(input=text, rule=TooShort)
  }
  if text.length() > 160 {
    raise InvalidProductUrn(input=text, rule=TooLong)
  }
  for ch in text {
    let ok = (ch >= 'a' && ch <= 'z') ||
      (ch >= '0' && ch <= '9') ||
      ch == ':' ||
      ch == '-' ||
      ch == '.' ||
      ch == '_'
    if !ok {
      raise InvalidProductUrn(input=text, rule=InvalidCharacter)
    }
  }
  { value: text, }
}

///|
/// Returns the product URN text.
pub fn ProductUrn::as_str(self : ProductUrn) -> String {
  self.value
}

///|
pub impl Show for ProductUrn with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Parse error for `IntentKey`.
#derive(Eq, Debug)
pub suberror IntentKeyError {
  InvalidIntentKey(input~ : String, rule~ : SlugRule)
}

///|
pub extend IntentKeyError with Eq::{equal, not_equal}

///|
pub extend IntentKeyError with @debug.Debug::{to_repr}

///|
/// Stable logical intent identifier within a product (for example
/// `"billing-alerts"`), 1..64 lowercase letters, digits, and single hyphens.
#derive(Eq, Compare, Hash, Debug)
pub struct IntentKey {
  priv value : String
}

///|
pub extend IntentKey with Eq::{equal, not_equal}

///|
pub extend IntentKey with Compare::{compare}

///|
pub extend IntentKey with Hash::{hash_combine}

///|
pub extend IntentKey with @debug.Debug::{to_repr}

///|
/// Parses a validated logical intent key (1..64 lowercase slug characters).
pub fn IntentKey::IntentKey(text : String) -> IntentKey raise IntentKeyError {
  if text.is_empty() {
    raise InvalidIntentKey(input=text, rule=Empty)
  }
  if text.length() > 64 {
    raise InvalidIntentKey(input=text, rule=TooLong)
  }
  let mut idx = 0
  let mut prev_dash = false
  for ch in text {
    if idx == 0 && !((ch >= 'a' && ch <= 'z') || (ch >= '0' && ch <= '9')) {
      raise InvalidIntentKey(input=text, rule=MustStartWithLowerLetter)
    }
    if !is_slug_char(ch) {
      raise InvalidIntentKey(input=text, rule=InvalidCharacter)
    }
    if ch == '-' {
      if prev_dash {
        raise InvalidIntentKey(input=text, rule=DoubleHyphen)
      }
      prev_dash = true
    } else {
      prev_dash = false
    }
    idx += 1
  }
  if prev_dash {
    raise InvalidIntentKey(input=text, rule=TrailingHyphen)
  }
  { value: text, }
}

///|
/// Derives a valid `IntentKey` from arbitrary label text.
pub fn IntentKey::from_label(label : String) -> IntentKey {
  { value: slugify_label(label), }
}

///|
/// Returns the intent key text.
pub fn IntentKey::as_str(self : IntentKey) -> String {
  self.value
}

///|
pub impl Show for IntentKey with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Parse error for `WorkspaceKey`.
#derive(Eq, Debug)
pub suberror WorkspaceKeyError {
  InvalidWorkspaceKey(input~ : String, rule~ : IntentTitleRule)
}

///|
pub extend WorkspaceKeyError with Eq::{equal, not_equal}

///|
pub extend WorkspaceKeyError with @debug.Debug::{to_repr}

///|
/// Stable logical target workspace identifier (name or workspace URN) recorded
/// in `x-intent-sync` and resolved through Mission Control's workspace table.
#derive(Eq, Compare, Hash, Debug)
pub struct WorkspaceKey {
  priv value : String
}

///|
pub extend WorkspaceKey with Eq::{equal, not_equal}

///|
pub extend WorkspaceKey with Compare::{compare}

///|
pub extend WorkspaceKey with Hash::{hash_combine}

///|
pub extend WorkspaceKey with @debug.Debug::{to_repr}

///|
/// Parses a trimmed single-line workspace identifier (1..160 chars, no control
/// characters).
pub fn WorkspaceKey::WorkspaceKey(
  raw : String,
) -> WorkspaceKey raise WorkspaceKeyError {
  for ch in raw {
    let cp = ch.to_int()
    if cp < 0x20 || cp == 0x7F {
      raise InvalidWorkspaceKey(input=raw, rule=ControlCharacter)
    }
  }
  let trimmed = raw.trim(chars=" ").to_owned()
  if trimmed.is_empty() {
    raise InvalidWorkspaceKey(input=raw, rule=Empty)
  }
  if trimmed.length() > 160 {
    raise InvalidWorkspaceKey(input=raw, rule=TooLong)
  }
  { value: trimmed, }
}

///|
/// Returns the normalized workspace key text.
pub fn WorkspaceKey::as_str(self : WorkspaceKey) -> String {
  self.value
}

///|
pub impl Show for WorkspaceKey with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Reason why a `PortableIntentUri` failed parsing.
#derive(Eq, Debug)
pub(all) enum PortableIntentUriRule {
  MissingScheme
  MissingPathQuery
  MissingIntentSegment
  InvalidProductUrn
  InvalidIntentKey
  InvalidPercentEncoding
  InvalidDocumentPath
}

///|
pub extend PortableIntentUriRule with Eq::{equal, not_equal}

///|
pub extend PortableIntentUriRule with @debug.Debug::{to_repr}

///|
/// Parse error for `PortableIntentUri`.
#derive(Eq, Debug)
pub suberror PortableIntentUriError {
  InvalidPortableIntentUri(input~ : String, rule~ : PortableIntentUriRule)
}

///|
pub extend PortableIntentUriError with Eq::{equal, not_equal}

///|
pub extend PortableIntentUriError with @debug.Debug::{to_repr}

///|
fn is_uri_unreserved(byte : Byte) -> Bool {
  let v = byte.to_int()
  (v >= 'A'.to_int() && v <= 'Z'.to_int()) ||
  (v >= 'a'.to_int() && v <= 'z'.to_int()) ||
  (v >= '0'.to_int() && v <= '9'.to_int()) ||
  v == '-'.to_int() ||
  v == '.'.to_int() ||
  v == '_'.to_int() ||
  v == '~'.to_int()
}

///|
fn percent_encode_path(text : String) -> String {
  let digits = "0123456789ABCDEF"
  let sb = StringBuilder()
  for b in @utf8.encode(text) {
    if is_uri_unreserved(b) {
      sb.write_char(b.to_int().unsafe_to_char())
    } else {
      let hi = (b.to_int() >> 4) & 0x0f
      let lo = b.to_int() & 0x0f
      sb.write_char('%')
      sb.write_char(digits.code_unit_at(hi).to_int().unsafe_to_char())
      sb.write_char(digits.code_unit_at(lo).to_int().unsafe_to_char())
    }
  }
  sb.to_string()
}

///|
fn hex_nibble(ch : Char) -> Int32? {
  if ch >= '0' && ch <= '9' {
    Some(ch.to_int() - '0'.to_int())
  } else if ch >= 'a' && ch <= 'f' {
    Some(ch.to_int() - 'a'.to_int() + 10)
  } else if ch >= 'A' && ch <= 'F' {
    Some(ch.to_int() - 'A'.to_int() + 10)
  } else {
    None
  }
}

///|
fn percent_decode_utf8(text : String) -> String? {
  let out : Array[Byte] = []
  let chars = text.to_array()
  let mut i = 0
  while i < chars.length() {
    if chars[i] == '%' {
      if i + 2 >= chars.length() {
        return None
      }
      guard hex_nibble(chars[i + 1]) is Some(hi) &&
        hex_nibble(chars[i + 2]) is Some(lo) else {
        return None
      }
      out.push(((hi << 4) | lo).to_byte())
      i += 3
    } else {
      for b in @utf8.encode(chars[i].to_string()) {
        out.push(b)
      }
      i += 1
    }
  }
  let bytes = Bytes::from_array(out)
  Some(@utf8.decode(bytes[:])) catch {
    _ => None
  }
}

///|
/// Portable cross-workspace product intent URI:
/// `mc-intent:<product_urn>/<intent_id>?path=<percent-encoded-bundle-rel-path>`.
#derive(Eq, Compare, Hash, Debug)
pub struct PortableIntentUri {
  priv product_urn : ProductUrn
  priv intent_id : IntentKey
  priv path : DocumentPath
  priv rendered : String
}

///|
pub extend PortableIntentUri with Eq::{equal, not_equal}

///|
pub extend PortableIntentUri with Compare::{compare}

///|
pub extend PortableIntentUri with Hash::{hash_combine}

///|
pub extend PortableIntentUri with @debug.Debug::{to_repr}

///|
/// Builds a canonical `PortableIntentUri` from validated components.
pub fn PortableIntentUri::build(
  product_urn~ : ProductUrn,
  intent_id~ : IntentKey,
  path~ : DocumentPath,
) -> PortableIntentUri {
  let encoded = percent_encode_path(path.as_str())
  let rendered = "mc-intent:\{product_urn.as_str()}/\{intent_id.as_str()}?path=\{encoded}"
  { product_urn, intent_id, path, rendered, }
}

///|
/// Parses a `mc-intent:<product_urn>/<intent_id>?path=<bundle-rel-path>` URI.
pub fn PortableIntentUri::PortableIntentUri(
  text : String,
) -> PortableIntentUri raise PortableIntentUriError {
  guard text.strip_prefix("mc-intent:") is Some(rest_view) else {
    raise InvalidPortableIntentUri(input=text, rule=MissingScheme)
  }
  let rest = rest_view.to_owned()
  guard rest.split_once("?path=") is Some((head_view, raw_path_view)) else {
    raise InvalidPortableIntentUri(input=text, rule=MissingPathQuery)
  }
  let head = head_view.to_owned()
  let raw_path = raw_path_view.to_owned()
  guard head.rev_find("/") is Some(slash_idx) &&
    slash_idx > 0 &&
    slash_idx + 1 < head.length() else {
    raise InvalidPortableIntentUri(input=text, rule=MissingIntentSegment)
  }
  let raw_urn = head[:slash_idx].to_owned()
  let raw_intent = head[slash_idx + 1:].to_owned()
  let product_urn = ProductUrn(raw_urn) catch {
    _ => raise InvalidPortableIntentUri(input=text, rule=InvalidProductUrn)
  }
  let intent_id = IntentKey(raw_intent) catch {
    _ => raise InvalidPortableIntentUri(input=text, rule=InvalidIntentKey)
  }
  guard percent_decode_utf8(raw_path) is Some(decoded_path) else {
    raise InvalidPortableIntentUri(input=text, rule=InvalidPercentEncoding)
  }
  let path = DocumentPath(decoded_path) catch {
    _ => raise InvalidPortableIntentUri(input=text, rule=InvalidDocumentPath)
  }
  PortableIntentUri::build(product_urn~, intent_id~, path~)
}

///|
/// Logical product URN carried by this URI.
pub fn PortableIntentUri::product_urn(self : PortableIntentUri) -> ProductUrn {
  self.product_urn
}

///|
/// Logical intent identifier carried by this URI.
pub fn PortableIntentUri::intent_id(self : PortableIntentUri) -> IntentKey {
  self.intent_id
}

///|
/// Bundle-relative document path carried by this URI.
pub fn PortableIntentUri::path(self : PortableIntentUri) -> DocumentPath {
  self.path
}

///|
/// Canonical rendered URI string.
pub fn PortableIntentUri::as_str(self : PortableIntentUri) -> String {
  self.rendered
}

///|
pub impl Show for PortableIntentUri with fn output(self, logger) {
  logger.write_string(self.rendered)
}
