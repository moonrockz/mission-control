// ULIDs and the identifiers of resources, comments and events. Pure, zero-I/O,
// four-target.

///|
/// The Crockford base 32 alphabet of a ULID, in lower case.
let ulid_alphabet : String = "0123456789abcdefghjkmnpqrstvwxyz"

///|
/// The largest time of a ULID: 48 bits.
const MAX_ULID_TIME : Int64 = 281474976710655L

///|
/// The largest value of the upper 16 bits of the random part of a ULID.
const MAX_RANDOM_HIGH : UInt64 = 0xFFFFUL

///|
/// The rule that the text of a ULID broke.
#derive(Eq, Debug)
pub(all) enum UlidRule {
  /// The text does not have 26 characters.
  WrongLength
  /// The text has a character that is not in the lower-case Crockford
  /// alphabet `0123456789abcdefghjkmnpqrstvwxyz`.
  InvalidCharacter
  /// The first character is larger than `7`, so the time has more than 48
  /// bits.
  TooLarge
}

///|
pub extend UlidRule with Eq::{equal, not_equal}

///|
pub extend UlidRule with @debug.Debug::{to_repr}

///|
/// A ULID: a 48-bit time in milliseconds and an 80-bit random part. Its text
/// has 26 lower-case characters, and it sorts as its text sorts.
#derive(Eq, Compare, Hash, Debug)
pub struct Ulid {
  priv time : Int64
  priv random_high : UInt64
  priv random_low : UInt64
}

///|
pub extend Ulid with Eq::{equal, not_equal}

///|
pub extend Ulid with Compare::{compare}

///|
pub extend Ulid with Hash::{hash_combine}

///|
pub extend Ulid with @debug.Debug::{to_repr}

///|
/// The text of the ULID: 26 lower-case characters.
pub fn Ulid::to_text(self : Ulid) -> String {
  let buf = StringBuilder(capacity=26)
  let time = self.time.reinterpret_as_uint64()
  for index = 9; index >= 0; index = index - 1 {
    buf.write_char(ulid_char(time >> (index * 5)))
  }
  // The random part has 80 bits: 16 characters. The upper 16 bits are in
  // `random_high`, the lower 64 bits in `random_low`.
  for index = 15; index >= 0; index = index - 1 {
    let shift = index * 5
    let value = if shift >= 64 {
      self.random_high >> (shift - 64)
    } else if shift + 5 > 64 {
      (self.random_low >> shift) | (self.random_high << (64 - shift))
    } else {
      self.random_low >> shift
    }
    buf.write_char(ulid_char(value))
  }
  buf.to_string()
}

///|
fn ulid_char(value : UInt64) -> Char {
  ulid_alphabet
  .code_unit_at((value & 0x1FUL).to_int())
  .to_int()
  .unsafe_to_char()
}

///|
fn ulid_digit(unit : UInt16) -> UInt64? {
  for index in 0..<32 {
    if ulid_alphabet.code_unit_at(index) == unit {
      return Some(index.to_uint64())
    }
  }
  None
}

///|
/// Parses the text of a ULID, or gives the rule that it broke.
fn parse_ulid(text : StringView) -> Result[Ulid, UlidRule] {
  if text.length() != 26 {
    return Err(WrongLength)
  }
  let digits : Array[UInt64] = []
  for unit in text.code_units() {
    match ulid_digit(unit) {
      Some(digit) => digits.push(digit)
      None => return Err(InvalidCharacter)
    }
  }
  if digits[0] > 7UL {
    return Err(TooLarge)
  }
  let time = digits[:10].fold(init=0UL, (acc, digit) => (acc << 5) | digit)
  // 16 characters of 5 bits give the 80 bits of the random part.
  let mut high = 0UL
  let mut low = 0UL
  for digit in digits[10:] {
    high = ((high << 5) | (low >> 59)) & MAX_RANDOM_HIGH
    low = (low << 5) | digit
  }
  Ok({ time: time.reinterpret_as_int64(), random_high: high, random_low: low, })
}

///|
/// The time of the ULID, in milliseconds since 1970-01-01T00:00:00Z.
pub fn Ulid::time(self : Ulid) -> Int64 {
  self.time
}

///|
/// The kind of an identifier: the part of its URN before the ULID.
#derive(Eq, Debug)
pub(all) enum IdKind {
  /// `urn:mc:res:`
  ResourceKind
  /// `urn:mc:comment:`
  CommentKind
  /// `urn:mc:event:`
  EventKind
}

///|
pub extend IdKind with Eq::{equal, not_equal}

///|
pub extend IdKind with @debug.Debug::{to_repr}

///|
fn IdKind::prefix(self : IdKind) -> String {
  match self {
    ResourceKind => "urn:mc:res:"
    CommentKind => "urn:mc:comment:"
    EventKind => "urn:mc:event:"
  }
}

///|
/// The rule that the text of an identifier broke.
#derive(Eq, Debug)
pub(all) enum IdRule {
  /// The text does not start with the URN prefix of its kind.
  WrongPrefix
  /// The ULID after the prefix broke a rule.
  InvalidUlid(UlidRule)
}

///|
pub extend IdRule with Eq::{equal, not_equal}

///|
pub extend IdRule with @debug.Debug::{to_repr}

///|
/// The text of an identifier broke a rule.
#derive(Eq, Debug)
pub suberror IdError {
  InvalidId(input~ : String, kind~ : IdKind, rule~ : IdRule)
}

///|
pub extend IdError with Eq::{equal, not_equal}

///|
pub extend IdError with @debug.Debug::{to_repr}

///|
fn parse_id(text : String, kind : IdKind) -> Ulid raise IdError {
  let prefix = kind.prefix()
  guard text.has_prefix(prefix) else {
    raise InvalidId(input=text, kind~, rule=WrongPrefix)
  }
  match parse_ulid(text[prefix.length():]) {
    Ok(ulid) => ulid
    Err(rule) => raise InvalidId(input=text, kind~, rule=InvalidUlid(rule))
  }
}

///|
/// The identifier of a resource: `urn:mc:res:<ulid>`. A document gets it one
/// time, with its first comment, and it never comes from a path.
#derive(Eq, Compare, Hash, Debug)
pub struct ResourceId {
  priv ulid : Ulid
}

///|
pub extend ResourceId with Eq::{equal, not_equal}

///|
pub extend ResourceId with Compare::{compare}

///|
pub extend ResourceId with Hash::{hash_combine}

///|
pub extend ResourceId with @debug.Debug::{to_repr}

///|
/// Parses `urn:mc:res:<ulid>`.
pub fn ResourceId::ResourceId(text : String) -> ResourceId raise IdError {
  { ulid: parse_id(text, ResourceKind), }
}

///|
/// The resource identifier with the ULID `ulid`.
pub fn ResourceId::of_ulid(ulid : Ulid) -> ResourceId {
  { ulid, }
}

///|
/// The ULID of the identifier.
pub fn ResourceId::ulid(self : ResourceId) -> Ulid {
  self.ulid
}

///|
/// The text of the identifier.
pub fn ResourceId::to_text(self : ResourceId) -> String {
  ResourceKind.prefix() + self.ulid.to_text()
}

///|
pub impl Show for ResourceId with fn output(self, logger) {
  logger.write_string(self.to_text())
}

///|
/// The identifier of a comment: `urn:mc:comment:<ulid>`.
#derive(Eq, Compare, Hash, Debug)
pub struct CommentId {
  priv ulid : Ulid
}

///|
pub extend CommentId with Eq::{equal, not_equal}

///|
pub extend CommentId with Compare::{compare}

///|
pub extend CommentId with Hash::{hash_combine}

///|
pub extend CommentId with @debug.Debug::{to_repr}

///|
/// Parses `urn:mc:comment:<ulid>`.
pub fn CommentId::CommentId(text : String) -> CommentId raise IdError {
  { ulid: parse_id(text, CommentKind), }
}

///|
/// The comment identifier with the ULID `ulid`.
pub fn CommentId::of_ulid(ulid : Ulid) -> CommentId {
  { ulid, }
}

///|
/// The ULID of the identifier.
pub fn CommentId::ulid(self : CommentId) -> Ulid {
  self.ulid
}

///|
/// The text of the identifier.
pub fn CommentId::to_text(self : CommentId) -> String {
  CommentKind.prefix() + self.ulid.to_text()
}

///|
pub impl Show for CommentId with fn output(self, logger) {
  logger.write_string(self.to_text())
}

///|
/// The identifier of an event of a log: `urn:mc:event:<ulid>`. The order of
/// the events of a log is the order of their identifiers.
#derive(Eq, Compare, Hash, Debug)
pub struct EventId {
  priv ulid : Ulid
}

///|
pub extend EventId with Eq::{equal, not_equal}

///|
pub extend EventId with Compare::{compare}

///|
pub extend EventId with Hash::{hash_combine}

///|
pub extend EventId with @debug.Debug::{to_repr}

///|
/// Parses `urn:mc:event:<ulid>`.
pub fn EventId::EventId(text : String) -> EventId raise IdError {
  { ulid: parse_id(text, EventKind), }
}

///|
/// The event identifier with the ULID `ulid`.
pub fn EventId::of_ulid(ulid : Ulid) -> EventId {
  { ulid, }
}

///|
/// The ULID of the identifier.
pub fn EventId::ulid(self : EventId) -> Ulid {
  self.ulid
}

///|
/// The text of the identifier.
pub fn EventId::to_text(self : EventId) -> String {
  EventKind.prefix() + self.ulid.to_text()
}

///|
pub impl Show for EventId with fn output(self, logger) {
  logger.write_string(self.to_text())
}

///|
/// The 80 random bits of a new ULID, from a source of random bytes.
#derive(Eq, Debug)
pub struct RandomBits {
  priv high : UInt64
  priv low : UInt64
}

///|
pub extend RandomBits with Eq::{equal, not_equal}

///|
pub extend RandomBits with @debug.Debug::{to_repr}

///|
/// The random bits in the first 10 bytes of `bytes`. A shorter input gives
/// zero bytes for the bytes that it does not have, so give at least 10 random
/// bytes.
pub fn RandomBits::of_bytes(bytes : BytesView) -> RandomBits {
  let byte = (index : Int32) => {
    if index < bytes.length() {
      bytes[index].to_uint64()
    } else {
      0UL
    }
  }
  let high = (byte(0) << 8) | byte(1)
  let low = (2)
    .until(10)
    .fold(init=0UL, (acc, index) => (acc << 8) | byte(index))
  { high, low, }
}

///|
/// The identifier source cannot give the next identifier.
#derive(Eq, Debug)
pub suberror IdSourceError {
  /// The clock gave a time that is less than 0 or that has more than 48 bits.
  ClockOutOfRange(time~ : Int64)
  /// The last identifier has the largest random part, so no identifier with
  /// its time is larger than it.
  RandomOverflow(last~ : Ulid)
}

///|
pub extend IdSourceError with Eq::{equal, not_equal}

///|
pub extend IdSourceError with @debug.Debug::{to_repr}

///|
/// The next ULID after `last`, from the time `now` of a clock in milliseconds
/// and the random bits `random`.
///
/// The result is always larger than `last`. When `now` is after the time of
/// `last`, the result has the time `now` and the bits `random`. Otherwise, as
/// the ULID specification describes for one millisecond, it has the time of
/// `last` and the random part of `last` plus one. This also applies when the
/// clock gives an earlier time than `last`. When the random part of `last` is
/// at its largest value, the result is the error `RandomOverflow`.
pub fn next_ulid(
  last~ : Ulid?,
  now~ : Int64,
  random~ : RandomBits,
) -> Ulid raise IdSourceError {
  if now < 0L || now > MAX_ULID_TIME {
    raise ClockOutOfRange(time=now)
  }
  match last {
    Some(last) if now <= last.time =>
      if last.random_low == 0xFFFFFFFFFFFFFFFFUL {
        if last.random_high == MAX_RANDOM_HIGH {
          raise RandomOverflow(last~)
        }
        {
          time: last.time,
          random_high: last.random_high + 1UL,
          random_low: 0UL,
        }
      } else {
        { ..last, random_low: last.random_low + 1UL, }
      }
    _ => { time: now, random_high: random.high, random_low: random.low, }
  }
}
