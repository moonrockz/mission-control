///|
/// The timer is known only after a complete, successful observation.
/// Suppress previous deadlines while recovering a gap or a pending receipt.
pub fn Checkpoint::next_due(
  self : Checkpoint,
  sub : Subscription,
) -> @app.UnixMillis? {
  guard sub.key == self.key && self.failures == 0 && self.pending() is None else {
    return None
  }
  match (self.cursor, sub.source) {
    (Calendar(after), Calendar(schedule)) =>
      schedule.next(after) catch {
        _ => None
      }
    (Elapsed(Some({ since, fired: false, })), After(delay)) => {
      guard delay.ms <= 253402300799999L - since.to_int64() else { return None }
      Some(
        @app.UnixMillis(since.to_int64() + delay.ms) catch {
          _ => return None
        },
      )
    }
    _ => None
  }
}
