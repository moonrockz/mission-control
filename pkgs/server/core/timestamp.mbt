///|
/// Raised when an RFC 3339 offset datetime cannot be parsed into `UnixMillis`.
#derive(Eq, Debug)
pub(all) suberror TimestampError {
  /// The string does not match `YYYY-MM-DDTHH:MM:SS[.frac](Z|±HH:MM)`.
  InvalidFormat(String)
  /// The calendar date (year, month, day) is out of range.
  InvalidDate(String)
  /// The wall-clock time (hour, minute, second) is out of range.
  InvalidTime(String)
  /// The timezone offset is out of range.
  InvalidOffset(String)
  /// The instant is earlier than `1970-01-01T00:00:00Z`.
  BeforeEpoch(String)
}

///|
let ms_per_second : Int64 = 1000L

///|
let ms_per_minute : Int64 = 60_000L

///|
let ms_per_day : Int64 = 86_400_000L

///|
/// Maximum timestamp representable as a 4-digit RFC 3339 UTC year:
/// `9999-12-31T23:59:59.999Z`.
let max_rfc3339_millis : Int64 = 253_402_300_799_999L

///|
fn is_leap_year(year : Int64) -> Bool {
  (year % 4L == 0L && year % 100L != 0L) || year % 400L == 0L
}

///|
fn days_in_month(year : Int64, month : Int64) -> Int64 {
  match month {
    1L | 3L | 5L | 7L | 8L | 10L | 12L => 31L
    4L | 6L | 9L | 11L => 30L
    2L => if is_leap_year(year) { 29L } else { 28L }
    _ => 0L
  }
}

///|
/// Howard Hinnant's exact civil-date to days-since-1970-01-01 conversion.
fn days_from_civil(year : Int64, month : Int64, day : Int64) -> Int64 {
  let y = if month <= 2L { year - 1L } else { year }
  let era = if y >= 0L { y / 400L } else { (y - 399L) / 400L }
  let yoe = y - era * 400L
  let mp = if month > 2L { month - 3L } else { month + 9L }
  let doy = (153L * mp + 2L) / 5L + day - 1L
  let doe = yoe * 365L + yoe / 4L - yoe / 100L + doy
  era * 146097L + doe - 719468L
}

///|
/// Howard Hinnant's exact days-since-1970-01-01 to `(year, month, day)` conversion.
fn civil_from_days(z : Int64) -> (Int64, Int64, Int64) {
  let shifted = z + 719468L
  let era = if shifted >= 0L {
    shifted / 146097L
  } else {
    (shifted - 146096L) / 146097L
  }
  let doe = shifted - era * 146097L
  let yoe = (doe - doe / 1460L + doe / 36524L - doe / 146096L) / 365L
  let y = yoe + era * 400L
  let doy = doe - (365L * yoe + yoe / 4L - yoe / 100L)
  let mp = (5L * doy + 2L) / 153L
  let d = doy - (153L * mp + 2L) / 5L + 1L
  let m = if mp < 10L { mp + 3L } else { mp - 9L }
  let year = if m <= 2L { y + 1L } else { y }
  (year, m, d)
}

///|
fn write_padded(buf : StringBuilder, value : Int64, width : Int32) -> Unit {
  let text = value.to_string()
  let pad = width - text.length()
  for _ in 0..<pad {
    buf.write_char('0')
  }
  buf.write_string(text)
}

///|
/// Formats a `UnixMillis` timestamp as a native RFC 3339 UTC offset datetime
/// (`YYYY-MM-DDTHH:MM:SSZ`, or `YYYY-MM-DDTHH:MM:SS.mmmZ` when milliseconds
/// are non-zero). Values above `9999-12-31T23:59:59.999Z` are clamped to that
/// maximum 4-digit year instant.
pub fn format_utc_timestamp(ts : @app.UnixMillis) -> String {
  let raw = ts.to_int64()
  let clamped = if raw > max_rfc3339_millis { max_rfc3339_millis } else { raw }
  let days = clamped / ms_per_day
  let rem_day = clamped % ms_per_day
  let (year, month, day) = civil_from_days(days)
  let total_secs = rem_day / ms_per_second
  let millis = rem_day % ms_per_second
  let hour = total_secs / 3600L
  let minute = total_secs % 3600L / 60L
  let second = total_secs % 60L
  let buf = StringBuilder()
  write_padded(buf, year, 4)
  buf.write_char('-')
  write_padded(buf, month, 2)
  buf.write_char('-')
  write_padded(buf, day, 2)
  buf.write_char('T')
  write_padded(buf, hour, 2)
  buf.write_char(':')
  write_padded(buf, minute, 2)
  buf.write_char(':')
  write_padded(buf, second, 2)
  if millis != 0L {
    buf.write_char('.')
    write_padded(buf, millis, 3)
  }
  buf.write_char('Z')
  buf.to_string()
}

///|
fn parse_digits(chars : Array[Char], start : Int32, count : Int32) -> Int64? {
  guard start + count <= chars.length() else { return None }
  let mut acc = 0L
  for i in 0..<count {
    let c = chars[start + i]
    guard c is ('0'..<='9') else { return None }
    acc = acc * 10L + (c.to_int() - '0'.to_int()).to_int64()
  }
  Some(acc)
}

///|
/// Parses an RFC 3339 offset datetime (`YYYY-MM-DDTHH:MM:SS[.frac](Z|±HH:MM)`)
/// into `UnixMillis`. Rejects offset-less datetimes, invalid calendar dates,
/// and instants before `1970-01-01T00:00:00Z`.
pub fn parse_offset_datetime(
  text : String,
) -> @app.UnixMillis raise TimestampError {
  let chars : Array[Char] = text.iter().collect()
  // Minimum: "YYYY-MM-DDTHH:MM:SSZ" (20 chars)
  guard chars.length() >= 20 &&
    chars[4] == '-' &&
    chars[7] == '-' &&
    chars[10] is ('T' | 't' | ' ') &&
    chars[13] == ':' &&
    chars[16] == ':' else {
    raise InvalidFormat(text)
  }
  let year = match parse_digits(chars, 0, 4) {
    Some(v) => v
    None => raise InvalidFormat(text)
  }
  let month = match parse_digits(chars, 5, 2) {
    Some(v) => v
    None => raise InvalidFormat(text)
  }
  let day = match parse_digits(chars, 8, 2) {
    Some(v) => v
    None => raise InvalidFormat(text)
  }
  let hour = match parse_digits(chars, 11, 2) {
    Some(v) => v
    None => raise InvalidFormat(text)
  }
  let minute = match parse_digits(chars, 14, 2) {
    Some(v) => v
    None => raise InvalidFormat(text)
  }
  let second = match parse_digits(chars, 17, 2) {
    Some(v) => v
    None => raise InvalidFormat(text)
  }
  guard month >= 1L && month <= 12L else { raise InvalidDate(text) }
  let max_day = days_in_month(year, month)
  guard day >= 1L && day <= max_day else { raise InvalidDate(text) }
  guard hour <= 23L && minute <= 59L && second <= 59L else {
    raise InvalidTime(text)
  }
  let mut idx = 19
  let mut millis = 0L
  if idx < chars.length() && chars[idx] == '.' {
    idx += 1
    let frac_start = idx
    let mut scale = 100L
    while idx < chars.length() && chars[idx] is ('0'..<='9') {
      if scale > 0L {
        millis += (chars[idx].to_int() - '0'.to_int()).to_int64() * scale
        scale = scale / 10L
      }
      idx += 1
    }
    guard idx > frac_start else { raise InvalidFormat(text) }
  }
  guard idx < chars.length() else { raise InvalidOffset(text) }
  let offset_minutes = match chars[idx] {
    'Z' | 'z' => {
      guard idx + 1 == chars.length() else { raise InvalidFormat(text) }
      0L
    }
    '+' | '-' => {
      let sign = if chars[idx] == '+' { 1L } else { -1L }
      guard idx + 6 == chars.length() && chars[idx + 3] == ':' else {
        raise InvalidOffset(text)
      }
      let oh = match parse_digits(chars, idx + 1, 2) {
        Some(v) => v
        None => raise InvalidOffset(text)
      }
      let om = match parse_digits(chars, idx + 4, 2) {
        Some(v) => v
        None => raise InvalidOffset(text)
      }
      guard oh <= 23L && om <= 59L else { raise InvalidOffset(text) }
      sign * (oh * 60L + om)
    }
    _ => raise InvalidOffset(text)
  }
  let days = days_from_civil(year, month, day)
  let local_ms = days * ms_per_day +
    (hour * 3600L + minute * 60L + second) * ms_per_second +
    millis
  let utc_ms = local_ms - offset_minutes * ms_per_minute
  @app.UnixMillis::UnixMillis(utc_ms) catch {
    BelowZero(_) => raise BeforeEpoch(text)
  }
}

///|
pub extend TimestampError with Eq::{not_equal, equal}

///|
pub extend TimestampError with @debug.Debug::{to_repr}
