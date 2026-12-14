///|
/// Browser verification is a separate gate. The normal launch suite still
/// exercises every budget step without requiring a browser installation.
fn budget_browser() -> String? {
  match @env.get_env_var("MISSION_CONTROL_TEST_TRIGGER_BROWSER") {
    Some("chromium" | "webkit" | "firefox" as name) => Some(name)
    _ => None
  }
}

///|
async fn Place::browser_step(
  self : Place,
  engine : String,
  phase : String,
) -> Unit {
  let env = { "MC_BUDGET_PROJECT": self.path("/code/budget") }
  if self.budget is Some(session) && session.batch is Some(batch) {
    env["MC_BUDGET_ID"] = batch.observation.project.to_string()
    if session.saved_rule is Some((rule, _)) {
      env["MC_SAVED_REVISION"] = rule.revision().to_string()
    }
  }
  if phase != "prepare" {
    let link = self.given("mission-control web --no-open").link()
    env["MC_BUDGET_LINK"] = "http://127.0.0.1:\{link.port}\{link.target}"
  }
  let (status, _, stderr) = @process.collect_output(
    "node",
    ["launch-browser/trigger-budget.cjs", engine, phase],
    extra_env=env,
    no_console_window=true,
  )
  guard status == 0 else { fail(hide_secrets(stderr.text())) }
}
