///|
fn automation_text(row : @app.TriggerEntry) -> String {
  let key = row.run.to_string() +
    "  " +
    row.rule.text +
    "  " +
    row.revision.to_string()
  match row.detail {
    Adoption(a) => {
      let obsolete = a.obsolete
        .iter()
        .map(id => id.to_string())
        .collect()
        .join(", ")
      let running = a.in_flight
        .iter()
        .map(id => id.to_string())
        .collect()
        .join(", ")
      key +
      "  previous " +
      a.previous +
      "  issued " +
      a.issued.to_int64().to_string() +
      "  review " +
      a.review.to_string() +
      (if a.permitted { "" } else { "  adoption unavailable" }) +
      (if obsolete.is_empty() { "" } else { "  obsolete " + obsolete }) +
      (if running.is_empty() { "" } else { "  in flight " + running }) +
      "\n" +
      a.definition
    }
    Evaluation(e) => {
      let rights = e.rights.iter().map(r => r.text).collect().join(", ")
      let missing = e.missing.iter().map(r => r.text).collect().join(", ")
      key +
      "  source match " +
      e.matches.to_string() +
      "  conditions " +
      e.conditions +
      "  " +
      e.operation.text +
      "  " +
      e.policy +
      "  rights " +
      rights +
      (if missing.is_empty() { "" } else { "  missing " + missing }) +
      (if e.paused { "  paused" } else { "" }) +
      e.request.map(id => "  request " + id.to_string()).unwrap_or("")
    }
    Definition(d) => {
      let state = if d.paused { "paused" } else { "active" }
      let overview = match d.overview {
        None => ""
        Some(o) => {
          let permissions = ["inspect"]
          let p = o.permissions
          if p.edit {
            permissions.push("edit")
          }
          if p.adopt {
            permissions.push("adopt")
          }
          if p.evaluate {
            permissions.push("evaluate")
          }
          if p.history {
            permissions.push("history")
          }
          if p.delegate {
            permissions.push("delegate")
          }
          if p.pause {
            permissions.push("pause")
          }
          if p.can_resume {
            permissions.push("resume")
          }
          let source = match o.observation {
            Unconfirmed => "unconfirmed"
            Watching => "watching"
            Inactive => "inactive"
            AwaitingReceipt => "awaiting receipt"
            Interrupted => "interrupted"
            Reconcile => "reconciliation needed"
          }
          "  " +
          o.event +
          "  " +
          source +
          "  declared " +
          o.policy +
          "  effective " +
          o.effective.unwrap_or("unavailable") +
          "  access " +
          permissions.join(", ") +
          o.due.map(t => "  due " + t.iso8601()).unwrap_or("") +
          o.latest.map(t => "  latest " + t).unwrap_or("")
        }
      }
      key +
      "  " +
      state +
      overview +
      d.definition.map(s => "\n" + s).unwrap_or("")
    }
    Activity(a) =>
      key +
      "  " +
      a.request.to_string() +
      "  " +
      a.status +
      a.reason.map(r => "  " + r).unwrap_or("") +
      a.answer.map(r => "  " + r.text).unwrap_or("") +
      a.audit
      .map(trace => {
        let lines = ["", trace.observed.iso8601() + "  " + trace.event]
        for d in trace.decisions {
          lines.push(
            d.at.iso8601() +
            "  " +
            d.operation +
            "  " +
            d.outcome +
            "  " +
            d.reason,
          )
          for
            (label, ref_) in [
              ("actor", d.actor),
              ("grantor", d.grantor),
              ("policy", d.policy),
              ("target", d.target),
            ] {
            if ref_ is Some(id) {
              lines.push("  " + label + " " + id.to_string())
            }
          }
        }
        for
          (label, refs) in [("input", trace.inputs), ("output", trace.outputs)] {
          for id in refs {
            lines.push("  " + label + " " + id.to_string())
          }
        }
        lines.join("\n")
      })
      .unwrap_or("")
    Approval(a) =>
      key +
      "  " +
      a.request.to_string() +
      "  " +
      a.operation.text +
      "  destination " +
      a.destination.to_string() +
      "  worker " +
      a.worker.to_string() +
      "  expires " +
      a.expires.to_int64().to_string() +
      "  review " +
      a.review.to_string()
    Action(a) => key + "  " + a.request.to_string() + "  " + a.text
  }
}

///|
async fn automation(
  host : Host,
  req : @request.AutomationRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, req.instance)
  let (server, projects) = command.projects() catch {
    failure => return command.launch_failure(failure)
  }
  let project = match
    resolve_run_project(host, command, server, projects, req.project) {
    Ok(p) => p.id
    Err(outcome) => return outcome
  }
  match req.operation {
    Improve(verb, id, fields) => {
      guard @app.improvement_request(project, id, verb, fields) is Some(input) else {
        raise @request.UsageError::InvalidValue(
          "operation",
          verb.name(),
          "check the operation fields and request ID",
        )
      }
      let report = host.call(server, @app.improvements, input) catch {
        failure => return command.launch_failure(failure)
      }
      guard report.project == project &&
        report.request == id &&
        report.operation == verb else {
        raise @request.UsageError::InvalidValue(
          "response", "", "mismatched improvement response",
        )
      }
      let lines = [
        verb.label() + " · " + project.to_string() + " · request " + id,
      ]
      if report.preview is Some(preview) {
        lines.push("Preview " + preview.to_string())
      }
      for row in report.rows {
        // Older servers only send the original evidence and learning rows.
        if !report.feedback.is_empty() && row.kind is (Evidence | Learning) {
          continue
        }
        lines.push(
          row.title +
          "  " +
          row.id +
          "\n" +
          row.detail +
          row.next
          .map(n => {
            "\n" + (if row.waiting { "Waiting · " } else { "Next · " }) + n
          })
          .unwrap_or(""),
        )
      }
      for item in report.feedback {
        let next = match item.action {
          Some(Review) => "\nYour decision · Review"
          Some(Check) => "\nYour check · Return to the journey"
          Some(FollowUp) => "\nYour check · Follow up"
          None => ""
        }
        let kind = match item.kind {
          Observation => "Observation"
          Claim => "Claim"
          Decision => "Decision"
          Wave => "Feedback wave"
          IntentLink => "Outcome"
          Preview => "Preview"
          Handoff => "Feedback handoff"
          Delivery => "Delivery"
          Attempt => "Return check"
        }
        lines.push(
          kind +
          " · " +
          item.state +
          " · " +
          item.title +
          "  " +
          item.id +
          "\n" +
          item.detail +
          next,
        )
      }
      if report.rows.is_empty() && report.feedback.is_empty() {
        lines.push("No visible improvement work.")
      }
      command.writer.record(Improvement(report), lines.join("\n\n"))
    }
    Draft(draft) => {
      guard draft.workspace.project == project else {
        raise @request.UsageError::Conflict("--draft", "selected project")
      }
      let diff = host.call(server, @app.preview_trigger_edit, draft) catch {
        failure => return command.launch_failure(failure)
      }
      let text = diff.draft.file +
        "  line " +
        diff.line.to_string() +
        "  " +
        diff.rule.text +
        "  " +
        diff.revision.to_string() +
        "  issued " +
        diff.issued.to_int64().to_string() +
        "  review " +
        diff.review.to_string() +
        (if diff.permitted {
          "  future runs only"
        } else {
          "  saving unavailable"
        }) +
        "\n- " +
        diff.removed +
        "\n+ " +
        diff.inserted +
        "\nEffective rule\n" +
        diff.effective
      command.writer.record(TriggerEdit(diff), text)
    }
    Save(input) => {
      guard input.draft.workspace.project == project else {
        raise @request.UsageError::Conflict("--draft", "selected project")
      }
      let receipt = host.call(server, @app.save_trigger_edit, input) catch {
        failure => return command.launch_failure(failure)
      }
      command.writer.record(
        TriggerReceipt(receipt),
        "Saved for future runs  " + receipt.reference.to_string(),
      )
    }
    Adoption(run, rule, revision) => {
      let review = host.call(server, @app.preview_adoption, {
        project,
        run,
        rule,
        revision,
      }) catch {
        failure => return command.launch_failure(failure)
      }
      let row : @app.TriggerEntry = {
        project,
        run,
        rule,
        revision,
        detail: Adoption(review),
      }
      command.writer.record(TriggerEntry(row), automation_text(row))
    }
    Preview(run, rule, revision, _) | Evaluate(run, rule, revision) => {
      let selection : @app.TriggerSelection = { project, run, rule, revision, }
      let report = match req.operation {
        Preview(_, _, _, sample) =>
          host.call(server, @app.simulate_trigger, { selection, sample, }) catch {
            failure => return command.launch_failure(failure)
          }
        _ =>
          host.call(server, @app.evaluate_trigger, selection) catch {
            failure => return command.launch_failure(failure)
          }
      }
      let row : @app.TriggerEntry = {
        project,
        run,
        rule,
        revision,
        detail: Evaluation(report),
      }
      command.writer.record(TriggerEntry(row), automation_text(row))
    }
    Read(run, query) => {
      let report = host.call(server, @app.read_triggers, {
        project,
        run,
        query,
      }) catch {
        failure => return command.launch_failure(failure)
      }
      let entries = report.entries
      if entries.is_empty() {
        command.writer.message("No matching triggers or pending items.")
      }
      for entry in entries {
        command.writer.record(TriggerEntry(entry), automation_text(entry))
      }
    }
    Write(run, rule, revision, mutation, control) => {
      let receipt = host.call(server, @app.control_trigger, {
        project,
        run,
        rule,
        revision,
        mutation,
        control,
      }) catch {
        failure => return command.launch_failure(failure)
      }
      command.writer.record(
        TriggerReceipt(receipt),
        "Recorded " + receipt.reference.to_string(),
      )
    }
  }
  command.writer.done(ExitCode::success())
}
