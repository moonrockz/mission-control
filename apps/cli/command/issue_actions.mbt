///|
priv enum IssueAction {
  NewProposal
  Existing
  RelatedWork
  ImportDraft
  Compare
  RequestReview
  MarkReady
  Bind
  Follow
  NextAction
  Checks
  Refresh
}

///|
fn issue_actions(row : @app.IssuePlanRow) -> Array[(String, IssueAction)] {
  let actions : Array[(String, IssueAction)] = []
  if row.pending {
    actions.push(("Retry interrupted proposal", NewProposal))
  } else if row.slug is None && row.work.promotion is None {
    actions.append([
      ("New change", NewProposal),
      ("Link existing", Existing),
      ("Find related work", RelatedWork),
    ])
  } else if row.proposal is Some(_) &&
    (
      row.work.promotion is None ||
      row.work.promotion is Some({ complete: false, .. })
    ) {
    actions.push(("Import to Knowledge", ImportDraft))
  } else if row.drift && row.product is Some(_) && row.proposal is Some(_) {
    actions.push(("Compare versions", Compare))
  } else if !row.drift && row.work.delivery is None && row.product is Some(_) {
    actions.push(("Request handoff review", RequestReview))
    if row.ready && row.reviewed && !row.handed_off {
      actions.push(("Hand off the reviewed revision", Bind))
    } else if !row.ready && row.reviewed {
      actions.push(("Mark reviewed Draft Ready", MarkReady))
    }
  }
  actions.push(
    (
      if row.followed {
        "Stop following"
      } else {
        "Follow privately on Today"
      },
      Follow,
    ),
  )
  actions.push(("What needs me?", NextAction))
  if row.work.delivery is Some(_) {
    actions.push(("Explain checks", Checks))
  }
  actions.push(("Refresh", Refresh))
  actions
}

///|
async fn IssueSession::details(
  self : IssueSession,
  row : @app.IssuePlanRow,
) -> Unit noraise {
  self.say(work_text(row.work))
  if row.followed {
    self.say("Following privately · Following alone creates no obligation.")
  }
  if row.slug is Some(slug) {
    self.say(
      "OpenSpec · \{slug} · \{row.tasks_done}/\{row.tasks_total} tasks",
    )
    if row.proposal is Some(text) {
      self.say(text)
    }
  }
  if row.work.promotion is Some(_) {
    let status = if row.ready { "Ready" } else { "Draft" }
    let handoff = if row.handed_off {
      "Recorded"
    } else if row.reviewed {
      "Revision recorded for review. Handoff pending."
    } else {
      "Pending review"
    }
    self.say(
      "Knowledge · " +
      status +
      "\nPurpose · " +
      row.purpose +
      "\nScope · " +
      row.scope +
      "\nHandoff · " +
      handoff,
    )
  }
  if row.pull_request is Some(pr) {
    self.say("Pull request · " + pr)
  }
  if row.drift {
    self.say(
      "The proposal and Knowledge differ. Compare versions before handoff.",
    )
  }
  if row.notice is Some(notice) {
    self.say(notice)
  }
}

///|
async fn IssueSession::selected(
  self : IssueSession,
  id : @app.WorkItemRef,
) -> Unit raise LaunchFailure {
  while !self.ended {
    let current = self.request(Open(id))
    guard current.rows.length() == 1 &&
      current.rows[0].work.id == Some(id) &&
      self.identity(current.rows[0]) == id else {
      raise Refused("Could not open that item. Inspect the issue again.")
    }
    let row = current.rows[0]
    self.details(row)
    guard self.choose(
        "Choose the next step",
        issue_actions(row),
        enter="leave the item",
      )
      is Some(action) else {
      return
    }
    match action {
      NewProposal => {
        let slug = if row.pending {
          self.say(
            "Re-enter the same proposal for the reserved change. A different proposal cannot replace it.",
          )
          row.slug.unwrap_or("")
        } else {
          self.ask("New change slug (Enter to go back)")
        }
        if !slug.is_empty() {
          self.edit(
            id,
            CreateProposal({
              slug,
              why: "",
              changes: "",
              examples: "",
              questions: "",
            }),
            reserved=row.pending,
          )
        }
      }
      Existing | RelatedWork => {
        guard !current.candidates.is_empty() else {
          self.say(
            "No proposals available. Start a new change or check access.",
          )
          continue
        }
        let options = current.candidates
          .iter()
          .map(slug => (slug, slug))
          .to_array()
        guard self.choose("Compare an existing proposal", options) is Some(slug) else {
          continue
        }
        if action is RelatedWork {
          self.explain(id, Related, candidate=slug)
        }
        ignore(self.save(id, Link(slug)))
      }
      ImportDraft => {
        guard !current.bundles.is_empty() else {
          self.say(
            "No writable product bundle. Check your access or add a local bundle.",
          )
          continue
        }
        let options = current.bundles
          .iter()
          .map(bundle => (bundle, bundle))
          .to_array()
        guard self.choose("Choose a writable product bundle", options)
          is Some(bundle) else {
          continue
        }
        self.edit(
          id,
          Import({
            comparison: row.comparison,
            bundle,
            purpose: row.purpose,
            scope: row.scope,
            producer: "",
          }),
        )
      }
      Compare => {
        self.say(
          "Compare the proposal above with the saved Purpose and Scope. Check every exclusion.",
        )
        guard self.choose(
            "Review differences",
            [("Reconcile", false), ("Explain changes", true)],
            enter="defer",
          )
          is Some(explain) else {
          continue
        }
        if explain {
          self.explain(id, ExplainChanges)
          continue
        }
        guard row.work.promotion is Some(saved) else { continue }
        let bundle = match saved.path.rev_find("/") {
          Some(at) => saved.path[:at].to_owned()
          None => ""
        }
        self.edit(
          id,
          Reconcile({
            comparison: row.comparison,
            bundle,
            purpose: row.purpose,
            scope: row.scope,
            producer: "",
          }),
        )
      }
      RequestReview => {
        let producer = self.ask("Producer reference (Enter to go back)")
        if !producer.is_empty() {
          ignore(self.save(id, Review(producer)))
        }
      }
      MarkReady => {
        self.say(
          "Only mark the Draft Ready after review. Record the new revision before handoff.",
        )
        let producer = self.ask("Producer reference (Enter to go back)")
        if !producer.is_empty() {
          ignore(self.save(id, MarkReady(producer)))
        }
      }
      Bind => {
        guard row.work.promotion is Some(p) &&
          p.current_revision is Some(revision) else {
          self.say("Record the current revision before handoff.")
          continue
        }
        let producer = self.ask(
          "Producer reference for revision \{revision} (Enter to go back)",
        )
        if producer.is_empty() {
          continue
        }
        let evidence = self.ask("Review evidence reference")
        let checks = self
          .ask("Required check names, separated by commas")
          .split(",")
          .map(s => s.trim().to_owned())
          .filter(s => !s.is_empty())
          .to_array()
        ignore(
          self.save(id, Handoff({ revision, producer, evidence, checks, })),
        )
      }
      Follow => ignore(self.request(Follow(id, !row.followed)))
      NextAction => self.explain(id, NextAction)
      Checks => self.explain(id, ExplainChecks)
      Refresh => ()
    }
  }
}

///|
/// Preview an immutable edit and submit it once with the exact returned stamp.
async fn IssueSession::save(
  self : IssueSession,
  id : @app.WorkItemRef,
  edit : @app.IssueEdit,
) -> Bool raise LaunchFailure {
  if self.ended {
    return false
  }
  let preview = self.request(Preview(id, edit)) catch {
    Refused(reason) => {
      self.say(reason + "\nCheck the input or refresh to compare again.")
      return false
    }
    err => raise err
  }
  guard preview.preview is Some(text) &&
    !text.is_empty() &&
    !preview.stamp.is_empty() else {
    self.say("No current preview. Refresh to compare again.")
    return false
  }
  self.say("Review before saving\n" + text)
  let question = match edit {
    CreateProposal(_) => "Create this proposal?"
    Link(_) => "Link this existing proposal without changing its files?"
    Import(_) => "Create the linked Draft?"
    Reconcile(_) => "Reconcile this content and require a fresh review?"
    Review(_) => "Record this revision for review?"
    MarkReady(_) =>
      "Mark this reviewed Draft Ready without authorizing delivery?"
    Handoff(_) => "Bind the reviewed revision and checks to this change?"
  }
  guard self.confirm(question) else { return false }
  ignore(self.request(Confirm(id, edit, preview.stamp))) catch {
    Refused(reason) => {
      self.say(reason + "\nRefresh and review a new comparison.")
      return false
    }
    err => raise err
  }
  self.say("Saved. Reopening this issue.")
  true
}
