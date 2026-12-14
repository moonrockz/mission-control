///|
/// Keep the previous sample visible while the next read is in flight.
#derive(Eq, Debug)
pub(all) enum ProcessWatch {
  Off
  /// The view left while a request was pending. Discard its result.
  Draining
  /// A previous sample still has a timer, but its data is stale.
  Cooling
  Reading(@app.ProcessActivity?)
  Sample(@app.ProcessActivity)
  Unavailable
}

///|
fn Model::with_process_watch(
  self : Model,
  watch : ProcessWatch,
  epoch : Int32,
) -> Model {
  {
    ..self,
    diagnostics: { ..self.diagnostics, processes: watch, process_epoch: epoch, },
  }
}

///|
fn Model::read_processes(self : Model) -> (Model, Array[Effect]) {
  let previous = match self.diagnostics.processes {
    Sample(snapshot) => Some(snapshot)
    Reading(_) | Draining => return (self, [])
    Off | Unavailable | Cooling => None
  }
  let epoch = self.diagnostics.process_epoch + 1
  (
    self.with_process_watch(Reading(previous), epoch),
    [Call(ReadProcesses(epoch))],
  )
}

///|
/// All paths into and out of Activity, including keyboard navigation, restored
/// drawers and reconnections, share this lifecycle.
fn Model::sync_process_watch(self : Model, msg : Msg) -> (Model, Array[Effect]) {
  let diag = self.diagnostics
  guard self.connection is Connected else {
    if diag.processes is Off {
      return (self, [])
    }
    return (self.with_process_watch(Off, diag.process_epoch + 1), [])
  }
  let selected = diag.open && diag.tab is ActivityMonitor
  guard selected && self.page_visibility is PageVisible else {
    let watch = match diag.processes {
      Reading(_) => Draining
      Sample(_) => Cooling
      Unavailable if !selected => Off
      _ => return (self, [])
    }
    return (self.with_process_watch(watch, diag.process_epoch), [])
  }
  if diag.processes is Off ||
    msg is DiagnosticsRefreshRequested ||
    msg is ActivityRefreshRequested {
    self.read_processes()
  } else {
    (self, [])
  }
}

///|
/// A timer is armed only after success. Late timers and replies carry an old epoch.
fn Model::process_message(self : Model, msg : Msg) -> (Model, Array[Effect]) {
  let diag = self.diagnostics
  match (msg, diag.processes) {
    (ProcessRefresh(epoch), Sample(_) | Cooling) if epoch == diag.process_epoch =>
      if diag.open &&
        diag.tab is ActivityMonitor &&
        self.page_visibility is PageVisible {
        self.read_processes()
      } else {
        (self.with_process_watch(Off, epoch), [])
      }
    (ProcessesRead(epoch, snapshot), Draining) if epoch == diag.process_epoch =>
      if snapshot is None {
        let watch : ProcessWatch = if diag.open && diag.tab is ActivityMonitor {
          Unavailable
        } else {
          Off
        }
        (self.with_process_watch(watch, epoch), [])
      } else {
        (
          self.with_process_watch(Cooling, epoch),
          [ScheduleProcessRefresh(epoch)],
        )
      }
    (ProcessesRead(epoch, snapshot), Reading(_)) if epoch == diag.process_epoch =>
      match snapshot {
        Some(sample) =>
          (
            self.with_process_watch(Sample(sample), epoch),
            [ScheduleProcessRefresh(epoch)],
          )
        None => (self.with_process_watch(Unavailable, epoch), [])
      }
    _ => (self, [])
  }
}
