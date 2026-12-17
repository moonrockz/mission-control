// `planning list` (`add-planning-concepts`): the roadmaps, the milestones and
// the workstreams of a project, from the same server reply as the view.

///|
/// The items of one reply that the options select.
priv struct PlanningSelection {
  roadmaps : Array[@app.PlanningRoadmap]
  milestones : Array[@app.PlanningMilestone]
  workstreams : Array[@app.PlanningWorkstream]
}

///|
fn PlanningSelection::is_empty(self : PlanningSelection) -> Bool {
  self.roadmaps.is_empty() &&
  self.milestones.is_empty() &&
  self.workstreams.is_empty()
}

///|
/// The type that `--type` gives.
priv enum PlanningTypeFilter {
  /// A built-in type with each of its declared subtypes.
  Builtin(@app.PlanningType)
  /// Exactly this declared type, by its IRI.
  Declared(String)
}

///|
/// Reads `--type`: a built-in name first, then the label or the IRI of a
/// declared type.
fn planning_type_filter(
  report : @app.PlanningReport,
  text : String,
) -> PlanningTypeFilter raise @request.UsageError {
  let name = text.trim().to_owned()
  let key = name.to_lower()
  let builtins = @app.PlanningType::all()
  if builtins.iter().find_first(kind => kind.label().to_lower() == key)
    is Some(kind) {
    return Builtin(kind)
  }
  if report.subtypes
    .iter()
    .find_first(subtype => {
      subtype.declared.iri == name || subtype.declared.label.to_lower() == key
    })
    is Some(subtype) {
    return Declared(subtype.declared.iri)
  }
  let names = builtins.iter().map(kind => kind.label()).collect()
  for subtype in report.subtypes {
    names.push(subtype.declared.label)
  }
  raise InvalidValue("--type", text, "the types are: \{names.join(", ")}")
}

///|
fn PlanningTypeFilter::accepts(
  self : PlanningTypeFilter,
  builtin : @app.PlanningType,
  declared : @app.DeclaredType?,
) -> Bool {
  match self {
    Builtin(kind) => kind == builtin
    Declared(iri) => declared is Some(declared) && declared.iri == iri
  }
}

///|
/// The roadmap that `--roadmap` names: its name, such as `kb/plans:/q1.md`, its
/// path in the workspace, or its path in the bundle.
fn planning_roadmap_of(
  report : @app.PlanningReport,
  text : String,
) -> @app.PlanningRoadmap raise @request.UsageError {
  let wanted = text.trim().to_owned()
  let wanted = match wanted.strip_prefix("./") {
    Some(rest) => rest.to_owned()
    None => wanted
  }
  let names = (document : @app.PlanningDocument) => {
    [
      document.name,
      "\{document.bundle_label}:\{document.document_path}",
      "\{document.bundle_label}\{document.document_path}",
    ]
  }
  let mut found = report.roadmaps
    .iter()
    .filter(roadmap => names(roadmap.document).contains(wanted))
    .collect()
  if found.is_empty() {
    let path = normalize_cli_doc_path(wanted)
    found = report.roadmaps
      .iter()
      .filter(roadmap => roadmap.document.document_path == path)
      .collect()
  }
  if found is [roadmap] {
    return roadmap
  }
  let list_of = (roadmaps : Iter[@app.PlanningRoadmap]) => {
    roadmaps.map(roadmap => roadmap.document.name).collect().join(", ")
  }
  let rule = if report.roadmaps.is_empty() {
    "the project has no roadmap"
  } else if found.is_empty() {
    "the roadmaps are: \{list_of(report.roadmaps.iter())}"
  } else {
    "more than one roadmap has this path: \{list_of(found.iter())}"
  }
  raise InvalidValue("--roadmap", text, rule)
}

///|
/// The items that the options select. With `--roadmap`, they are the roadmap and
/// its milestones.
fn select_planning(
  report : @app.PlanningReport,
  req : @request.PlanningListRequest,
) -> PlanningSelection raise @request.UsageError {
  let filter = match req.type_name {
    Some(text) => Some(planning_type_filter(report, text))
    None => None
  }
  let one = match req.roadmap {
    Some(text) => Some(planning_roadmap_of(report, text))
    None => None
  }
  let accepts = (builtin : @app.PlanningType, declared : @app.DeclaredType?) => {
    match filter {
      Some(filter) => filter.accepts(builtin, declared)
      None => true
    }
  }
  let roadmaps = match one {
    Some(roadmap) => [roadmap]
    None => report.roadmaps.iter().collect()
  }
  let milestones = match one {
    Some(roadmap) => {
      let on_roadmap : Array[@app.PlanningMilestone] = []
      for entry in roadmap.entries {
        if report.milestone_of(entry.milestone) is Some(milestone) &&
          !on_roadmap
          .iter()
          .any(known => known.document.name == milestone.document.name) {
          on_roadmap.push(milestone)
        }
      }
      on_roadmap
    }
    None => report.milestones.iter().collect()
  }
  let workstreams = if one is Some(_) {
    []
  } else {
    report.workstreams.iter().collect()
  }
  {
    roadmaps: roadmaps.filter(item => {
      accepts(Roadmap, item.document.declared_type)
    }),
    milestones: milestones.filter(item => {
      accepts(Milestone, item.document.declared_type)
    }),
    workstreams: workstreams.filter(item => {
      accepts(Workstream, item.declared_type())
    }),
  }
}

///|
let milestone_table_header : Array[String] = [
  "ID", "TITLE", "TYPE", "TARGET", "STATUS", "RESULT", "CONFIDENCE", "OWNER", "EFFORTS",
  "WORK ITEMS", "PULL REQUESTS",
]

///|
/// The cells of the work: the efforts, the work items and the pull requests.
fn work_cells(work : @app.PlanningWork) -> Array[String] {
  match work {
    Unknown(_) => ["unknown", "unknown", "unknown"]
    Counted(counts) =>
      [
        counts.efforts.length().to_string(),
        counts.work_items.to_string(),
        if counts.pull_requests == 0 {
          "0"
        } else {
          "\{counts.pull_requests} (\{counts.merged_pull_requests} merged)"
        },
      ]
  }
}

///|
/// The recorded result, with the name of its producer and its day.
fn outcome_cell(outcome : @app.PlanningOutcome?) -> String {
  guard outcome is Some(outcome) else { return "-" }
  let status = match outcome.status {
    Achieved => "achieved"
    PartiallyAchieved => "partially achieved"
    NotAchieved => "not achieved"
    Unknown => "not assessed"
  }
  let time = outcome.recorded_at.iso8601()
  let day = match time.find("T") {
    Some(end) => time[:end].to_owned()
    None => time
  }
  "\{status} (\{outcome.producer}, \{day})"
}

///|
fn milestone_row(
  milestone : @app.PlanningMilestone,
  confidence : String?,
) -> Array[String] {
  [
    milestone.id.unwrap_or("-"),
    milestone.document.title,
    @app.type_label(milestone.document.declared_type, "Milestone"),
    milestone.target.unwrap_or("-"),
    milestone.status.label(),
    outcome_cell(milestone.outcome),
    confidence.unwrap_or("-"),
    milestone.document.owner.unwrap_or("-"),
    ..work_cells(milestone.work),
  ]
}

///|
/// The text of a roadmap: its title and its milestones in the order of the
/// document. An entry without an active milestone says why.
fn roadmap_lines(
  report : @app.PlanningReport,
  roadmap : @app.PlanningRoadmap,
) -> Array[String] {
  let document = roadmap.document
  let kind = @app.type_label(document.declared_type, "Roadmap")
  let owner = match document.owner {
    Some(owner) => ", owner \{owner}"
    None => ""
  }
  let lines = ["\{kind}: \{document.title} (\{document.name}\{owner})"]
  if roadmap.entries.is_empty() {
    lines.push("  no milestones")
    return lines
  }
  let rows = [["#", ..milestone_table_header]]
  for i, entry in roadmap.entries {
    let position = (i + 1).to_string()
    match report.milestone_of(entry.milestone) {
      Some(milestone) =>
        rows.push([position, ..milestone_row(milestone, entry.confidence)])
      None => {
        let status = if entry.milestone.target is Some(_) {
          "archived"
        } else {
          "not found"
        }
        rows.push([
          position,
          "-",
          entry.milestone.label(),
          "-",
          "-",
          status,
          "-",
          entry.confidence.unwrap_or("-"),
          "-",
          "-",
          "-",
          "-",
        ])
      }
    }
  }
  for line in columns(rows) {
    lines.push("  \{line}")
  }
  lines
}

///|
fn workstream_lines(
  workstreams : Array[@app.PlanningWorkstream],
) -> Array[String] {
  let rows = [
    [
      "ID", "TITLE", "TYPE", "OWNER", "DOCUMENT", "EFFORTS", "WORK ITEMS", "PULL REQUESTS",
    ],
  ]
  for workstream in workstreams {
    rows.push(
      [
        workstream.id.unwrap_or("-"),
        workstream.title,
        @app.type_label(workstream.declared_type(), "Workstream"),
        workstream.document.bind(document => document.owner).unwrap_or("-"),
        workstream.document
        .map(document => document.name)
        .unwrap_or("no document"),
        ..work_cells(workstream.work),
      ],
    )
  }
  columns(rows)
}

///|
/// The text for a person: each roadmap, the other milestones, the workstreams.
fn planning_lines(
  report : @app.PlanningReport,
  selection : PlanningSelection,
) -> Array[String] {
  let lines = [
    "Work and results from the \{report.scope.label().to_lower()} scope of the workflow ledger, \{report.today} (UTC)",
  ]
  for roadmap in selection.roadmaps {
    lines.push("")
    lines.append(roadmap_lines(report, roadmap))
  }
  let shown = selection.roadmaps.map(roadmap => roadmap.document.name)
  let others = selection.milestones.filter(milestone => {
    !milestone.roadmaps.iter().any(name => shown.contains(name))
  })
  if !others.is_empty() {
    lines.push("")
    lines.push(
      if others.iter().all(milestone => milestone.roadmaps.is_empty()) {
        "Milestones on no roadmap"
      } else {
        "Milestones"
      },
    )
    let rows = [milestone_table_header]
    for milestone in others {
      rows.push(milestone_row(milestone, None))
    }
    for line in columns(rows) {
      lines.push("  \{line}")
    }
  }
  if !selection.workstreams.is_empty() {
    lines.push("")
    lines.push("Workstreams")
    for line in workstream_lines(selection.workstreams) {
      lines.push("  \{line}")
    }
  }
  lines
}

///|
/// Messages about data that is not complete. They go to standard error in each
/// format, so the JSONL output has only records.
fn planning_notes(
  report : @app.PlanningReport,
  selection : PlanningSelection,
) -> Array[String] {
  let notes : Array[String] = []
  for problem in report.problems {
    notes.push("A source of documents is not complete: \{problem}")
  }
  match report.ledger {
    Unread(reason~, ..) =>
      notes.push("The work and the results are not known: \{reason}")
    Read(missing~, shared_has_records~) => {
      for record in missing {
        notes.push("The ledger is not complete: \{record}")
      }
      if shared_has_records {
        notes.push(
          "The private scope has no records. The shared journal has some: use --scope published.",
        )
      }
      for milestone in selection.milestones {
        if milestone.work is Unknown(reason) {
          notes.push("\{milestone.document.name}: \{reason}")
        }
      }
      for workstream in selection.workstreams {
        if workstream.work is Unknown(reason) &&
          workstream.document is Some(document) {
          notes.push("\{document.name}: \{reason}")
        }
      }
    }
  }
  notes
}

///|
/// `planning list`: the planning data of the default workspace of a project.
async fn planning_list(
  host : Host,
  req : @request.PlanningListRequest,
) -> Outcome raise @request.UsageError {
  let (command, server, project, workspace) = match
    resolve_product_target(
      host,
      req.project,
      req.instance,
      subject="planning documents",
    ) {
    Ok(target) => target
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.list_planning, {
    workspace,
    scope: req.scope,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  let report = match reply {
    Available(report) => report
    Unavailable(reason) =>
      return command.writer.fail(
        "the planning documents of \{project.title} are unavailable: \{reason}",
      )
  }
  let selection = select_planning(report, req)
  for note in planning_notes(report, selection) {
    command.writer.message(note)
  }
  if selection.is_empty() {
    command.writer.message(
      match req.type_name {
        Some(name) =>
          "No planning data of the type \{name} in \{project.title}."
        None => "No planning documents in \{project.title}."
      },
    )
    return command.writer.done(ExitCode::success())
  }
  match req.instance.format {
    Text =>
      for line in planning_lines(report, selection) {
        command.writer.lines.push(Stdout(line))
      }
    Jsonl => {
      let scope = report.scope
      for item in selection.roadmaps {
        command.writer.record(
          PlanningRoadmap({ workspace, scope, item, }),
          item.document.name,
        )
      }
      for item in selection.milestones {
        command.writer.record(
          PlanningMilestone({ workspace, scope, item, }),
          item.document.name,
        )
      }
      for item in selection.workstreams {
        command.writer.record(
          PlanningWorkstream({ workspace, scope, item, }),
          item.title,
        )
      }
    }
  }
  command.writer.done(ExitCode::success())
}
