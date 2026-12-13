///|
fn reason_code(reason : Refusal) -> String {
  match reason {
    NotOwner => "not-owner"
    InvalidScope => "scope-refused"
    InvalidValidity => "expired"
    MissingRight(_) => "missing-right"
    UnavailableAuthority => "authority-unavailable"
    AlreadyDecided => "already-decided"
    StaleApproval => "stale-approval"
  }
}

///|
fn provider_reason(reason : @auth.Reason) -> String {
  match reason {
    GrantMatched => "grant-matched"
    MissingCredential => "missing-credential"
    RejectedCredential => "rejected-credential"
    ProviderUnavailable => "provider-unavailable"
    NoPolicy => "no-policy"
    AuthorityUnavailable => "authority-unavailable"
    ProfileMismatch => "profile-mismatch"
    NotYetValid => "not-yet-valid"
    Expired => "expired"
    UnknownOperation => "unknown-operation"
    UnknownTarget => "unknown-target"
    InsufficientScope => "insufficient-scope"
    NoCoveringGrant => "no-covering-grant"
  }
}

///|
/// Record only opaque evidence. A failed secondary check, such as disclosure,
/// takes precedence over the initial action right in the audit record.
fn Dispatch::audit(
  self : Dispatch,
  request : @execution.Request,
  assessment : Assessment,
) -> @execution.Event raise Refusal {
  let ctx = self.context
  let checks = assessment.checks
  let (op, destination) = effect_of(request.rule.action, request.run)
  let selected = match checks.iter().find_first(d => !d.allowed()) {
    Some(d) => Some(d)
    None => Some(ctx.decide(op, destination)) catch { _ => None }
  }
  let mut actor = match ctx.caller {
    Verified(a) => Some(principal_id(a.actor()))
    _ => None
  }
  let mut grantor = None
  let mut grant = None
  let mut policy = None
  let mut target = None
  let mut operation = op.name()
  if selected is Some(check) {
    operation = check.entitlement.text()
    if check.actor is Some(person) {
      actor = Some(principal_id(person))
    }
    if check.grantor is Some(owner) {
      grantor = Some(principal_id(owner))
    }
    if check.grant is Some(id) {
      grant = Some(hash_fields([id.text()]))
    }
    if check.revision is Some(rev) {
      policy = Some(hash_fields([rev.text()]))
    }
    let r = check.resource
    target = Some(hash_fields([r.tenant.text(), r.kind.text(), r.id.text()]))
  }
  let (outcome, code) : (@execution.Authorization, String) = match
    assessment.result {
    Indeterminate => (Indeterminate, "authority-unavailable")
    Denied(why) => (Denied, reason_code(why))
    Notify => (Notify, "notify")
    Automatic => (Automatic, "automatic")
    Preauthorized(g) => {
      grant = Some(g.id)
      grantor = Some(principal_id(g.owner))
      target = Some(g.scope.binding(g.owner).target)
      (Preauthorized(g.id), "preauthorized")
    }
    Awaiting(_) | Consume(_) => raise InvalidScope
  }
  let reason = match selected {
    Some(check) if !check.allowed() => provider_reason(check.reason)
    _ => code
  }
  Assessed({
    request: request.id,
    run: request.run,
    revision: request.rule.revision,
    at: ctx.now,
    actor,
    grantor,
    grant,
    policy,
    resource: target,
    operation: evidence(operation),
    reason: evidence(reason),
    outcome,
  })
}

///|
/// Without a current worker snapshot there is no current policy to cite.
/// Keep the destination of an existing review and leave the work queued.
pub fn unavailable(
  request : @execution.Request,
  prior : @execution.ConsentRecord?,
  now : @app.UnixMillis,
) -> @execution.Event raise Refusal {
  let (operation, _) = effect_of(request.rule.action, request.run)
  Assessed({
    request: request.id,
    run: request.run,
    revision: request.rule.revision,
    at: now,
    actor: None,
    grantor: None,
    grant: None,
    policy: None,
    resource: prior.map(record => record.review.resource),
    operation: evidence(operation.name()),
    reason: evidence("authority-unavailable"),
    outcome: Indeterminate,
  })
}
