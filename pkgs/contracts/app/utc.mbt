///|
fn pad_digits(n : Int64, width : Int32) -> String {
  let raw = n.to_string()
  if raw.length() >= width {
    raw
  } else {
    "0".repeat(width - raw.length()) + raw
  }
}

///|
/// Pure Howard Hinnant civil-from-days algorithm converting Unix milliseconds
/// to canonical RFC 3339 / ISO-8601 UTC text (`YYYY-MM-DDTHH:MM:SS.sssZ`).
pub fn UnixMillis::iso8601(ms : UnixMillis) -> String {
  let raw = ms.to_int64()
  let mut total_secs = raw / 1000L
  let mut millis = raw % 1000L
  if millis < 0L {
    millis += 1000L
    total_secs -= 1L
  }
  let mut days = total_secs / 86_400L
  let mut rem_secs = total_secs % 86_400L
  if rem_secs < 0L {
    rem_secs += 86_400L
    days -= 1L
  }
  let z = days + 719_468L
  let era = if z >= 0L { z / 146_097L } else { (z - 146_096L) / 146_097L }
  let doe = z - era * 146_097L
  let yoe = (doe - doe / 1460L + doe / 36_524L - doe / 146_096L) / 365L
  let y = yoe + era * 400L
  let doy = doe - (365L * yoe + yoe / 4L - yoe / 100L)
  let mp = (5L * doy + 2L) / 153L
  let day = doy - (153L * mp + 2L) / 5L + 1L
  let month = if mp < 10L { mp + 3L } else { mp - 9L }
  let year = if month <= 2L { y + 1L } else { y }
  let hour = rem_secs / 3600L
  let minute = rem_secs % 3600L / 60L
  let second = rem_secs % 60L
  "\{pad_digits(year, 4)}-\{pad_digits(month, 2)}-\{pad_digits(day, 2)}T\{pad_digits(hour, 2)}:\{pad_digits(minute, 2)}:\{pad_digits(second, 2)}.\{pad_digits(millis, 3)}Z"
}
