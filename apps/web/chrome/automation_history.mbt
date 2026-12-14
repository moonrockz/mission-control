///|
fn automation_time(at : @app.UnixMillis) -> String {
  at.iso8601()[:16].to_owned().replace(old="T", new=" ") + " UTC"
}

///|
fn automation_summary(info : @app.TriggerOverview) -> Array[@html.Html] {
  let p = info.permissions
  let permissions = ["Inspect"]
  if p.edit {
    permissions.push("edit")
  }
  if p.evaluate {
    permissions.push("simulate")
  }
  if p.history {
    permissions.push("history")
  }
  if p.adopt {
    permissions.push("adopt")
  }
  if p.pause {
    permissions.push("pause")
  }
  if p.can_resume {
    permissions.push("resume")
  }
  if p.delegate {
    permissions.push("delegate")
  }
  let status = match info.observation {
    Watching => "Watching"
    Interrupted => "Observation interrupted"
    Reconcile => "Check the observation source"
    AwaitingReceipt => "Waiting for a receipt"
    Inactive => "Inactive"
    Unconfirmed => "Observation unconfirmed"
  }
  [
    @html.span(info.event + " · Declared " + info.policy),
    @html.span("Effective policy · " + info.effective.unwrap_or("Unavailable")),
    @html.span(
      status + info.checked.map(t => " · " + automation_time(t)).unwrap_or(""),
    ),
    if info.due is Some(when_) {
      @html.span("Next due · " + automation_time(when_))
    } else {
      @html.nothing
    },
    @html.span("Access · " + permissions.join(", ")),
    @html.span(
      if p.history {
        "Last result · " + info.latest.unwrap_or("No result yet")
      } else {
        "History restricted"
      },
    ),
  ]
}

///|
/// Resolve against the loaded packet. Do not reuse a document index after
/// the user switches projects, or when the packet no longer matches.
fn packet_destination(
  workspace : @app.WorkspaceRef,
  intent : @app.WorkspaceIntent,
  target : @app.TriggerDocument,
) -> (String, Int32, String)? {
  guard workspace == target.workspace && intent.workspace == workspace.workspace else {
    return None
  }
  let matches = intent.items.filter(item => item.id == target.item)
  guard matches is [item] else { return None }
  let mut found = None
  for index, doc in item.packet.documents {
    if doc.step == target.step && doc.role == target.role {
      let digest = @app.TriggerDocument::digest_path(doc.path) catch {
        _ => return None
      }
      guard digest == target.path_digest else { return None }
      if found is Some(_) {
        return None
      }
      found = Some((item.id, index, doc.title))
    }
  }
  found
}

///|
fn automation_evidence(
  model : Model,
  row : @app.TriggerEntry,
  a : @app.TriggerActivity,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  guard a.audit is Some(trace) else { return @html.nothing }
  let body = [
    @html.summary("Execution details"),
    @html.p(trace.event + " · " + automation_time(trace.observed)),
  ]
  for decision in trace.decisions {
    body.push(
      @html.p(
        decision.operation +
        " · " +
        decision.outcome +
        " · " +
        decision.reason,
      ),
    )
    body.push(@html.p(automation_time(decision.at)))
    for
      (label, ref_) in [
        ("Actor", decision.actor),
        ("Grantor", decision.grantor),
        ("Policy", decision.policy),
        ("Target", decision.target),
      ] {
      if ref_ is Some(id) {
        body.push(
          @html.p(
            class="mc-automation-revision",
            label + " · " + id.to_string(),
          ),
        )
      }
    }
  }
  for (label, refs) in [("Input", trace.inputs), ("Output", trace.outputs)] {
    for id in refs {
      body.push(
        @html.p(class="mc-automation-revision", label + " · " + id.to_string()),
      )
    }
  }
  if model.active_workspace_ref() is Some(workspace) &&
    workspace.project == row.project &&
    model.active_live_intent() is Some(intent) {
    for link in trace.documents {
      guard trace.inputs.contains(link.reference) ||
        trace.outputs.contains(link.reference) else {
        continue
      }
      if packet_destination(workspace, intent, link.document)
        is Some((item, index, title)) {
        body.push(
          @html.button(
            type_="button",
            on_click=emit(LivePacketOpened(item, index)),
            "Open artifact · " + title,
          ),
        )
      }
    }
  }
  @html.details(class="mc-automation-evidence", body)
}
