///|
/// Count transitions at or before this instant. Index zero is the offset
/// before the first transition, including for a constant-offset zone.
fn stored_offset(spans : @tzcore.FixedTimespanSet, seconds : Int64) -> Int32 {
  let entries = spans.rest_compact
  let mut lo = 0
  let mut hi = entries.length()
  while lo < hi {
    let mid = lo + (hi - lo) / 2
    if entries[mid].0 <= seconds {
      lo = mid + 1
    } else {
      hi = mid
    }
  }
  spans.offset_at(lo)
}

///|
/// Match a registry name exactly. Never consult the machine's local zone.
/// Validate candidate instants by converting them back to wall time. This
/// also handles non-hour shifts and future transitions in the zone rules.
pub fn Zone::named(name : String) -> Zone raise SourceError {
  if name == "UTC" {
    return Zone::utc()
  }
  guard named_spans(name) is Some(spans) else { raise UnsupportedZone(name) }
  // Resolve the footer by the requested name even for shared tables.
  let transitions = spans.rest_compact
  let future = if transitions.length() > 0 &&
    @tzdata.lookup_posix_tz(name) is Some(footer) &&
    @tzif.parse_footer(
      @utf8.encode("\n" + footer + "\n"),
      offset=0,
      version=b'2',
    )
    is Ok(Some(rule)) {
    Some((transitions[transitions.length() - 1].0, rule))
  } else {
    None
  }
  fn offset(at : Int64) -> Int64 {
    let seconds = at / 1000L
    if future is Some((last, rule)) &&
      seconds >= last &&
      @posix.apply_posix_rule(rule, seconds) is Ok((value, _, _)) {
      return value.to_int64() * 1000L
    }
    stored_offset(spans, seconds).to_int64() * 1000L
  }
  Zone(name, wall => {
    let candidates = []
    for probe in [wall - 86400000L, wall, wall + 86400000L] {
      let utc = wall - offset(probe)
      if !candidates.contains(utc) && utc + offset(utc) == wall {
        candidates.push(utc)
      }
    }
    ReadOnlyArray::from_array(candidates)
  })
}

///|
/// A weekly schedule can skip its only day in a spring gap. Look beyond
/// the following week, using the same slot selection as recovery.
pub fn Schedule::next(
  self : Schedule,
  after : @app.UnixMillis,
) -> @app.UnixMillis? raise SourceError {
  let start = after.to_int64()
  for i = 0; i < 17; i = i + 1 {
    let day = start / 86400000L + i.to_int64() - 1L
    if !self.weekdays.contains(((day + 3L) % 7L).to_int() + 1) {
      continue
    }
    let wall = day * 86400000L + self.minute.to_int64() * 60000L
    if self.first_instant(wall) is Some(at) &&
      at > start &&
      at <= 253402300799999L {
      return Some(@app.UnixMillis(at) catch { _ => raise InvalidSchedule })
    }
  }
  None
}

///|
fn Schedule::first_instant(
  self : Schedule,
  wall : Int64,
) -> Int64? raise SourceError {
  let times = (self.zone.resolve)(wall)
  guard times.length() > 0 else { return None }
  let mut instant = times[0]
  for candidate in times {
    guard candidate >= wall - 86400000L && candidate <= wall + 86400000L else {
      raise InvalidSchedule
    }
    if candidate < instant {
      instant = candidate
    }
  }
  Some(instant)
}
