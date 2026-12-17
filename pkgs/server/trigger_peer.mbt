///|
/// Only the trigger commands take a short-lived verified caller. Tool calls
/// made directly against the application never enter the transport adapter.
fn is_trigger_operation(name : String) -> Bool {
  [
    @app.read_triggers.name(),
    @app.improvements.name(),
    @app.preview_trigger_edit.name(),
    @app.save_trigger_edit.name(),
    @app.preview_adoption.name(),
    @app.simulate_trigger.name(),
    @app.evaluate_trigger.name(),
    @app.control_trigger.name(),
  ].contains(name)
}
