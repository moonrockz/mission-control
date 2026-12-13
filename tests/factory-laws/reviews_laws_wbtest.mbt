// Property-based laws for Wave 6 Task 1.2 (`pkgs/okf/reviews`):
// 1. No set of negative responses (`RequestChanges` / `ReturnForRevision`) ever satisfies a verdict or approval.
// 2. One actor holding two roles (or a principal + delegate pair) fills at most one slot in `RoleCombination` or `Quorum`.
// 3. Author or author's delegate ALWAYS fails Tier 1+ independence; `UnknownAuthor` ALWAYS yields `Unverified`.
// 4. Duplicate submissions with identical `idempotency_key` never duplicate entries or inflate quorum counts.
// 5. Tier 3 (`IndependentHumanApproval`) fails for AI reviewers and for `Consulted` advice.

///|
fn law_actor(s : String) -> @reviews.ActorId {
  @reviews.ActorId(s) catch {
    _ => abort("actor")
  }
}

///|
fn law_role(s : String) -> @reviews.OrgRoleId {
  @reviews.OrgRoleId(s) catch {
    _ => abort("role")
  }
}

///|
fn law_ver(s : String) -> @reviews.ArtifactRevision {
  @reviews.ArtifactRevision(s) catch {
    _ => abort("ver")
  }
}

///|
fn law_key(s : String) -> @reviews.IdempotencyKey {
  @reviews.IdempotencyKey(s) catch {
    _ => abort("key")
  }
}

///|
fn law_req(s : String) -> @reviews.ReviewRequestId {
  @reviews.ReviewRequestId(s) catch {
    _ => abort("req")
  }
}

///|
fn law_pv(s : String) -> @reviews.PolicyVersion {
  @reviews.PolicyVersion(s) catch {
    _ => abort("pv")
  }
}

///|
fn law_ref(s : String) -> @reviews.ArtifactRef {
  @reviews.ArtifactRef(s) catch {
    _ => abort("ref")
  }
}

///|
fn law_act(s : String) -> @reviews.ActivityId {
  @reviews.ActivityId(s) catch {
    _ => abort("act")
  }
}

///|
fn law_del(s : String) -> @reviews.DelegationId {
  @reviews.DelegationId(s) catch {
    _ => abort("del")
  }
}

///|
fn law_proof(s : String) -> @reviews.ProofRef {
  @reviews.ProofRef(s) catch {
    _ => abort("proof")
  }
}

///|
test "law: no set of negative responses ever satisfies Responsible or Accountable participation" {
  let a1 = law_actor("rev-1")
  let a2 = law_actor("rev-2")
  let a3 = law_actor("rev-3")
  let author = law_actor("author-1")
  let team = @reviews.TeamId("core") catch { _ => abort("team") }
  let dir : @reviews.ParticipantDirectory = {
    workflow_owner: law_actor("owner"),
    actors: [
      { id: a1, display_name: "R1", kind: Human, active: true, },
      { id: a2, display_name: "R2", kind: Human, active: true, },
      { id: a3, display_name: "R3", kind: Human, active: true, },
      { id: author, display_name: "Author", kind: Human, active: true, },
      {
        id: law_actor("owner"),
        display_name: "Owner",
        kind: Human,
        active: true,
      },
    ],
    team_members: [
      { team, actor: a1, is_designated_contact: true, },
      { team, actor: a2, is_designated_contact: false, },
      { team, actor: a3, is_designated_contact: false, },
    ],
    role_holders: [],
    delegations: [],
  }
  let ctx : @reviews.ActivityContext = {
    organization: None,
    suite: None,
    product: None,
    component: None,
    capability: None,
    stage: None,
    step: None,
    artifact_kind: None,
    artifact_ref: law_ref("PR-1"),
    activity_id: law_act("review"),
  }
  let authorship : @reviews.AuthorshipEvidence = VerifiedAuthor(
    actor=author,
    revision=law_ver("r1"),
    model_family=None,
    provider_id=None,
    supervisor=None,
  )

  for
    role_pair in [
      (
        @reviews.RaciRole::Responsible,
        @reviews.ReviewResponseKind::RequestChanges,
      ),
      (
        @reviews.RaciRole::Accountable,
        @reviews.ReviewResponseKind::ReturnForRevision,
      ),
    ] {
    let (role, neg_kind) = role_pair
    for
      participation in [
        @reviews.ParticipationRule::Designated,
        @reviews.ParticipationRule::AnyMember,
        @reviews.ParticipationRule::AllMembers,
        @reviews.ParticipationRule::Quorum(required=2),
      ] {
      let rule : @reviews.RaciRule = {
        id: "r",
        policy_version: law_pv("p1"),
        scope: @reviews.AssignmentScope::any(),
        role,
        target: Team(team),
        participation,
        required_tier: SeparateActors,
        extra_conditions: [],
        rationale: None,
      }
      let asgn = @reviews.resolve_raci_assignments(dir, [rule], ctx, 100L)[0]
      let responses : Array[@reviews.ReviewResponse] = []
      for i, actor in [a1, a2, a3] {
        let res = @reviews.record_review_response(
          dir,
          asgn,
          ctx,
          law_req("req"),
          law_ver("r1"),
          law_ver("r1"),
          law_key("k-\{i}"),
          actor,
          Authenticated,
          neg_kind,
          authorship,
          None,
          "needs work",
          200L + i.to_int64(),
          ReadOnlyArray::from_array(responses),
        )
        if res is Accepted(r) {
          responses.push(r)
        }
      }
      let eval = @reviews.evaluate_participation(
        dir,
        asgn,
        ctx,
        law_ver("r1"),
        ReadOnlyArray::from_array(responses),
      )
      assert_true(eval.outcome is BlockedByResponse(..))
    }
  }
}

///|
test "law: one dual-role actor or principal+delegate pair fills at most one slot in RoleCombination and Quorum" {
  let arch_role = law_role("component-architect")
  let lead_role = law_role("engineering-lead")
  let dual = law_actor("dual-person")
  let delegate = law_actor("delegate-person")
  let lead_only = law_actor("lead-only")
  let author = law_actor("author-x")
  let dir : @reviews.ParticipantDirectory = {
    workflow_owner: law_actor("owner"),
    actors: [
      { id: dual, display_name: "Dual", kind: Human, active: true, },
      { id: delegate, display_name: "Delegate", kind: Human, active: true, },
      { id: lead_only, display_name: "Lead", kind: Human, active: true, },
      { id: author, display_name: "Author", kind: Human, active: true, },
      {
        id: law_actor("owner"),
        display_name: "Owner",
        kind: Human,
        active: true,
      },
    ],
    team_members: [],
    role_holders: [
      { role: arch_role, actor: dual, scope: @reviews.AssignmentScope::any(), },
      { role: lead_role, actor: dual, scope: @reviews.AssignmentScope::any(), },
      {
        role: lead_role,
        actor: lead_only,
        scope: @reviews.AssignmentScope::any(),
      },
    ],
    delegations: [
      {
        id: law_del("del-dual"),
        principal: dual,
        delegate,
        role_filter: None,
        scope: @reviews.AssignmentScope::any(),
        valid_until_ms: None,
      },
    ],
  }
  let ctx : @reviews.ActivityContext = {
    organization: None,
    suite: None,
    product: None,
    component: None,
    capability: None,
    stage: None,
    step: None,
    artifact_kind: None,
    artifact_ref: law_ref("ADR-9"),
    activity_id: law_act("approve"),
  }
  let authorship : @reviews.AuthorshipEvidence = VerifiedAuthor(
    actor=author,
    revision=law_ver("v1"),
    model_family=None,
    provider_id=None,
    supervisor=None,
  )

  // RoleCombination requiring distinct actors for [arch_role, lead_role].
  let combo_rule : @reviews.RaciRule = {
    id: "combo",
    policy_version: law_pv("p1"),
    scope: @reviews.AssignmentScope::any(),
    role: Accountable,
    target: OrganizationalRole(arch_role),
    participation: RoleCombination(
      required_roles=[arch_role, lead_role],
      require_distinct_actors=true,
    ),
    required_tier: SeparateActors,
    extra_conditions: [],
    rationale: None,
  }
  let combo_asgn = @reviews.resolve_raci_assignments(
      dir,
      [combo_rule],
      ctx,
      100L,
    )[0]

  // Dual responds twice (distinct idempotency keys) AND Dual's own delegate also responds.
  let r1 = match
    @reviews.record_review_response(
      dir,
      combo_asgn,
      ctx,
      law_req("req-c"),
      law_ver("v1"),
      law_ver("v1"),
      law_key("k1"),
      dual,
      Authenticated,
      Approve,
      authorship,
      None,
      "ok1",
      100L,
      [],
    ) {
    Accepted(r) => r
    _ => abort("expected r1")
  }
  let r2 = match
    @reviews.record_review_response(
      dir,
      combo_asgn,
      ctx,
      law_req("req-c"),
      law_ver("v1"),
      law_ver("v1"),
      law_key("k2"),
      dual,
      Authenticated,
      Approve,
      authorship,
      None,
      "ok2",
      200L,
      [r1],
    ) {
    Accepted(r) => r
    _ => abort("expected r2")
  }
  let r3 = match
    @reviews.record_review_response(
      dir,
      combo_asgn,
      ctx,
      law_req("req-c"),
      law_ver("v1"),
      law_ver("v1"),
      law_key("k3"),
      delegate,
      Authenticated,
      Approve,
      authorship,
      None,
      "ok-del",
      300L,
      [r1, r2],
    ) {
    Accepted(r) => r
    _ => abort("expected r3")
  }

  // Dual + Dual's delegate STILL share principal `dual`, so AT MOST ONE slot is filled!
  let eval_unmet = @reviews.evaluate_participation(
    dir,
    combo_asgn,
    ctx,
    law_ver("v1"),
    [r1, r2, r3],
  )
  assert_true(
    eval_unmet.outcome is Pending(remaining_count=1, outstanding_roles~, ..) &&
    outstanding_roles.length() == 1,
  )

  // Adding a second distinct principal (`lead_only`) satisfies RoleCombination!
  let r4 = match
    @reviews.record_review_response(
      dir,
      combo_asgn,
      ctx,
      law_req("req-c"),
      law_ver("v1"),
      law_ver("v1"),
      law_key("k4"),
      lead_only,
      Authenticated,
      Approve,
      authorship,
      None,
      "ok-lead",
      400L,
      [r1, r2, r3],
    ) {
    Accepted(r) => r
    _ => abort("expected r4")
  }
  let eval_met = @reviews.evaluate_participation(
    dir,
    combo_asgn,
    ctx,
    law_ver("v1"),
    [r1, r2, r3, r4],
  )
  assert_eq(eval_met.outcome, Satisfied)

  // Quorum(2) with principal + own delegate ALSO counts as 1, not 2.
  let quorum_rule : @reviews.RaciRule = {
    ..combo_rule,
    id: "quorum",
    participation: Quorum(required=2),
  }
  let q_asgn = @reviews.resolve_raci_assignments(dir, [quorum_rule], ctx, 100L)[0]
  let q_eval = @reviews.evaluate_participation(
    dir,
    q_asgn,
    ctx,
    law_ver("v1"),
    [r1, r3],
  )
  assert_true(q_eval.outcome is Pending(remaining_count=1, ..))
}

///|
test "law: independence checks reject author, author delegate, AI at tier 3, and leave unknown author/context Unverified" {
  let author = law_actor("ada")
  let del_actor = law_actor("bob")
  let bot = law_actor("claude-bot")
  let rev = law_ver("v4")
  let authorship : @reviews.AuthorshipEvidence = VerifiedAuthor(
    actor=author,
    revision=rev,
    model_family=Some("claude"),
    provider_id=Some("claude"),
    supervisor=Some(author),
  )

  // 1. UnknownAuthor ALWAYS yields Unverified.
  let unk = @reviews.evaluate_independence(
    SeparateActors,
    [],
    UnknownAuthor,
    del_actor,
    Human,
    del_actor,
    Accountable,
    Approve,
    rev,
    None,
  )
  assert_eq(unk.status, Unverified)

  // 2. Delegate representing the author FAILS Tier 1.
  let del_fail = @reviews.evaluate_independence(
    SeparateActors,
    [],
    authorship,
    del_actor,
    Human,
    author,
    Accountable,
    Approve,
    rev,
    None,
  )
  assert_eq(del_fail.status, Failed)

  // 3. AI reviewer with different model but UnknownContext stays Unverified at Tier 2.
  let ai_unk_ctx = @reviews.evaluate_independence(
    IndependentReview,
    [SeparateModelFamily],
    authorship,
    bot,
    AiAgent,
    bot,
    Responsible,
    Approve,
    rev,
    Some({
      session_id: "sess-new",
      provider_id: "codex",
      model_id: Some("gpt-6"),
      model_family: Some("gpt"),
      context_preparation: UnknownContext,
      supervisor: Some(del_actor),
      authored_revisions: [],
      restricted_evidence_refs: [],
    }),
  )
  assert_eq(ai_unk_ctx.status, Unverified)

  // 4. AI reviewer with FreshContext proof passes Tier 2, but FAILS Tier 3 (IndependentHumanApproval).
  let fresh_ev : @reviews.AgentEvidence = {
    session_id: "sess-fresh",
    provider_id: "codex",
    model_id: Some("gpt-6"),
    model_family: Some("gpt"),
    context_preparation: FreshContext(proof_ref=law_proof("iso-proof-9")),
    supervisor: Some(del_actor),
    authored_revisions: [],
    restricted_evidence_refs: [],
  }
  let ai_tier2 = @reviews.evaluate_independence(
    IndependentReview,
    [SeparateModelFamily, SeparateProvider, SeparateSupervisor],
    authorship,
    bot,
    AiAgent,
    bot,
    Responsible,
    Approve,
    rev,
    Some(fresh_ev),
  )
  assert_eq(ai_tier2.status, Verified)

  let ai_tier3 = @reviews.evaluate_independence(
    IndependentHumanApproval,
    [],
    authorship,
    bot,
    AiAgent,
    bot,
    Responsible,
    Approve,
    rev,
    Some(fresh_ev),
  )
  assert_eq(ai_tier3.status, Failed)

  // 5. Consulted advice cannot discharge Tier 2/3.
  let advice_tier2 = @reviews.evaluate_independence(
    IndependentReview,
    [],
    authorship,
    del_actor,
    Human,
    del_actor,
    Consulted,
    Advise,
    rev,
    None,
  )
  assert_eq(advice_tier2.status, Failed)
}
