///|
/// Process keeps the workflow, rules and improvements in the same workspace.
fn process_view(
  model : Model,
  emit : @cmd.Emit[Msg],
  diagram : @html.Html,
) -> @html.Html {
  let tab = (view : @state.ProcessView, label : String, id : String) => {
    @html.button(
      id~,
      type_="button",
      attrs=@html.Attrs::build().aria_pressed(
        (view == model.process_view).to_string(),
      ),
      on_click=emit(ProcessViewChosen(view)),
      label,
    )
  }
  @html.div(class="mc-process", [
    @html.div(class="mc-process-header", [
      main_title(StripItem::Process.label()),
      @html.div(
        class="mc-process-tabs",
        attrs=@html.Attrs::build().role("group").aria_label("Processes views"),
        [
          tab(Workflow, "Workflow", "mc-process-workflow"),
          tab(Automation, "Automation", "mc-process-automation"),
          workbench_open(model, emit),
        ],
      ),
    ]),
    match (model.process_view, model.improvements.project) {
      (Workflow, _) if model.open_project() is None =>
        @ui.status_notice_card(
          "No workflow selected", "Choose a project and workspace.",
        )
      (Workflow, _) => diagram
      (Improvements, Some(project)) => workbench_view(model, emit, project)
      _ => automation_view(model, emit)
    },
  ])
}
