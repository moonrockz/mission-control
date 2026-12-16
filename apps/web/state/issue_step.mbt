///|
fn Model::issue_reply(
  self : Model,
  plan : IssuePlan,
  action : @app.IssuePlanAction,
  result : Result[@app.IssuePlanReply, String],
) -> (Model, Array[Effect]) {
  guard result is Ok(reply) else {
    let reason = match result {
      Err(s) if action is (Suggest(_, _, _) | Recheck(_, _, _) | Sources(_, _)) =>
        @app.safe_assist_failure(s).unwrap_or(
          "The sources or connection may have changed. Review the sources again or continue manually.",
        )
      Err(s) => s
      _ => "Read the issue again."
    }
    let plan = match action {
      Inspect(_) | Track(_, _) =>
        {
          ..IssuePlan::initial(plan.target),
          url: plan.url,
          expected_node: plan.expected_node,
        }
      Suggest(_, _, _) if result is Err(text) &&
        @app.safe_assist_failure(text) is Some(_) =>
        { ..plan, assist: plan.assist.restart(), }
      _ => plan.restricted(reason)
    }
    let hidden = self.issues.lists.filter(list => list.target != plan.target)
    let (next, fx) = { ..self, issues: { ..self.issues, lists: hidden, }, }.show_issue({
        ..plan,
        problem: Some(reason),
      },
    )
    let (next, refresh) = next.list_issues(plan.target)
    return (next, [..fx, refresh])
  }
  match action {
    Preview(_, edit) => {
      guard reply.preview is Some(text) && !reply.stamp.is_empty() else {
        return self.show_issue({
          ..plan,
          problem: Some("No preview was returned. Inspect the current record."),
        })
      }
      self.show_issue({
        ..plan,
        preview: Some({ edit, text, stamp: reply.stamp, }),
        notice: reply.notice,
      })
    }
    Suggest(_, _, _) | Sources(_, _) | Recheck(_, _, _) =>
      self.issue_assist_reply(plan, action, reply)
    Cancel(_) | List => (self, [])
    Inspect(_) | Track(_, _) | Open(_) | Confirm(_, _, _) | Follow(_, _) => {
      guard reply.rows is [row] &&
        row.work.source is Issue(issue) &&
        (plan.retry is None || plan.retry == row.work.id) else {
        return self.show_issue({
          ..IssuePlan::initial(plan.target),
          problem: Some("Choose one accessible GitHub issue."),
        })
      }
      if plan.expected_node is Some(node) && node != issue.node_id {
        return self.show_issue({
          ..IssuePlan::initial(plan.target),
          problem: Some(
            "The assignment now points to a different issue. Refresh Today and select it again.",
          ),
        })
      }
      let page : IssuePage = match action {
        Confirm(_, CreateProposal(_) | Link(_), _) => Proposal
        Confirm(_, Handoff(_), _) => Evidence
        Confirm(_, _, _) => IntentDraft
        _ => plan.page
      }
      let candidate = if reply.candidates.contains(plan.candidate) {
        plan.candidate
      } else {
        reply.candidates.get(0).unwrap_or("")
      }
      let bundle = if reply.bundles.contains(plan.intent.bundle) {
        plan.intent.bundle
      } else {
        reply.bundles.get(0).unwrap_or("")
      }
      let intent = {
        ..plan.intent,
        purpose: row.purpose,
        scope: row.scope,
        bundle,
        comparison: row.comparison,
      }
      let updated = {
        ..plan,
        page,
        retry: None,
        row: Some(row),
        url: issue.url,
        candidates: reply.candidates,
        bundles: reply.bundles,
        candidate,
        intent,
        preview: None,
        notice: reply.notice,
      }
      let updated = if action is Confirm(_, _, _) {
        updated
      } else {
        self.issues.restore_edits(updated)
      }
      let updated = if row.pending {
        {
          ..updated,
          existing: false,
          proposal: {
            ..updated.proposal,
            slug: row.slug.unwrap_or(updated.proposal.slug),
          },
        }
      } else {
        updated
      }
      let saved : SavedIssue = { target: plan.target, issue, row, }
      let selected = {
        ..self,
        today_selection: Some(saved.key()),
        issues: self.issues.remember(saved),
      }
      let (next, fx) = selected.show_issue(updated)
      if row.work.id is Some(_) {
        let (asked, refresh) = next.list_issues(plan.target)
        return (asked, [..fx, refresh])
      }
      (next, fx)
    }
  }
}

///|
fn IssuePlan::edit(
  self : IssuePlan,
  field : IssueField,
  text : String,
) -> IssuePlan {
  let p = self.proposal
  let i = self.intent
  match field {
    Url => { ..IssuePlan::initial(self.target), url: text, }
    Candidate => { ..self, candidate: text, }
    Slug => { ..self, proposal: { ..p, slug: text, }, }
    Why => { ..self, proposal: { ..p, why: text, }, }
    Changes => { ..self, proposal: { ..p, changes: text, }, }
    Examples => { ..self, proposal: { ..p, examples: text, }, }
    Questions => { ..self, proposal: { ..p, questions: text, }, }
    Purpose => { ..self, intent: { ..i, purpose: text, }, }
    Scope => { ..self, intent: { ..i, scope: text, }, }
    Bundle => { ..self, intent: { ..i, bundle: text, }, }
    Producer => { ..self, intent: { ..i, producer: text, }, }
    Evidence => { ..self, evidence: text, }
    Checks => { ..self, checks: text, }
    Excerpt | Answer => self
  }
}

///|
fn Model::step_issue(
  self : Model,
  event : IssueEvent,
) -> (Model, Array[Effect]) {
  match event {
    Reply(epoch, target, result) => {
      if self.issues.plan is Some(plan) &&
        plan.target == target &&
        plan.pending is Some((current, action)) &&
        current == epoch {
        return self.issue_reply({ ..plan, pending: None, }, action, result)
      }
      return (self.receive_issues(target, epoch, result), [])
    }
    Start(target)
    | InspectWork(target, _, _)
    | Visit({ target, .. }, _)
    | VisitAssist({ target, .. }) => {
      guard !self.home_scope_locked() &&
        self.issue_workspaces().iter().any(w => w.0 == target) else {
        return (self, [])
      }
      let plan = IssuePlan::initial(target)
      match event {
        InspectWork(_, url, node) =>
          return self.ask_issue(
            { ..plan, url, expected_node: Some(node), },
            Inspect(url),
          )
        Visit(saved, _) | VisitAssist(saved) => {
          guard saved.row.work.id is Some(id) else { return (self, []) }
          let base = { ..self, today_selection: Some(saved.key()), }
          if event is VisitAssist(_) {
            let row = saved.row
            let intent = {
              ..plan.intent,
              purpose: row.purpose,
              scope: row.scope,
              comparison: row.comparison,
            }
            let current = self.issues.restore_edits({
              ..plan,
              row: Some(row),
              url: saved.issue.url,
              intent,
            })
            return base.step_issue_assist(current, Assist(NextAction))
          }
          let page = match event {
            Visit(_, p) => p
            _ => Intake
          }
          return base.ask_issue({ ..plan, page, retry: Some(id), }, Open(id))
        }
        _ => {
          let (asked, effect) = self.list_issues(target)
          let (shown, fx) = asked.show_issue(plan)
          return (shown, [..fx, effect])
        }
      }
    }
    _ => ()
  }
  guard self.issues.plan is Some(plan) else { return (self, []) }
  if event is Preferences {
    return step_alone(self, OpenSettingsTab(ClaudeCode))
  }
  if event is Today {
    let (next, fx) = self.do_action(SetHomeView(Today))
    let key = plan.row
      .bind(row => row.work.source.node_id())
      .map(id => TodayKey::Issue(plan.target, id))
    let next = {
      ..next,
      issues: { ..next.issues, plan: None, },
      today_selection: if key is Some(_) {
        key
      } else {
        self.today_selection
      },
      today_project: if self.today_project is Some(_) {
        Some(plan.target.project)
      } else {
        None
      },
    }
    let target = if next.today().selection() == key && key is Some(_) {
      FocusTarget::TodaySelection.id()
    } else {
      "mc-track-issue"
    }
    return (next, [..fx, FocusElementId(target), ShowElement(target)])
  }
  if event is Leave {
    return ({ ..self, issues: { ..self.issues, plan: None, }, }, [KeepFocus])
  }
  if event is EndAssist {
    if plan.assist.decision() is Some(NextAction) {
      return self.step_issue(Today)
    }
    let (next, _) = self.show_issue({
      ..plan,
      assist: Closed,
      pending: None,
      problem: None,
    })
    return (next, [FocusElementId("mc-issue-assist")])
  }
  guard plan.pending is None else { return (self, []) }
  if plan.retry is Some(id) && event is Refresh {
    return self.ask_issue(plan, Open(id))
  }
  if !(plan.assist is Closed) || event is Assist(_) {
    return self.step_issue_assist(plan, event)
  }
  let plan = { ..plan, problem: None, notice: None, }
  match event {
    Page(page) => return self.show_issue({ ..plan, page, preview: None, })
    Back => return self.show_issue({ ..plan, preview: None, })
    Edit(field, text) if plan.preview is None =>
      return self.show_issue(plan.edit(field, text), focus=false)
    Existing(existing) if plan.preview is None &&
      !(plan.row is Some({ pending: true, .. })) =>
      return self.show_issue({ ..plan, existing, }, focus=false)
    Inspect =>
      return self.ask_issue(
        { ..plan, row: None, preview: None, },
        Inspect(plan.url.trim().to_owned()),
      )
    _ => ()
  }
  guard plan.row is Some(row) else { return (self, []) }
  if event is Track(page) &&
    row.work.source is Issue(issue) &&
    row.work.id is None {
    return self.ask_issue({ ..plan, page, }, Track(issue.url, issue.node_id))
  }
  guard row.work.id is Some(id) else { return (self, []) }
  let edit : @app.IssueEdit = match event {
    Refresh => return self.ask_issue({ ..plan, preview: None, }, Open(id))
    Follow(follow) => return self.ask_issue(plan, Follow(id, follow))
    RecordReview => Review(plan.intent.producer)
    MarkReady if row.reviewed && !row.ready => MarkReady(plan.intent.producer)
    Handoff if row.ready && row.reviewed => {
      guard row.work.promotion is Some({ current_revision: Some(revision), .. }) else {
        return self.show_issue({
          ..plan,
          problem: Some("Review the current revision first."),
        })
      }
      let checks = plan.checks
        .split(",")
        .map(s => s.trim().to_owned())
        .filter(s => !s.is_empty())
        .collect()
      Handoff({
        revision,
        producer: plan.intent.producer,
        evidence: plan.evidence,
        checks,
      })
    }
    Preview =>
      match plan.page {
        Proposal if plan.existing => Link(plan.candidate)
        Proposal => CreateProposal(plan.proposal)
        IntentDraft => Import(plan.intent)
        Compare => Reconcile(plan.intent)
        _ => return (self, [])
      }
    Confirm if plan.preview is Some(preview) =>
      return self.ask_issue(plan, Confirm(id, preview.edit, preview.stamp))
    _ => return (self, [])
  }
  self.ask_issue(plan, Preview(id, edit))
}
