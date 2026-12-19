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
fn counterpart_lines(
  milestones : Array[@app.PlanningMilestone],
) -> Array[String] {
  let rows = [
    [
      "MILESTONE", "PLATFORM", "COUNTERPART", "STATE", "ISSUES", "PULL REQUESTS",
      "ADDRESS",
    ],
  ]
  for milestone in milestones {
    let who = milestone.id.unwrap_or(milestone.document.title)
    for counterpart in milestone.counterparts {
      let platform = counterpart.platform.unwrap_or("unknown platform")
      match counterpart.reading {
        Read(facts) =>
          rows.push([
            who,
            platform,
            facts.title,
            facts.state.label(),
            "\{facts.totals.closed_work_items} of \{facts.totals.work_items} issues closed",
            "\{facts.totals.merged_pull_requests} of \{facts.totals.pull_requests} pull requests merged",
            facts.address,
          ])
        NotRead(reason) =>
          rows.push([
            who,
            platform,
            counterpart.address,
            "not read",
            "-",
            "-",
            reason,
          ])
        NotReadYet =>
          rows.push([
            who,
            platform,
            counterpart.address,
            "not read",
            "-",
            "-",
            "not read yet",
          ])
        NoReader =>
          rows.push([
            who,
            platform,
            counterpart.address,
            "no reader",
            "-",
            "-",
            "cannot read this platform",
          ])
      }
    }
  }
  if rows.length() == 1 {
    []
  } else {
    columns(rows)
  }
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
  let counterparts = counterpart_lines(selection.milestones)
  if !counterparts.is_empty() {
    lines.push("")
    lines.push("Counterparts")
    for line in counterparts {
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
    Read(
      missing~,
      shared_has_records~,
      set_aside_records~,
      set_aside_discoveries~,
    ) => {
      for record in missing {
        notes.push("The ledger is not complete: \{record}")
      }
      if set_aside_records > 0 || set_aside_discoveries > 0 {
        let parts : Array[String] = []
        if set_aside_records > 0 {
          let word = if set_aside_records == 1 { "record" } else { "records" }
          parts.push("\{set_aside_records} \{word}")
        }
        if set_aside_discoveries > 0 {
          let word = if set_aside_discoveries == 1 {
            "discovery"
          } else {
            "discoveries"
          }
          parts.push("\{set_aside_discoveries} \{word}")
        }
        notes.push("Set aside in this scope: \{parts.join(", ")}.")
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
  for milestone in selection.milestones {
    for counterpart in milestone.counterparts {
      if counterpart.notice() is Some(notice) {
        notes.push(
          "\{milestone.document.name}: \{counterpart.label()}: \{notice}",
        )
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
    attached: false,
    workspace,
    scope: req.scope,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  let mut report = match reply {
    Available(report) => report
    Unavailable(reason) =>
      return command.writer.fail(
        "the planning documents of \{project.title} are unavailable: \{reason}",
      )
  }
  let has_counterparts = report.milestones
    .iter()
    .any(milestone => !milestone.counterparts.is_empty())
  if !report.milestones.is_empty() {
    let refreshed = try
      host.call(server, @app.refresh_counterparts, { workspace, which: Every, })
    catch {
      UnsupportedCommand(reason) => {
        command.writer.message(reason)
        None
      }
      Refused(reason) | NotReachable(reason) => {
        if has_counterparts {
          command.writer.message(
            "Counterparts could not be refreshed: \{reason}",
          )
        }
        None
      }
      failure => return command.launch_failure(failure)
    } noraise {
      Done => Some(())
      Unavailable(reason) => {
        if has_counterparts {
          command.writer.message(
            "Counterparts could not be refreshed: \{reason}",
          )
        }
        None
      }
    }
    if refreshed is Some(_) && has_counterparts {
      let updated = host.call(server, @app.list_planning, {
        attached: false,
        workspace,
        scope: req.scope,
      }) catch {
        failure => return command.launch_failure(failure)
      }
      match updated {
        Available(fresh) => report = fresh
        Unavailable(reason) =>
          command.writer.message(
            "Counterparts could not be reloaded: \{reason}",
          )
      }
    }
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

///|
/// Finds one active milestone by its identifier or by the name or path of its
/// document.
fn planning_milestone_of(
  report : @app.PlanningReport,
  text : String,
) -> @app.PlanningMilestone raise @request.UsageError {
  let wanted = text.trim().to_owned()
  let wanted = match wanted.strip_prefix("./") {
    Some(rest) => rest.to_owned()
    None => wanted
  }
  let mut found = report.milestones
    .iter()
    .filter(milestone => milestone.id == Some(wanted))
    .collect()
  if found.is_empty() {
    let names = (document : @app.PlanningDocument) => {
      [
        document.name,
        "\{document.bundle_label}:\{document.document_path}",
        "\{document.bundle_label}\{document.document_path}",
      ]
    }
    found = report.milestones
      .iter()
      .filter(milestone => names(milestone.document).contains(wanted))
      .collect()
  }
  if found.is_empty() {
    let path = normalize_cli_doc_path(wanted)
    found = report.milestones
      .iter()
      .filter(milestone => milestone.document.document_path == path)
      .collect()
  }
  if found is [milestone] {
    return milestone
  }
  let label_of = (milestone : @app.PlanningMilestone) => {
    match milestone.id {
      Some(id) => "\{id} (\{milestone.document.name})"
      None => milestone.document.name
    }
  }
  let list_of = (milestones : Iter[@app.PlanningMilestone]) => {
    milestones.map(label_of).collect().join(", ")
  }
  let rule = if report.milestones.is_empty() {
    "the project has no active milestone"
  } else if found.is_empty() {
    "the milestones are: \{list_of(report.milestones.iter())}"
  } else {
    "more than one milestone matches: \{list_of(found.iter())}"
  }
  raise InvalidValue("milestone", text, rule)
}

///|
/// Literal arguments shared by PowerShell and POSIX shells. The caller
/// omits the command when an argument contains a single quotation mark.
fn unsafe_cli_arg(arg : String) -> Bool {
  arg
  .iter()
  .any(c => {
    c == '\'' ||
    c == '\u2018' ||
    c == '\u2019' ||
    c == '\u201a' ||
    c == '\u201b' ||
    c < ' ' ||
    c == '\u007f'
  })
}

///|
fn quote_cli_arg(value : String) -> String {
  if !value.is_empty() &&
    value
    .iter()
    .all(c => {
      match c {
        'a'..<='z' | 'A'..<='Z' | '0'..<='9' | '/' | ':' | '.' | '_' | '-' =>
          true
        _ => false
      }
    }) {
    value
  } else {
    "'\{value}'"
  }
}

///|
/// The complete confirmation command for a previewed mapping change.
fn confirm_mapping_command(
  req : @request.PlanningMapRequest,
  fingerprint : String,
) -> String {
  let parts : Array[String] = [
    "mission-control",
    "planning",
    if req.remove {
      "unmap"
    } else {
      "map"
    },
    quote_cli_arg(req.milestone),
  ]
  for address in req.addresses {
    parts.push(quote_cli_arg(address))
  }
  if req.project is Some(project) {
    parts.push("--project")
    parts.push(quote_cli_arg(project))
  }
  if req.instance.instance is Some(instance) {
    parts.push("--instance")
    parts.push(quote_cli_arg(instance.to_string()))
  }
  parts.push("--expected-fingerprint")
  parts.push(quote_cli_arg(fingerprint))
  parts.join(" ")
}

///|
/// Writes a mapping preview to stdout.
fn write_mapping_preview(
  writer : Writer,
  req : @request.PlanningMapRequest,
  preview : @app.MilestoneMappingPreview,
) -> Unit {
  writer.lines.push(Stdout("File: \{preview.file}"))
  writer.lines.push(Stdout("Fingerprint: \{preview.fingerprint}"))
  writer.lines.push(Stdout("Before:"))
  if preview.before.is_empty() {
    writer.lines.push(Stdout("  (no maps_to field)"))
  } else {
    for line in preview.before {
      writer.lines.push(Stdout("  - \{line}"))
    }
  }
  writer.lines.push(Stdout("After:"))
  if preview.after.is_empty() {
    writer.lines.push(Stdout("  (maps_to field removed)"))
  } else {
    for line in preview.after {
      writer.lines.push(Stdout("  + \{line}"))
    }
  }
  for added in preview.added {
    let platform = added.platform.unwrap_or("unknown platform")
    match added.check {
      Found(title~, state~) =>
        writer.lines.push(
          Stdout(
            "Check (\{platform}): \{added.address} -> \{title} (\{state.label()})",
          ),
        )
      NotChecked(reason) =>
        writer.lines.push(
          Stdout("Check (\{platform}): \{added.address} not checked: \{reason}"),
        )
    }
  }
  writer.lines.push(Stdout(""))
  let arguments = [
    req.milestone,
    ..req.addresses,
    req.project.unwrap_or(""),
    req.instance.instance.map(i => i.to_string()).unwrap_or(""),
    preview.fingerprint,
  ]
  if arguments.iter().any(unsafe_cli_arg) {
    writer.lines.push(
      Stdout(
        "To write this change, repeat your command with --expected-fingerprint and the fingerprint above.",
      ),
    )
    return
  }
  writer.lines.push(
    Stdout("To write this change, run in PowerShell or a POSIX shell:"),
  )
  writer.lines.push(
    Stdout("  " + confirm_mapping_command(req, preview.fingerprint)),
  )
}

///|
/// Writes a read-only mapping reply with the lines a person can add by hand.
fn write_mapping_read_only(
  writer : Writer,
  reason : String,
  lines : ReadOnlyArray[String],
) -> Outcome {
  writer.message(reason)
  if !lines.is_empty() {
    writer.lines.push(Stdout("Add these lines to the milestone frontmatter:"))
    for line in lines {
      writer.lines.push(Stdout("  \{line}"))
    }
  }
  writer.done(ExitCode::failure())
}

///|
/// `planning map` and `planning unmap`: preview or write `maps_to` in one
/// milestone document.
async fn planning_map(
  host : Host,
  req : @request.PlanningMapRequest,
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
    attached: false,
    workspace,
    scope: Private,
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
  let milestone = planning_milestone_of(report, req.milestone)
  let change : @app.MilestoneMappingRequest = {
    workspace,
    milestone: milestone.document.name,
    add: if req.remove {
      []
    } else {
      req.addresses
    },
    remove: if req.remove {
      req.addresses
    } else {
      []
    },
  }
  match req.expected_fingerprint {
    None => {
      let preview_reply = host.call(
        server, @app.preview_milestone_mapping, change,
      ) catch {
        failure => return command.launch_failure(failure)
      }
      match preview_reply {
        Ready(preview) => {
          write_mapping_preview(command.writer, req, preview)
          command.writer.done(ExitCode::success())
        }
        Unchanged => {
          command.writer.lines.push(
            Stdout("Nothing to change: the milestone already has this mapping."),
          )
          command.writer.done(ExitCode::success())
        }
        ReadOnly(reason~, lines~) =>
          write_mapping_read_only(command.writer, reason, lines)
        Refused(reason) => command.writer.fail(reason)
      }
    }
    Some(expected_fingerprint) => {
      let save_reply = host.call(server, @app.save_milestone_mapping, {
        change,
        expected_fingerprint,
      }) catch {
        failure => return command.launch_failure(failure)
      }
      match save_reply {
        Saved(file) => {
          command.writer.lines.push(Stdout("Updated \{file}."))
          command.writer.lines.push(
            Stdout(
              "The change is in your working copy. Commit it to share it with the team.",
            ),
          )
          command.writer.done(ExitCode::success())
        }
        NotSaved(Ready(next)) => {
          command.writer.message(
            "The document changed after the preview. Nothing was written; review the new preview below.",
          )
          write_mapping_preview(command.writer, req, next)
          command.writer.done(ExitCode::failure())
        }
        NotSaved(Unchanged) => {
          command.writer.lines.push(
            Stdout("Nothing to change: the milestone already has this mapping."),
          )
          command.writer.done(ExitCode::success())
        }
        NotSaved(ReadOnly(reason~, lines~)) =>
          write_mapping_read_only(command.writer, reason, lines)
        NotSaved(Refused(reason)) => command.writer.fail(reason)
      }
    }
  }
}

///|
/// `planning counterparts`: list open counterparts that each platform offers.
async fn planning_counterparts(
  host : Host,
  req : @request.PlanningCounterpartsRequest,
) -> Outcome raise @request.UsageError {
  let (command, server, _, workspace) = match
    resolve_product_target(
      host,
      req.project,
      req.instance,
      subject="planning counterparts",
    ) {
    Ok(target) => target
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.list_counterpart_choices, {
    workspace,
    from: req.from,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  match reply {
    Unavailable(reason) => command.writer.fail(reason)
    Platforms(platforms) => {
      for i, item in platforms {
        if i > 0 {
          command.writer.lines.push(Stdout(""))
        }
        match item.offer {
          Offered(place~, choices~, more~) => {
            command.writer.lines.push(Stdout("\{item.platform} (\{place})"))
            if choices.is_empty() {
              command.writer.lines.push(Stdout("  no open counterparts"))
            } else {
              let rows = [["ADDRESS", "TITLE", "DUE"]]
              for choice in choices {
                rows.push([
                  choice.address,
                  choice.title,
                  choice.due.unwrap_or("-"),
                ])
              }
              for line in columns(rows) {
                command.writer.lines.push(Stdout("  \{line}"))
              }
            }
            if more {
              command.writer.lines.push(
                Stdout(
                  "  more open counterparts exist; pass an address directly to planning map",
                ),
              )
            }
          }
          NotOffered(reason) => {
            command.writer.lines.push(Stdout("\{item.platform}: \{reason}"))
            if req.from is None && !reason.contains("--from") {
              command.writer.lines.push(
                Stdout(
                  "  Use --from <place> to choose a place (for GitHub, --from <owner>/<name>).",
                ),
              )
            }
          }
        }
      }
      command.writer.done(ExitCode::success())
    }
  }
}
