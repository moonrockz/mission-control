// The values of an event: its actor, its time, a path in the workspace and the
// text of a comment.

///|
/// The rule that the text of an actor broke.
#derive(Eq, Debug)
pub(all) enum ActorRule {
  /// The text has no `:` between the scheme and the identifier.
  MissingSeparator
  /// The scheme is empty, or it does not start with `a`-`z`, or it has a
  /// character that is not `a`-`z`, `0`-`9`, `+`, `-` or `.`.
  InvalidScheme
  /// The identifier after the scheme is empty.
  EmptyId
  /// `@rdf.Iri` refuses the text, for example for a space, `<` or `^`.
  NotAnIri
}

///|
pub extend ActorRule with Eq::{equal, not_equal}

///|
pub extend ActorRule with @debug.Debug::{to_repr}

///|
/// The text of an actor broke a rule.
#derive(Eq, Debug)
pub suberror ActorError {
  InvalidActor(input~ : String, rule~ : ActorRule)
}

///|
pub extend ActorError with Eq::{equal, not_equal}

///|
pub extend ActorError with @debug.Debug::{to_repr}

///|
/// Who caused an event, in the form `<scheme>:<id>` that OKF uses, such as
/// `human:ana@example.org`.
///
/// The text is also an IRI that `@rdf.Iri` accepts, so the RDF projection of a
/// comment (`to_dataset`) can use the actor as an IRI. OKF accepts characters such
/// as `<`, `^` and `\` in an identifier, and this type refuses them.
#derive(Eq, Compare, Hash, Debug)
pub struct Actor {
  priv iri : @rdf.Iri
}

///|
pub extend Actor with Eq::{equal, not_equal}

///|
pub extend Actor with Compare::{compare}

///|
pub extend Actor with Hash::{hash_combine}

///|
pub extend Actor with @debug.Debug::{to_repr}

///|
/// Parses the text of an actor.
pub fn Actor::Actor(text : String) -> Actor raise ActorError {
  guard text.find(":") is Some(colon) else {
    raise InvalidActor(input=text, rule=MissingSeparator)
  }
  let scheme = text.unsafe_substring(start=0, end=colon)
  let valid_scheme = scheme.length() > 0 &&
    scheme.code_unit_at(0) >= 'a' &&
    scheme.code_unit_at(0) <= 'z' &&
    scheme
    .iter()
    .all(ch => {
      (ch >= 'a' && ch <= 'z') ||
      (ch >= '0' && ch <= '9') ||
      ch == '+' ||
      ch == '-' ||
      ch == '.'
    })
  if !valid_scheme {
    raise InvalidActor(input=text, rule=InvalidScheme)
  }
  if colon + 1 >= text.length() {
    raise InvalidActor(input=text, rule=EmptyId)
  }
  let iri = @rdf.Iri(text) catch {
    _ => raise InvalidActor(input=text, rule=NotAnIri)
  }
  { iri, }
}

///|
/// The actor of a person who has no valid address: `human:local`.
pub fn Actor::local_human() -> Actor {
  {
    iri: @rdf.Iri("human:local") catch {
      _ => abort("human:local is an IRI")
    },
  }
}

///|
/// The text of the actor.
pub fn Actor::to_text(self : Actor) -> String {
  self.iri.as_str()
}

///|
/// The actor as an IRI.
pub fn Actor::iri(self : Actor) -> @rdf.Iri {
  self.iri
}

///|
pub impl Show for Actor with fn output(self, logger) {
  logger.write_string(self.to_text())
}

///|
/// The text of a time broke the form `YYYY-MM-DDTHH:MM:SS.mmmZ`, or a time is
/// outside the years 0000 to 9999.
#derive(Eq, Debug)
pub suberror TimestampError {
  InvalidTimestamp(input~ : String)
}

///|
pub extend TimestampError with Eq::{equal, not_equal}

///|
pub extend TimestampError with @debug.Debug::{to_repr}

///|
/// A time in UTC with milliseconds, in the RFC 3339 form
/// `YYYY-MM-DDTHH:MM:SS.mmmZ`, such as `2026-12-06T14:03:11.250Z`.
#derive(Eq, Compare, Hash, Debug)
pub struct Timestamp {
  /// Milliseconds since 1970-01-01T00:00:00Z.
  priv unix_ms : Int64
}

///|
pub extend Timestamp with Eq::{equal, not_equal}

///|
pub extend Timestamp with Compare::{compare}

///|
pub extend Timestamp with Hash::{hash_combine}

///|
pub extend Timestamp with @debug.Debug::{to_repr}

///|
/// The number of days from 1970-01-01 to the date, in the proleptic Gregorian
/// calendar.
fn days_from_civil(year : Int64, month : Int64, day : Int64) -> Int64 {
  let y = if month <= 2L { year - 1L } else { year }
  let era = (if y >= 0L { y } else { y - 399L }) / 400L
  let yoe = y - era * 400L
  let mp = (month + 9L) % 12L
  let doy = (153L * mp + 2L) / 5L + day - 1L
  let doe = yoe * 365L + yoe / 4L - yoe / 100L + doy
  era * 146097L + doe - 719468L
}

///|
/// The date of the day `days` after 1970-01-01.
fn civil_from_days(days : Int64) -> (Int64, Int64, Int64) {
  let z = days + 719468L
  let era = (if z >= 0L { z } else { z - 146096L }) / 146097L
  let doe = z - era * 146097L
  let yoe = (doe - doe / 1460L + doe / 36524L - doe / 146096L) / 365L
  let y = yoe + era * 400L
  let doy = doe - (365L * yoe + yoe / 4L - yoe / 100L)
  let mp = (5L * doy + 2L) / 153L
  let d = doy - (153L * mp + 2L) / 5L + 1L
  let m = if mp < 10L { mp + 3L } else { mp - 9L }
  (if m <= 2L { y + 1L } else { y }, m, d)
}

///|
fn days_in_month(year : Int64, month : Int64) -> Int64 {
  match month {
    2L =>
      if (year % 4L == 0L && year % 100L != 0L) || year % 400L == 0L {
        29L
      } else {
        28L
      }
    4L | 6L | 9L | 11L => 30L
    _ => 31L
  }
}

///|
/// The earliest time that the form can write: 0000-01-01T00:00:00.000Z.
let min_unix_ms : Int64 = days_from_civil(0L, 1L, 1L) * 86400000L

///|
/// The latest time that the form can write: 9999-12-31T23:59:59.999Z.
let max_unix_ms : Int64 = days_from_civil(9999L, 12L, 31L) * 86400000L +
  86399999L

///|
/// The time `unix_ms` milliseconds after 1970-01-01T00:00:00Z.
pub fn Timestamp::of_unix_ms(unix_ms : Int64) -> Timestamp raise TimestampError {
  if unix_ms < min_unix_ms || unix_ms > max_unix_ms {
    raise InvalidTimestamp(input=unix_ms.to_string())
  }
  { unix_ms, }
}

///|
/// Parses a time in the form `YYYY-MM-DDTHH:MM:SS.mmmZ`.
pub fn Timestamp::Timestamp(text : String) -> Timestamp raise TimestampError {
  // The positions of the digits and of the separators of the form.
  let form = "dddd-dd-ddTdd:dd:dd.dddZ"
  if text.length() != form.length() {
    raise InvalidTimestamp(input=text)
  }
  for index in 0..<form.length() {
    let expected = form.code_unit_at(index)
    let unit = text.code_unit_at(index)
    let valid = if expected == 'd' {
      unit >= '0' && unit <= '9'
    } else {
      unit == expected
    }
    if !valid {
      raise InvalidTimestamp(input=text)
    }
  }
  let number = (start : Int32, end : Int32) => {
    let mut value = 0L
    for index in start..<end {
      value = value * 10L + (text.code_unit_at(index).to_int() - '0').to_int64()
    }
    value
  }
  let year = number(0, 4)
  let month = number(5, 7)
  let day = number(8, 10)
  let hour = number(11, 13)
  let minute = number(14, 16)
  let second = number(17, 19)
  let milli = number(20, 23)
  if month < 1L ||
    month > 12L ||
    day < 1L ||
    day > days_in_month(year, month) ||
    hour > 23L ||
    minute > 59L ||
    second > 59L {
    raise InvalidTimestamp(input=text)
  }
  let days = days_from_civil(year, month, day)
  {
    unix_ms: days * 86400000L +
    hour * 3600000L +
    minute * 60000L +
    second * 1000L +
    milli,
  }
}

///|
/// Milliseconds since 1970-01-01T00:00:00Z.
pub fn Timestamp::unix_ms(self : Timestamp) -> Int64 {
  self.unix_ms
}

///|
/// The number of the day in UTC: days since 1970-01-01.
pub fn Timestamp::utc_day(self : Timestamp) -> Int64 {
  let ms = self.unix_ms
  (if ms >= 0L { ms } else { ms - 86399999L }) / 86400000L
}

///|
/// The number of the day `YYYY-MM-DD` (days since 1970-01-01), or `None` when
/// the text is not a valid date in that form.
pub fn day_of_date(text : StringView) -> Int64? {
  guard text.length() == 10 && text[4:5] == "-" && text[7:8] == "-" else {
    return None
  }
  let digits = (view : StringView) => {
    let mut value = 0L
    for unit in view.code_units() {
      guard unit >= '0' && unit <= '9' else { return None }
      value = value * 10L + (unit.to_int() - '0').to_int64()
    }
    Some(value)
  }
  guard digits(text[0:4]) is Some(year) &&
    digits(text[5:7]) is Some(month) &&
    digits(text[8:10]) is Some(day) else {
    return None
  }
  guard month >= 1L &&
    month <= 12L &&
    day >= 1L &&
    day <= days_in_month(year, month) else {
    return None
  }
  Some(days_from_civil(year, month, day))
}

///|
/// The text of the time in the form `YYYY-MM-DDTHH:MM:SS.mmmZ`.
pub fn Timestamp::to_text(self : Timestamp) -> String {
  let day = self.utc_day()
  let rest = self.unix_ms - day * 86400000L
  let (year, month, date) = civil_from_days(day)
  let pad = (value : Int64, width : Int32) => {
    let text = value.to_string()
    "0".repeat(width - text.length()) + text
  }
  "\{pad(year, 4)}-\{pad(month, 2)}-\{pad(date, 2)}T\{pad(rest / 3600000L, 2)}:\{pad(rest / 60000L % 60L, 2)}:\{pad(rest / 1000L % 60L, 2)}.\{pad(rest % 1000L, 3)}Z"
}

///|
pub impl Show for Timestamp with fn output(self, logger) {
  logger.write_string(self.to_text())
}

///|
/// The rule that a path in the workspace broke.
#derive(Eq, Debug)
pub(all) enum PathRule {
  /// The path is empty.
  EmptyPath
  /// The path starts with `/` or has an empty segment, such as `a//b` or
  /// `a/`.
  EmptySegment
  /// A segment is `.` or `..`.
  DotSegment
  /// The path has a `\`, a `:` or a control character.
  InvalidCharacter
}

///|
pub extend PathRule with Eq::{equal, not_equal}

///|
pub extend PathRule with @debug.Debug::{to_repr}

///|
/// A path in the workspace broke a rule.
#derive(Eq, Debug)
pub suberror PathError {
  InvalidPath(input~ : String, rule~ : PathRule)
}

///|
pub extend PathError with Eq::{equal, not_equal}

///|
pub extend PathError with @debug.Debug::{to_repr}

///|
/// A path of a file relative to the root of a workspace, with `/` between its
/// segments, such as `openspec/changes/add-thing/proposal.md`. It is the same
/// on each system.
///
/// The type does not know if the file exists or if the path has the spelling
/// of the file system. The server checks that. Paths are ordered by their text
/// in lexicographic order, so `b/a.md` comes before `bb.md`.
#derive(Eq, Hash, Debug)
pub struct WorkspacePath {
  priv text : String
}

///|
pub extend WorkspacePath with Eq::{equal, not_equal}

///|
pub impl Compare for WorkspacePath with fn compare(self, other) {
  self.text.lexical_compare(other.text)
}

///|
pub extend WorkspacePath with Compare::{compare}

///|
pub extend WorkspacePath with Hash::{hash_combine}

///|
pub extend WorkspacePath with @debug.Debug::{to_repr}

///|
/// Parses a path relative to the root of a workspace.
pub fn WorkspacePath::WorkspacePath(
  text : String,
) -> WorkspacePath raise PathError {
  if text.is_empty() {
    raise InvalidPath(input=text, rule=EmptyPath)
  }
  for ch in text {
    if ch == '\\' || ch == ':' || ch.to_int() < 0x20 || ch.to_int() == 0x7F {
      raise InvalidPath(input=text, rule=InvalidCharacter)
    }
  }
  for segment in text.split("/") {
    if segment.is_empty() {
      raise InvalidPath(input=text, rule=EmptySegment)
    }
    if segment == "." || segment == ".." {
      raise InvalidPath(input=text, rule=DotSegment)
    }
  }
  { text, }
}

///|
/// The text of the path.
pub fn WorkspacePath::to_text(self : WorkspacePath) -> String {
  self.text
}

///|
/// The segments of the path.
pub fn WorkspacePath::segments(self : WorkspacePath) -> Array[String] {
  self.text.split("/").map(segment => segment.to_owned()).to_array()
}

///|
/// The extension of the last segment, with its `.`, such as `.md`, or the
/// empty text when the last segment has no `.` after its first character.
pub fn WorkspacePath::extension(self : WorkspacePath) -> String {
  let segments = self.segments()
  let name = segments[segments.length() - 1]
  match name.rev_find(".") {
    Some(index) if index > 0 =>
      name.unsafe_substring(start=index, end=name.length())
    _ => ""
  }
}

///|
/// The extension of the last segment in ASCII lower case, such as `.md` for
/// `Guide.MD`. Two paths have the same extension when their keys are equal, so
/// a change of only the case of the extension does not change the kind of the
/// file. A letter outside ASCII keeps its case, on each system.
pub fn WorkspacePath::extension_key(self : WorkspacePath) -> String {
  let buf = StringBuilder()
  for ch in self.extension() {
    if ch >= 'A' && ch <= 'Z' {
      buf.write_char((ch.to_int() + 32).unsafe_to_char())
    } else {
      buf.write_char(ch)
    }
  }
  buf.to_string()
}

///|
/// The path `child` in the folder of this path.
pub fn WorkspacePath::join(
  self : WorkspacePath,
  child : String,
) -> WorkspacePath raise PathError {
  WorkspacePath(self.text + "/" + child)
}

///|
pub impl Show for WorkspacePath with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// The largest number of bytes in UTF-8 of the text of a comment: 16 KiB.
pub let max_body_bytes : Int32 = 16384

///|
/// The rule that the text of a comment broke.
#derive(Eq, Debug)
pub(all) enum BodyRule {
  /// The text has only white space, or it is empty.
  Blank
  /// The text has more than 16384 bytes in UTF-8.
  TooLarge
}

///|
pub extend BodyRule with Eq::{equal, not_equal}

///|
pub extend BodyRule with @debug.Debug::{to_repr}

///|
/// The text of a comment broke a rule.
#derive(Eq, Debug)
pub suberror BodyError {
  InvalidBody(rule~ : BodyRule)
}

///|
pub extend BodyError with Eq::{equal, not_equal}

///|
pub extend BodyError with @debug.Debug::{to_repr}

///|
/// The Markdown text of a comment. It has a character that is not white space,
/// and it has at most 16384 bytes in UTF-8.
#derive(Eq, Compare, Hash, Debug)
pub struct CommentBody {
  priv text : String
}

///|
pub extend CommentBody with Eq::{equal, not_equal}

///|
pub extend CommentBody with Compare::{compare}

///|
pub extend CommentBody with Hash::{hash_combine}

///|
pub extend CommentBody with @debug.Debug::{to_repr}

///|
fn utf8_length(text : String) -> Int32 {
  text
  .iter()
  .fold(init=0, (total, ch) => {
    let cp = ch.to_int()
    total +
    (if cp < 0x80 {
      1
    } else if cp < 0x800 {
      2
    } else if cp < 0x10000 {
      3
    } else {
      4
    })
  })
}

///|
/// Parses the text of a comment.
pub fn CommentBody::CommentBody(text : String) -> CommentBody raise BodyError {
  if text.iter().all(ch => ch.is_whitespace()) {
    raise InvalidBody(rule=Blank)
  }
  if utf8_length(text) > max_body_bytes {
    raise InvalidBody(rule=TooLarge)
  }
  { text, }
}

///|
/// The Markdown text.
pub fn CommentBody::to_text(self : CommentBody) -> String {
  self.text
}
