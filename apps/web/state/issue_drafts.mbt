///|
/// Unsaved form input is scoped to a verified work item in one workspace.
/// Never cache the server snapshot, source selection, approvals or credentials.
#derive(Eq, Debug)
priv struct IssueDraft {
  target : @app.WorkspaceRef
  id : @app.WorkItemRef
  proposal : @app.IssueProposal
  purpose : String?
  scope : String?
  bundle : String
  producer : String
  evidence : String
  checks : String
}

///|
fn IssueDesk::retain_edits(self : IssueDesk, plan : IssuePlan) -> IssueDesk {
  guard !(plan.assist.decision() is Some(NextAction)) &&
    plan.row is Some(row) &&
    row.work.id is Some(id) else {
    self
  }
  let other = self.drafts.filter(d => d.target != plan.target || d.id != id)
  let empty = IssuePlan::initial(plan.target)
  let draft : IssueDraft = {
    target: plan.target,
    id,
    proposal: if row.slug is None || row.pending {
      plan.proposal
    } else {
      empty.proposal
    },
    purpose: if plan.intent.purpose != row.purpose {
      Some(plan.intent.purpose)
    } else {
      None
    },
    scope: if plan.intent.scope != row.scope {
      Some(plan.intent.scope)
    } else {
      None
    },
    bundle: plan.intent.bundle,
    producer: plan.intent.producer,
    evidence: plan.evidence,
    checks: plan.checks,
  }
  let changed = draft.proposal != empty.proposal ||
    draft.scope is Some(_) ||
    draft.purpose is Some(_) ||
    !draft.producer.is_empty() ||
    !draft.checks.is_empty() ||
    !draft.evidence.is_empty() ||
    draft.bundle != plan.bundles.get(0).unwrap_or("")
  {
    ..self,
    drafts: if changed {
      ReadOnlyArray::from_array([..other, draft])
    } else {
      other
    },
  }
}

///|
/// Reapply local edits only after a fresh, authorized response for this ID.
fn IssueDesk::restore_edits(self : IssueDesk, plan : IssuePlan) -> IssuePlan {
  guard plan.row is Some(row) &&
    row.work.id is Some(id) &&
    self.drafts.iter().find_first(d => d.target == plan.target && d.id == id)
    is Some(draft) else {
    plan
  }
  let intent = {
    ..plan.intent,
    producer: draft.producer,
    bundle: if plan.bundles.contains(draft.bundle) {
      draft.bundle
    } else {
      plan.intent.bundle
    },
    scope: draft.scope.unwrap_or(row.scope),
    purpose: draft.purpose.unwrap_or(row.purpose),
  }
  {
    ..plan,
    proposal: draft.proposal,
    intent,
    evidence: draft.evidence,
    checks: draft.checks,
  }
}

///|
/// A failed read or preview invalidates every displayed fact and approval.
/// Reopening can only request the original work item, never a different URL.
fn IssuePlan::restricted(self : IssuePlan, reason : String) -> IssuePlan {
  let retry = match self.row.bind(r => r.work.id) {
    Some(id) => Some(id)
    None => self.retry
  }
  {
    ..IssuePlan::initial(self.target),
    page: self.page,
    retry,
    problem: Some(reason),
  }
}
