// Pure RACI assignment resolution, response-time authority checking,
// three-valued reviewer independence evaluation, distinct-actor/principal
// participation matching, and idempotency-first response admission.

///|
fn push_unique_actor(list : Array[ActorId], id : ActorId) -> Unit {
  if !list.contains(id) {
    list.push(id)
  }
}

///|
fn push_unique_role(list : Array[OrgRoleId], id : OrgRoleId) -> Unit {
  if !list.contains(id) {
    list.push(id)
  }
}

///|
fn collect_delegations_for_principals(
  directory : ParticipantDirectory,
  principals : Array[ActorId],
  role_filter : OrgRoleId?,
  context : ActivityContext,
  at_ms : Int64,
) -> Array[DelegationEvidence] {
  let out : Array[DelegationEvidence] = []
  for d in directory.delegations {
    if !principals.contains(d.principal) {
      continue
    }
    if !directory.is_active_actor(d.delegate) {
      continue
    }
    if !d.is_valid_for(context, role_filter, at_ms) {
      continue
    }
    let basis = "Delegated by \{d.principal.to_string()} (delegation \{d.id.to_string()})"
    out.push({
      delegation_id: d.id,
      principal: d.principal,
      delegate: d.delegate,
      basis,
    })
  }
  out
}

///|
fn resolve_single_target(
  directory : ParticipantDirectory,
  target : ParticipantTarget,
  participation : ParticipationRule,
  context : ActivityContext,
  at_ms : Int64,
) -> AssignmentResolution {
  let principals : Array[ActorId] = []
  let role_filter : OrgRoleId? = match target {
    OrganizationalRole(r) => Some(r)
    _ => None
  }
  let base_reason = match target {
    NamedPerson(actor_id) => {
      if directory.find_actor(actor_id) is Some(a) &&
        a.active &&
        a.kind is Human {
        push_unique_actor(principals, actor_id)
      }
      "Named person \{actor_id.to_string()}"
    }
    AiAgent(actor_id) => {
      if directory.find_actor(actor_id) is Some(a) &&
        a.active &&
        a.kind is AiAgent {
        push_unique_actor(principals, actor_id)
      }
      "AI agent \{actor_id.to_string()}"
    }
    Team(team_id) => {
      let designated_only = participation is Designated
      for m in directory.team_members {
        if m.team == team_id && directory.is_active_actor(m.actor) {
          if !designated_only || m.is_designated_contact {
            push_unique_actor(principals, m.actor)
          }
        }
      }
      if designated_only {
        "Designated contact for team \{team_id.to_string()}"
      } else {
        "Member of team \{team_id.to_string()}"
      }
    }
    OrganizationalRole(role_id) => {
      for h in directory.role_holders {
        if h.role == role_id &&
          h.scope.matches(context) &&
          directory.is_active_actor(h.actor) {
          push_unique_actor(principals, h.actor)
        }
      }
      "Organizational role \{role_id.to_string()}"
    }
  }

  // For `RoleCombination`, collect active holders across all required roles.
  if participation is RoleCombination(required_roles~, ..) {
    for req_role in required_roles {
      for h in directory.role_holders {
        if h.role == req_role &&
          h.scope.matches(context) &&
          directory.is_active_actor(h.actor) {
          push_unique_actor(principals, h.actor)
        }
      }
    }
  }

  let delegations = collect_delegations_for_principals(
    directory, principals, role_filter, context, at_ms,
  )
  let eligible_actors : Array[ActorId] = []
  for p in principals {
    push_unique_actor(eligible_actors, p)
  }
  for del in delegations {
    push_unique_actor(eligible_actors, del.delegate)
  }

  if eligible_actors.is_empty() {
    UnresolvedFallback(
      owner=directory.workflow_owner,
      reason="No active eligible participant resolved for \{base_reason}; routed to workflow owner \{directory.workflow_owner.to_string()}.",
    )
  } else {
    Resolved(
      eligible_principals=ReadOnlyArray::from_array(principals),
      eligible_actors=ReadOnlyArray::from_array(eligible_actors),
      delegations=ReadOnlyArray::from_array(delegations),
      selection_reason=base_reason,
    )
  }
}

///|
fn collect_held_roles_for_context(
  directory : ParticipantDirectory,
  principal : ActorId,
  context : ActivityContext,
) -> ReadOnlyArray[OrgRoleId] {
  let held : Array[OrgRoleId] = []
  for h in directory.role_holders {
    if h.actor == principal && h.scope.matches(context) {
      push_unique_role(held, h.role)
    }
  }
  ReadOnlyArray::from_array(held)
}

///|
/// Resolves all matching scoped RACI rules for `context` at `at_ms`.
pub fn resolve_raci_assignments(
  directory : ParticipantDirectory,
  rules : ReadOnlyArray[RaciRule],
  context : ActivityContext,
  at_ms : Int64,
) -> ReadOnlyArray[ResolvedAssignment] {
  let out : Array[ResolvedAssignment] = []
  for rule in rules {
    guard rule.scope.matches(context) else { continue }
    let resolution = resolve_single_target(
      directory,
      rule.target,
      rule.participation,
      context,
      at_ms,
    )
    out.push({
      rule_id: rule.id,
      policy_version: rule.policy_version,
      role: rule.role,
      requested_response: rule.role.requested_response(),
      target: rule.target,
      participation: rule.participation,
      required_tier: rule.required_tier,
      extra_conditions: rule.extra_conditions,
      resolution,
    })
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Checks whether `actual_actor` currently holds direct or delegated authority
/// for `assignment` in `directory` at `at_ms`.
pub fn check_actor_authority(
  directory : ParticipantDirectory,
  assignment : ResolvedAssignment,
  context : ActivityContext,
  actual_actor : ActorId,
  at_ms : Int64,
) -> AuthoritySnapshot {
  guard directory.find_actor(actual_actor) is Some(actor_rec) else {
    return AuthorityDenied(
      reason="Actor \{actual_actor.to_string()} is not in the participant directory.",
    )
  }
  guard actor_rec.active else {
    return AuthorityDenied(
      reason="Actor \{actual_actor.to_string()} is inactive.",
    )
  }
  // Re-resolve against the live directory at response time so lost memberships
  // or expired delegations are detected immediately.
  let live = resolve_single_target(
    directory,
    assignment.target,
    assignment.participation,
    context,
    at_ms,
  )
  match live {
    UnresolvedFallback(owner~, reason~) =>
      if actual_actor == owner {
        Authorized(
          basis="Workflow owner fallback: \{reason}",
          principal=owner,
          delegation_id=None,
          held_roles=collect_held_roles_for_context(directory, owner, context),
        )
      } else {
        AuthorityDenied(
          reason="Target is unresolved and routed to workflow owner \{owner.to_string()}.",
        )
      }
    Resolved(eligible_principals~, delegations~, selection_reason~, ..) => {
      if eligible_principals.contains(actual_actor) {
        return Authorized(
          basis=selection_reason,
          principal=actual_actor,
          delegation_id=None,
          held_roles=collect_held_roles_for_context(
            directory, actual_actor, context,
          ),
        )
      }
      for del in delegations {
        if del.delegate == actual_actor {
          return Authorized(
            basis="\{selection_reason} (\{del.basis})",
            principal=del.principal,
            delegation_id=Some(del.delegation_id),
            held_roles=collect_held_roles_for_context(
              directory,
              del.principal,
              context,
            ),
          )
        }
      }
      AuthorityDenied(
        reason="Actor \{actual_actor.to_string()} is not authorized for \{selection_reason}.",
      )
    }
  }
}

///|
fn aggregate_independence_status(
  checks : Array[ConditionCheck],
) -> IndependenceStatus {
  let mut has_unverified = false
  for c in checks {
    match c.verdict {
      Failed(..) => return Failed
      Unverified(..) => has_unverified = true
      Verified(..) => ()
    }
  }
  if has_unverified {
    Unverified
  } else {
    Verified
  }
}

///|
/// Evaluates cumulative assurance tiers (`SeparateActors`, `IndependentReview`,
/// `IndependentHumanApproval`) and optional extra conditions with three-valued
/// verdicts (`Verified`, `Failed`, `Unverified`).
///
/// Key guarantees:
/// - Unknown authorship ALWAYS yields `Unverified` (never `Verified`).
/// - Tier 1 checks BOTH `actual_actor` AND `represented_principal` against the
///   author, plus AI `authored_revisions` across sessions.
/// - Tier 2 requires explicit `FreshContext(proof_ref~)` for AI reviewers
///   (`InheritedContext` -> `Failed`, `UnknownContext` -> `Unverified`).
/// - Tier 3 requires an independent human submitting a creditable response
///   (`Approve` for `Accountable` or `Responsible`; `Consulted` advice never
///   discharges Tier 2/3 gates).
pub fn evaluate_independence(
  required_tier : @product.AssuranceTier,
  extra_conditions : ReadOnlyArray[IndependenceCondition],
  authorship : AuthorshipEvidence,
  actual_actor : ActorId,
  actual_actor_kind : ActorKind,
  represented_principal : ActorId,
  role : RaciRole,
  response_kind : ReviewResponseKind,
  active_revision : ArtifactRevision,
  agent_evidence : AgentEvidence?,
) -> IndependenceEvaluation {
  let checks : Array[ConditionCheck] = []

  // Tier 1: Separate actors (applies to every tier >= 1), bound to active_revision.
  let authorship_matches_revision = match authorship {
    VerifiedAuthor(revision~, ..) => revision == active_revision
    UnknownAuthor => false
  }
  let separate_verdict : ConditionVerdict = match authorship {
    UnknownAuthor =>
      Unverified(
        reason="Artifact authorship is unknown; cannot verify actor separation.",
      )
    VerifiedAuthor(actor=author_id, revision=authored_rev, ..) =>
      if authored_rev != active_revision {
        Unverified(
          reason="Authorship evidence is for revision \{authored_rev.to_string()}, not active revision \{active_revision.to_string()}; cannot verify actor separation.",
        )
      } else if actual_actor == author_id {
        Failed(
          reason="Reviewer \{actual_actor.to_string()} authored revision \{active_revision.to_string()}.",
          evidence_ref=Some("author:\{author_id.to_string()}"),
        )
      } else if represented_principal == author_id {
        Failed(
          reason="Delegate \{actual_actor.to_string()} represents author \{author_id.to_string()}.",
          evidence_ref=Some("principal:\{represented_principal.to_string()}"),
        )
      } else {
        match agent_evidence {
          Some(ev) if ev.authored_revisions.contains(active_revision) =>
            Failed(
              reason="AI reviewer session \{ev.session_id} authored revision \{active_revision.to_string()}.",
              evidence_ref=Some("session:\{ev.session_id}"),
            )
          _ =>
            Verified(
              evidence_ref="author \{author_id.to_string()} differs from reviewer \{actual_actor.to_string()}",
            )
        }
      }
  }
  checks.push({ condition_name: "separate-actors", verdict: separate_verdict, })

  // Tier 2+: Independent review (fresh context for AI reviewers; advice cannot discharge).
  if required_tier.rank() >= 2 {
    if role is Consulted {
      checks.push({
        condition_name: "review-authority",
        verdict: Failed(
          reason="Consulted advice cannot discharge an IndependentReview or IndependentHumanApproval requirement.",
          evidence_ref=None,
        ),
      })
    }
    if actual_actor_kind is AiAgent {
      let ctx_verdict : ConditionVerdict = match agent_evidence {
        None =>
          Unverified(
            reason="Missing AI session provenance; cannot verify fresh context.",
          )
        Some(ev) =>
          match ev.context_preparation {
            FreshContext(proof_ref~) =>
              Verified(evidence_ref="fresh context \{proof_ref.to_string()}")
            InheritedContext(parent_session~) => {
              let detail = match parent_session {
                Some(p) => "inherited from session \{p}"
                None => "inherited context"
              }
              Failed(
                reason="AI reviewer used \{detail} instead of a fresh context.",
                evidence_ref=Some("session:\{ev.session_id}"),
              )
            }
            UnknownContext =>
              Unverified(
                reason="AI reviewer session \{ev.session_id} has no fresh-context proof.",
              )
          }
      }
      checks.push({ condition_name: "fresh-context", verdict: ctx_verdict, })
    } else {
      checks.push({
        condition_name: "independent-review",
        verdict: Verified(
          evidence_ref="human reviewer \{actual_actor.to_string()}",
        ),
      })
    }
  }

  // Tier 3: Independent human approval (or explicit `RequireHumanApproval`).
  // Blocking responses (`RequestChanges` / `ReturnForRevision`) from an
  // independent authorized human are valid and recordable; only creditable
  // approvals satisfy the gate in `evaluate_participation`.
  let needs_human = required_tier.rank() >= 3 ||
    extra_conditions.contains(RequireHumanApproval)
  if needs_human {
    let human_verdict : ConditionVerdict = if actual_actor_kind is AiAgent {
      Failed(
        reason="Tier 3 requires an independent authorized human, not an AI agent.",
        evidence_ref=agent_evidence.map(e => "session:\{e.session_id}"),
      )
    } else if role is Consulted || role is Informed {
      Failed(
        reason="Only Accountable or Responsible roles can satisfy IndependentHumanApproval.",
        evidence_ref=None,
      )
    } else if role.is_blocking_response(response_kind) {
      Verified(
        evidence_ref="human blocking verdict by \{actual_actor.to_string()}",
      )
    } else if !role.is_creditable_response(response_kind) {
      Failed(
        reason="Response kind does not provide an explicit human approval for this role.",
        evidence_ref=None,
      )
    } else {
      Verified(evidence_ref="human approval by \{actual_actor.to_string()}")
    }
    checks.push({ condition_name: "human-approval", verdict: human_verdict, })
  }

  // Optional extra independence conditions.
  for cond in extra_conditions {
    match cond {
      RequireHumanApproval => ()
      SeparateModelFamily => {
        let verdict : ConditionVerdict = if !authorship_matches_revision {
          Unverified(
            reason="Authorship metadata does not match active revision \{active_revision.to_string()}.",
          )
        } else {
          match (authorship, agent_evidence) {
            (VerifiedAuthor(model_family=Some(af), ..), Some(ev)) =>
              match ev.model_family {
                Some(rf) =>
                  if af.trim().to_owned().to_lower() ==
                    rf.trim().to_owned().to_lower() {
                    Failed(
                      reason="Reviewer model family \{rf} matches author model family \{af}.",
                      evidence_ref=Some("model-family:\{rf}"),
                    )
                  } else {
                    Verified(
                      evidence_ref="model family \{af} differs from \{rf}",
                    )
                  }
                None =>
                  Unverified(
                    reason="Reviewer model family metadata is missing.",
                  )
              }
            _ =>
              Unverified(
                reason="Model family metadata is missing on author or reviewer.",
              )
          }
        }
        checks.push({ condition_name: "separate-model-family", verdict, })
      }
      SeparateProvider => {
        let verdict : ConditionVerdict = if !authorship_matches_revision {
          Unverified(
            reason="Authorship metadata does not match active revision \{active_revision.to_string()}.",
          )
        } else {
          match (authorship, agent_evidence) {
            (VerifiedAuthor(provider_id=Some(ap), ..), Some(ev)) =>
              if ap.trim().to_owned().to_lower() ==
                ev.provider_id.trim().to_owned().to_lower() {
                Failed(
                  reason="Reviewer provider \{ev.provider_id} matches author provider \{ap}.",
                  evidence_ref=Some("provider:\{ev.provider_id}"),
                )
              } else {
                Verified(
                  evidence_ref="provider \{ap} differs from \{ev.provider_id}",
                )
              }
            _ =>
              Unverified(
                reason="Provider metadata is missing on author or reviewer.",
              )
          }
        }
        checks.push({ condition_name: "separate-provider", verdict, })
      }
      SeparateSupervisor => {
        let verdict : ConditionVerdict = if !authorship_matches_revision {
          Unverified(
            reason="Authorship metadata does not match active revision \{active_revision.to_string()}.",
          )
        } else {
          match (authorship, agent_evidence) {
            (VerifiedAuthor(supervisor=Some(asup), ..), Some(ev)) =>
              match ev.supervisor {
                Some(rsup) =>
                  if asup == rsup {
                    Failed(
                      reason="Reviewer supervisor \{rsup.to_string()} matches author supervisor \{asup.to_string()}.",
                      evidence_ref=Some("supervisor:\{rsup.to_string()}"),
                    )
                  } else {
                    Verified(
                      evidence_ref="supervisor \{asup.to_string()} differs from \{rsup.to_string()}",
                    )
                  }
                None =>
                  Unverified(reason="Reviewer supervisor metadata is missing.")
              }
            _ =>
              Unverified(
                reason="Supervisor metadata is missing on author or reviewer.",
              )
          }
        }
        checks.push({ condition_name: "separate-supervisor", verdict, })
      }
    }
  }

  let status = aggregate_independence_status(checks)
  { status, required_tier, checks: ReadOnlyArray::from_array(checks), }
}

///|
/// Augmenting-path maximum bipartite matching for `RoleCombination` with
/// distinct actors and distinct principals.
fn max_distinct_role_matching(
  candidates : Array[(ActorId, ActorId, Array[Int32])],
  num_roles : Int32,
) -> Array[Int32] {
  // matched_by_role[r] = index into candidates (or -1 if unmatched).
  let matched_by_role : Array[Int32] = Array::make(num_roles, -1)
  // Deduplicate candidates so neither actual_actor nor represented_principal
  // can appear in two distinct candidate rows when matching.
  // Each candidate represents one credited response (already deduplicated by
  // actual_actor; we additionally guard distinct principals below).
  let used_principals : Array[ActorId] = []
  let unique_candidates : Array[(ActorId, ActorId, Array[Int32])] = []
  for cand in candidates {
    if !used_principals.contains(cand.1) {
      used_principals.push(cand.1)
      unique_candidates.push(cand)
    }
  }
  fn dfs(
    cand_idx : Int32,
    visited_roles : Array[Bool],
    unique_cands : Array[(ActorId, ActorId, Array[Int32])],
    matched : Array[Int32],
  ) -> Bool {
    for role_idx in unique_cands[cand_idx].2 {
      if visited_roles[role_idx] {
        continue
      }
      visited_roles[role_idx] = true
      if matched[role_idx] == -1 ||
        dfs(matched[role_idx], visited_roles, unique_cands, matched) {
        matched[role_idx] = cand_idx
        return true
      }
    }
    false
  }

  for i in 0..<unique_candidates.length() {
    let visited = Array::make(num_roles, false)
    ignore(dfs(i, visited, unique_candidates, matched_by_role))
  }
  matched_by_role
}

///|
/// Evaluates participation across recorded responses for `assignment` on
/// `active_revision`.
///
/// Rules enforced:
/// - Only responses matching `active_revision` are evaluated for satisfaction;
///   responses on earlier revisions are preserved in `historical_responses`.
/// - Authority is taken from each response's persisted `AuthoritySnapshot`
///   (captured at response time), so subsequent team departure does not revoke
///   a previously valid approval.
/// - For each `actual_actor`, only their latest authorized response on
///   `active_revision` is active.
/// - Any active blocking response (`RequestChanges` / `ReturnForRevision`)
///   blocks the request (`BlockedByResponse`) even if other actors approved.
/// - Only responses whose `independence.status is Verified` are credited.
/// - `Quorum` and `RoleCombination(require_distinct_actors=true)` enforce both
///   distinct `actual_actor` AND distinct `represented_principal`.
/// - `AllMembers` covers active direct members (never passing on an empty set).

///|
fn extra_condition_check_name(cond : IndependenceCondition) -> String {
  match cond {
    SeparateModelFamily => "separate-model-family"
    SeparateProvider => "separate-provider"
    SeparateSupervisor => "separate-supervisor"
    RequireHumanApproval => "human-approval"
  }
}

///|
fn response_satisfies_active_policy(
  assignment : ResolvedAssignment,
  resp : ReviewResponse,
) -> Bool {
  if resp.policy_version != assignment.policy_version {
    return false
  }
  if resp.independence.required_tier.rank() < assignment.required_tier.rank() {
    return false
  }
  if !(resp.independence.status is Verified) {
    return false
  }
  let needs_human = assignment.required_tier.rank() >= 3 ||
    assignment.extra_conditions.contains(RequireHumanApproval)
  if needs_human && resp.actual_actor_kind is AiAgent {
    return false
  }
  for cond in assignment.extra_conditions {
    let expected_name = extra_condition_check_name(cond)
    let ok = resp.independence.checks
      .iter()
      .any(c => c.condition_name == expected_name && c.verdict is Verified(..))
    if !ok {
      return false
    }
  }
  true
}

///|
pub fn evaluate_participation(
  directory : ParticipantDirectory,
  assignment : ResolvedAssignment,
  context : ActivityContext,
  active_revision : ArtifactRevision,
  responses : ReadOnlyArray[ReviewResponse],
) -> ParticipationEvaluation {
  let _ = context
  if assignment.role is Informed {
    return {
      outcome: NoticeOnly,
      credited_count: 0,
      required_count: 0,
      credited_responses: [],
      historical_responses: responses,
      uncredited_responses: [],
    }
  }

  let historical : Array[ReviewResponse] = []
  let active_authorized : Array[ReviewResponse] = []
  let uncredited : Array[ReviewResponse] = []
  for resp in responses {
    if resp.artifact_revision != active_revision ||
      resp.policy_version != assignment.policy_version ||
      resp.independence.required_tier.rank() < assignment.required_tier.rank() {
      historical.push(resp)
      continue
    }
    match resp.authority_snapshot {
      AuthorityDenied(..) => uncredited.push(resp)
      Authorized(..) => active_authorized.push(resp)
    }
  }

  // Keep only the latest authorized response per `actual_actor` on active_revision.
  let latest_by_actor : Map[ActorId, ReviewResponse] = Map([])
  for resp in active_authorized {
    match latest_by_actor.get(resp.actual_actor) {
      None => latest_by_actor[resp.actual_actor] = resp
      Some(prev) =>
        if resp.recorded_at_ms >= prev.recorded_at_ms {
          latest_by_actor[resp.actual_actor] = resp
        }
    }
  }

  let blocking_actors : Array[ActorId] = []
  let credited : Array[ReviewResponse] = []
  for _, resp in latest_by_actor {
    if assignment.role.is_blocking_response(resp.response_kind) {
      push_unique_actor(blocking_actors, resp.actual_actor)
    } else if assignment.role.is_creditable_response(resp.response_kind) {
      if response_satisfies_active_policy(assignment, resp) {
        credited.push(resp)
      } else {
        uncredited.push(resp)
      }
    } else {
      uncredited.push(resp)
    }
  }

  // Compute distinct credited actors AND distinct credited represented principals.
  let distinct_actors : Array[ActorId] = []
  let distinct_principals : Array[ActorId] = []
  let distinct_pairs : Array[ReviewResponse] = []
  for resp in credited {
    guard resp.authority_snapshot is Authorized(principal~, ..) else {
      continue
    }
    if !distinct_actors.contains(resp.actual_actor) &&
      !distinct_principals.contains(principal) {
      distinct_actors.push(resp.actual_actor)
      distinct_principals.push(principal)
      distinct_pairs.push(resp)
    }
  }

  if !blocking_actors.is_empty() {
    let req_n : Int32 = match assignment.participation {
      Quorum(required~) => if required < 1 { 1 } else { required }
      RoleCombination(required_roles~, ..) =>
        if required_roles.is_empty() {
          1
        } else {
          required_roles.length()
        }
      _ => 1
    }
    return {
      outcome: BlockedByResponse(
        blocking_actors=ReadOnlyArray::from_array(blocking_actors),
        reason="An eligible reviewer requested changes or returned the artifact for revision.",
      ),
      credited_count: distinct_pairs.length(),
      required_count: req_n,
      credited_responses: ReadOnlyArray::from_array(credited),
      historical_responses: ReadOnlyArray::from_array(historical),
      uncredited_responses: ReadOnlyArray::from_array(uncredited),
    }
  }

  let mut credited_count : Int32 = distinct_pairs.length()
  let mut required_count : Int32 = 1

  let outcome : ParticipationOutcome = match assignment.resolution {
    UnresolvedFallback(owner~, ..) => {
      required_count = 1
      let satisfied = distinct_principals.contains(owner) ||
        distinct_actors.contains(owner)
      credited_count = if satisfied { 1 } else { 0 }
      if satisfied {
        Satisfied
      } else {
        Pending(
          reason="Waiting on workflow owner \{owner.to_string()} fallback.",
          outstanding_roles=[],
          remaining_count=1,
        )
      }
    }
    Resolved(eligible_principals~, ..) =>
      match assignment.participation {
        Designated | AnyMember => {
          required_count = 1
          credited_count = if distinct_pairs.is_empty() { 0 } else { 1 }
          if !distinct_pairs.is_empty() {
            Satisfied
          } else {
            Pending(
              reason="Waiting for at least 1 verified creditable response.",
              outstanding_roles=[],
              remaining_count=1,
            )
          }
        }
        AllMembers =>
          if eligible_principals.is_empty() {
            required_count = 1
            credited_count = 0
            Pending(
              reason="No active direct members remain; routed to workflow owner \{directory.workflow_owner.to_string()}.",
              outstanding_roles=[],
              remaining_count=1,
            )
          } else {
            required_count = eligible_principals.length()
            let mut missing : Int32 = 0
            for principal_id in eligible_principals {
              if !distinct_principals.contains(principal_id) {
                missing += 1
              }
            }
            credited_count = required_count - missing
            if missing == 0 {
              Satisfied
            } else {
              Pending(
                reason="Waiting for \{missing} more member response(s).",
                outstanding_roles=[],
                remaining_count=missing,
              )
            }
          }
        Quorum(required~) => {
          let target_n = if required < 1 { 1 } else { required }
          required_count = target_n
          let count = distinct_pairs.length()
          credited_count = count
          if count >= target_n {
            Satisfied
          } else {
            Pending(
              reason="Quorum requires \{target_n} distinct verified response(s); \{count} recorded.",
              outstanding_roles=[],
              remaining_count=target_n - count,
            )
          }
        }
        RoleCombination(required_roles~, require_distinct_actors~) =>
          if required_roles.is_empty() {
            required_count = 1
            credited_count = 0
            Pending(
              reason="RoleCombination requires at least one role.",
              outstanding_roles=[],
              remaining_count=1,
            )
          } else if !require_distinct_actors {
            required_count = required_roles.length()
            let missing : Array[OrgRoleId] = []
            for req_role in required_roles {
              let covered = credited
                .iter()
                .any(r => {
                  match r.authority_snapshot {
                    Authorized(held_roles~, ..) => held_roles.contains(req_role)
                    AuthorityDenied(..) => false
                  }
                })
              if !covered {
                push_unique_role(missing, req_role)
              }
            }
            credited_count = required_count - missing.length()
            if missing.is_empty() {
              Satisfied
            } else {
              Pending(
                reason="Waiting on \{missing.length()} required role(s).",
                outstanding_roles=ReadOnlyArray::from_array(missing),
                remaining_count=missing.length(),
              )
            }
          } else {
            required_count = required_roles.length()
            // Distinct-actor AND distinct-principal bipartite matching across required roles,
            // evaluated against each response's response-time `held_roles` snapshot.
            let candidates : Array[(ActorId, ActorId, Array[Int32])] = []
            for resp in credited {
              guard resp.authority_snapshot
                is Authorized(principal~, held_roles~, ..) else {
                continue
              }
              let roles_idx : Array[Int32] = []
              for i in 0..<required_roles.length() {
                if held_roles.contains(required_roles[i]) {
                  roles_idx.push(i)
                }
              }
              if !roles_idx.is_empty() {
                candidates.push((resp.actual_actor, principal, roles_idx))
              }
            }
            let matched = max_distinct_role_matching(
              candidates,
              required_roles.length(),
            )
            let missing : Array[OrgRoleId] = []
            for i in 0..<required_roles.length() {
              if matched[i] == -1 {
                push_unique_role(missing, required_roles[i])
              }
            }
            credited_count = required_count - missing.length()
            if missing.is_empty() {
              Satisfied
            } else {
              Pending(
                reason="Waiting on \{missing.length()} distinct actor role(s).",
                outstanding_roles=ReadOnlyArray::from_array(missing),
                remaining_count=missing.length(),
              )
            }
          }
      }
  }

  {
    outcome,
    credited_count,
    required_count,
    credited_responses: ReadOnlyArray::from_array(credited),
    historical_responses: ReadOnlyArray::from_array(historical),
    uncredited_responses: ReadOnlyArray::from_array(uncredited),
  }
}

///|
/// Admits a review response with **idempotency-first** semantics:
/// 1. Exact `idempotency_key` match returns `Duplicate(existing)` even if the
///    active revision has since moved forward (lost-reply retry safety).
///    Reusing an `idempotency_key` with different parameters returns
///    `IdempotencyConflict`.
/// 2. Rejects `Informed` (`NoticeOnlyRole`).
/// 3. Checks `expected_revision == active_revision` (`StaleRevision`).
/// 4. Checks role compatibility (`IncompatibleResponseKind`).
/// 5. Checks live authority at `recorded_at_ms` (`AuthorityDenied`).
/// 6. Evaluates independence and returns `Accepted(ReviewResponse)`.
pub fn record_review_response(
  directory : ParticipantDirectory,
  assignment : ResolvedAssignment,
  context : ActivityContext,
  request_id : ReviewRequestId,
  active_revision : ArtifactRevision,
  expected_revision : ArtifactRevision,
  idempotency_key : IdempotencyKey,
  actual_actor : ActorId,
  actor_authority_kind : ActorAuthorityKind,
  response_kind : ReviewResponseKind,
  authorship : AuthorshipEvidence,
  agent_evidence : AgentEvidence?,
  note : String,
  recorded_at_ms : Int64,
  existing_responses : ReadOnlyArray[ReviewResponse],
) -> RecordOutcome {
  // Step 1: Idempotency check FIRST (before revision or authority checks).
  for prev in existing_responses {
    if prev.idempotency_key == idempotency_key {
      if prev.request_id == request_id &&
        prev.artifact_revision == expected_revision &&
        prev.actual_actor == actual_actor &&
        prev.response_kind == response_kind &&
        prev.note == note {
        return Duplicate(prev)
      } else {
        return IdempotencyConflict(existing_key=idempotency_key)
      }
    }
  }

  // Step 2: Notice-only role cannot accept responses.
  if assignment.role is Informed {
    return NoticeOnlyRole
  }

  // Step 3: Expected revision must match active revision.
  if expected_revision != active_revision {
    return StaleRevision(expected=active_revision, received=expected_revision)
  }

  // Step 4: Response kind must be compatible with RACI role.
  if !assignment.role.is_response_kind_compatible(response_kind) {
    return IncompatibleResponseKind(role=assignment.role, kind=response_kind)
  }

  // Step 5: Authority check at response time.
  let authority_snapshot = check_actor_authority(
    directory, assignment, context, actual_actor, recorded_at_ms,
  )
  guard authority_snapshot is Authorized(principal~, ..) else {
    match authority_snapshot {
      AuthorityDenied(reason~) => return AuthorityDenied(reason~)
      Authorized(..) => ()
    }
    return AuthorityDenied(reason="Actor is not authorized.")
  }

  let actual_actor_kind : ActorKind = match directory.find_actor(actual_actor) {
    Some(a) => a.kind
    None => Human
  }

  // Step 6: Evaluate independence at response time.
  let independence = evaluate_independence(
    assignment.required_tier,
    assignment.extra_conditions,
    authorship,
    actual_actor,
    actual_actor_kind,
    principal,
    assignment.role,
    response_kind,
    active_revision,
    agent_evidence,
  )

  Accepted({
    request_id,
    artifact_revision: active_revision,
    policy_version: assignment.policy_version,
    idempotency_key,
    actual_actor,
    actual_actor_kind,
    actor_authority_kind,
    authority_snapshot,
    response_kind,
    independence,
    agent_evidence,
    note,
    recorded_at_ms,
  })
}
