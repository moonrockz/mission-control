///|
/// Show only the Projects and paths that pass through this exact resource.
pub fn linked_projects(
  report : @app.SetupReport,
  item : @app.SetupProduct,
  projects : ReadOnlyArray[@app.Project],
) -> @html.Html {
  let linked = report.linked_projects(item)
  let rows = [@html.summary("Linked Projects (\{linked.length()})")]
  for entry in linked {
    let label = projects
      .iter()
      .find_first(p => p.id == entry.project)
      .map(p => p.name + " · ")
      .unwrap_or("")
    rows.push(@html.strong(label + entry.project.short_id()))
    for path in entry.paths {
      rows.push(@html.p(path.label()))
    }
  }
  if linked.is_empty() {
    rows.push(@html.p("No Projects link to this record."))
  }
  @html.details(class="mc-linked-projects", rows)
}
