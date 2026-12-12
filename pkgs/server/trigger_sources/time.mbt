///|
/// Resolve a local time in milliseconds to zero, one or two UTC instants.
/// A provider must supply all offsets for the requested date.
pub struct Zone {
  name : String
  priv resolve : (Int64) -> ReadOnlyArray[Int64]
}

///|
/// UTC needs no transition table.
pub fn Zone::utc() -> Zone {
  { name: "UTC", resolve: wall => [wall], }
}

///|
/// Bind a named zone to the application's explicit calendar provider.
pub fn Zone::Zone(
  name : String,
  resolve : (Int64) -> ReadOnlyArray[Int64],
) -> Zone raise SourceError {
  guard !name.trim().is_empty() else { raise UnsupportedZone(name) }
  { name, resolve, }
}

///|
/// ISO weekdays run from Monday (1) through Sunday (7).
pub struct Schedule {
  zone : Zone
  priv minute : Int32
  priv weekdays : ReadOnlyArray[Int32]
}

///|
/// Select a supported zone. An unknown name never falls back to host time.
pub fn Schedule::Schedule(
  hour : Int32,
  minute : Int32,
  weekdays : ReadOnlyArray[Int32],
  zone : String,
  zones~ : ReadOnlyArray[Zone] = [],
) -> Schedule raise SourceError {
  guard hour >= 0 &&
    hour < 24 &&
    minute >= 0 &&
    minute < 60 &&
    !weekdays.is_empty() &&
    weekdays.iter().all(d => d >= 1 && d <= 7) else {
    raise InvalidSchedule
  }
  let selected = if zone == "UTC" {
    Zone::utc()
  } else {
    guard zones.iter().filter(z => z.name == zone).next() is Some(provider) else {
      raise UnsupportedZone(zone)
    }
    provider
  }
  { zone: selected, minute: hour * 60 + minute, weekdays, }
}

///|
/// The last due instant and its local calendar slot, with earlier slots counted.
#derive(Eq, Debug)
pub struct Due {
  at_ms : Int64
  wall : String
  skipped : Int32
}

///|
/// Search local days touching (after, now], including offsets on both sides
/// of midnight. Use the earlier UTC instant even if only the later one is in range.
pub fn Schedule::latest(
  self : Schedule,
  after : @app.UnixMillis,
  now : @app.UnixMillis,
) -> Due? raise SourceError {
  let first = after.to_int64()
  let last = now.to_int64()
  if last <= first {
    return None
  }
  guard last <= 253402300799999L else { raise InvalidSchedule }
  let mut skipped = -1
  let mut latest = -1L
  let mut slot = 0L
  for day = first / 86400000L - 1L; day <= last / 86400000L + 1L; day = day + 1 {
    let weekday = ((day + 3) % 7).to_int() + 1
    if !self.weekdays.contains(weekday) {
      continue
    }
    let wall = day * 86400000L + self.minute.to_int64() * 60000L
    let times = (self.zone.resolve)(wall)
    guard times.length() > 0 else { continue }
    let mut instant = times[0]
    for candidate in times {
      guard candidate >= wall - 86400000L && candidate <= wall + 86400000L else {
        raise InvalidSchedule
      }
      if candidate < instant {
        instant = candidate
      }
    }
    if instant > first && instant <= last {
      skipped += 1
      if instant > latest {
        latest = instant
        slot = wall
      }
    }
  }
  if skipped < 0 {
    return None
  }
  let time = @app.UnixMillis(slot) catch { _ => raise InvalidSchedule }
  Some({
    at_ms: latest,
    wall: @runs.unix_millis_to_iso8601(time)[:16].to_owned(),
    skipped,
  })
}

///|
/// Evidence for the current uninterrupted interval. A poll alone cannot bridge downtime.
#derive(Eq, Debug)
pub(all) enum Evidence {
  Clear
  Holding
  ContinuousSince(@app.UnixMillis)
  Unknown
}

///|
/// A positive wait, in milliseconds.
#derive(Eq, Debug)
pub struct Delay {
  ms : Int64
}

///|
/// Zero and negative waits cannot specify a deadline.
pub fn Delay::Delay(ms : Int64) -> Delay raise SourceError {
  guard ms > 0 else { raise InvalidDuration(ms) }
  { ms, }
}

///|
/// A delivered deadline remains silent until its condition clears.
#derive(Eq, Debug)
pub struct Timer {
  since : @app.UnixMillis
  fired : Bool
}

///|
/// Restart an unproved interval after a gap. Complete history can identify a
/// new start even if the condition cleared and returned between samples.
pub fn Delay::sample(
  self : Delay,
  old : Timer?,
  evidence : Evidence,
  now : @app.UnixMillis,
  gap~ : Bool,
) -> (Timer?, Bool) {
  let since = match evidence {
    Clear | Unknown => return (None, false)
    ContinuousSince(start) if start <= now => start
    ContinuousSince(_) => return (None, false)
    Holding =>
      match old {
        Some(timer) if !gap && timer.since <= now => timer.since
        _ => now
      }
  }
  let fired = old is Some(timer) && timer.since == since && timer.fired
  let due = now.to_int64() - since.to_int64() >= self.ms && !fired
  (Some({ since, fired: fired || due, }), due)
}
