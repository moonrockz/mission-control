///|
/// Match a registry name exactly. Never consult the machine's local zone.
/// Validate candidate instants by converting them back to wall time. This
/// also handles non-hour shifts and future transitions in the zone rules.
pub fn Zone::named(name : String) -> Zone raise SourceError {
  if name == "UTC" {
    return Zone::utc()
  }
  guard @tz.Tz::from_str(name) is Some(region) && region.name() == name else {
    raise UnsupportedZone(name)
  }
  fn offset(at : Int64) -> Int64 {
    region
    .offset_from_utc_extrapolated(@tz.NaiveDateTime::from_timestamp(at / 1000L))
    .offset_sec()
    .to_int64() *
    1000L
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
