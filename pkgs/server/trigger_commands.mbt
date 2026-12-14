///|
/// Resolve the authenticated session at the call boundary. A server with
/// no verified caller must return None. Never infer a principal from input.
pub(open) trait TriggerSession {
  fn current(Self, LiveRunService) -> TriggerExecution?
  fn observations(Self) -> &TriggerCurrent?
}

///|
async fn App::simulate_trigger(
  self : App,
  input : @app.TriggerSimulation,
) -> @app.TriggerEvaluation raise Refusal {
  let service = self.trigger_service()
  ignore(self.entry_of(input.selection.project))
  if input.sample is Some(sample) {
    return service.simulate_sample(input.selection, sample) catch {
      _ => raise Refusal("Cannot preview this trigger.")
    }
  }
  self.current_evaluation(service, input.selection, true)
}

///|
async fn App::evaluate_trigger(
  self : App,
  input : @app.TriggerSelection,
) -> @app.TriggerEvaluation raise Refusal {
  let service = self.trigger_service()
  ignore(self.entry_of(input.project))
  self.current_evaluation(service, input, false)
}

///|
async fn App::current_evaluation(
  self : App,
  service : TriggerExecution,
  selection : @app.TriggerSelection,
  dry : Bool,
) -> @app.TriggerEvaluation raise Refusal {
  guard self.trigger_session is Some(session) &&
    session.observations() is Some(source) else {
    raise Refusal("Current trigger observations are unavailable.")
  }
  service.evaluate_current(selection, source, dry_run=dry) catch {
    _ => raise Refusal("Cannot evaluate this trigger.")
  }
}

///|
fn App::trigger_service(self : App) -> TriggerExecution raise Refusal {
  guard self.trigger_session is Some(host) &&
    host.current(self.live_runs) is Some(service) else {
    raise Refusal("Trigger access is unavailable on this server.")
  }
  service
}

///|
async fn App::read_triggers(
  self : App,
  input : @app.TriggerRead,
) -> @app.TriggerReport raise Refusal {
  let service = self.trigger_service()
  ignore(self.entry_of(input.project))
  let entries = service.read_triggers(input) catch {
    AmbiguousRun => raise Refusal("Select one run for this trigger.")
    _ => raise Refusal("Cannot read this trigger selection.")
  }
  { entries, }
}

///|
async fn App::control_trigger(
  self : App,
  input : @app.TriggerMutation,
) -> @app.TriggerReceipt raise Refusal {
  let service = self.trigger_service()
  ignore(self.entry_of(input.project))
  service.control_trigger(input) catch {
    MutationConflict | StaleReview as error =>
      raise trigger_edit_refusal(error, "trigger.control_refused")
    _ =>
      raise Refusal(
        "[trigger.control_refused] Check access and refresh the selection.",
      )
  }
}
