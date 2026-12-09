// The health of a run as a badge: a dot in the color of the health and its
// name as text, so color is not the only signal (design UI-5).

///|
/// The CSS class of the color of a health.
pub fn run_health_class(health : @app.RunHealth) -> String {
  match health {
    OffPlan => "mc-health mc-health-off-plan"
    Stuck => "mc-health mc-health-stuck"
    Drifting => "mc-health mc-health-drifting"
    OnPlan => "mc-health mc-health-on-plan"
    Idle => "mc-health mc-health-idle"
  }
}

///|
/// The health of a run: a dot and the name of the health, such as `Off plan`.
pub fn run_health_badge(health : @app.RunHealth) -> @html.Html {
  @html.span(class=run_health_class(health), [
    @html.span(
      class="mc-health-dot",
      attrs=@html.Attrs::build().aria_hidden("true"),
      @html.nothing,
    ),
    @html.text(health.label()),
  ])
}
