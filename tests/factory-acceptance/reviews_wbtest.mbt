// Acceptance tests for Campaign #184 Wave 6 Task 1.1 (`REV-1`, `GOV-1`):
// - PRD (Consulted), engineering requirements (Responsible), ADR (Accountable),
//   and published ADR (Informed) journeys
// - Delegation, workflow-owner fallback on unresolved/emptied teams
// - Authority snapshot preservation after departure vs rejection when lost before responding
// - Lost-reply duplicate retry after revision advances

///|
fn rev_actor(s : String) -> @reviews.ActorId {
  @reviews.ActorId(s) catch {
    _ => abort("valid actor: \{s}")
  }
}

///|
fn rev_team(s : String) -> @reviews.TeamId {
  @reviews.TeamId(s) catch {
    _ => abort("valid team: \{s}")
  }
}

///|
fn rev_role(s : String) -> @reviews.OrgRoleId {
  @reviews.OrgRoleId(s) catch {
    _ => abort("valid role: \{s}")
  }
}

///|
fn rev_ref(s : String) -> @reviews.ArtifactRef {
  @reviews.ArtifactRef(s) catch {
    _ => abort("valid ref: \{s}")
  }
}

///|
fn rev_ver(s : String) -> @reviews.ArtifactRevision {
  @reviews.ArtifactRevision(s) catch {
    _ => abort("valid revision: \{s}")
  }
}

///|
fn rev_req(s : String) -> @reviews.ReviewRequestId {
  @reviews.ReviewRequestId(s) catch {
    _ => abort("valid request id: \{s}")
  }
}

///|
fn rev_key(s : String) -> @reviews.IdempotencyKey {
  @reviews.IdempotencyKey(s) catch {
    _ => abort("valid idempotency key: \{s}")
  }
}

///|
fn rev_act(s : String) -> @reviews.ActivityId {
  @reviews.ActivityId(s) catch {
    _ => abort("valid activity: \{s}")
  }
}

///|
fn rev_pv(s : String) -> @reviews.PolicyVersion {
  @reviews.PolicyVersion(s) catch {
    _ => abort("valid policy version: \{s}")
  }
}

///|
fn rev_del(s : String) -> @reviews.DelegationId {
  @reviews.DelegationId(s) catch {
    _ => abort("valid delegation: \{s}")
  }
}

///|
fn sample_review_directory() -> @reviews.ParticipantDirectory {
  let ada = rev_actor("ada")
  let kim = rev_actor("kim")
  let alex = rev_actor("alex")
  let sam = rev_actor("sam")
  let owner = rev_actor("workflow-owner")
  let bot = rev_actor("codex-reviewer")
  {
    workflow_owner: owner,
    actors: [
      { id: ada, display_name: "Ada", kind: Human, active: true, },
      { id: kim, display_name: "Kim", kind: Human, active: true, },
      { id: alex, display_name: "Alex", kind: Human, active: true, },
      { id: sam, display_name: "Sam", kind: Human, active: true, },
      { id: owner, display_name: "Owner", kind: Human, active: true, },
      { id: bot, display_name: "Codex Reviewer", kind: AiAgent, active: true, },
    ],
    team_members: [
      { team: rev_team("workspace"), actor: ada, is_designated_contact: true, },
      { team: rev_team("workspace"), actor: sam, is_designated_contact: false, },
    ],
    role_holders: [
      {
        role: rev_role("component-architect"),
        actor: ada,
        scope: {
          ..@reviews.AssignmentScope::any(),
          component: Some("Software factory"),
        },
      },
      {
        role: rev_role("engineering-lead"),
        actor: sam,
        scope: @reviews.AssignmentScope::any(),
      },
    ],
    delegations: [
      {
        id: rev_del("del-alex-to-ada"),
        principal: alex,
        delegate: ada,
        role_filter: None,
        scope: @reviews.AssignmentScope::any(),
        valid_until_ms: Some(2_000_000L),
      },
    ],
  }
}

///|
test "REV-1: PRD (Consulted), ENG (Responsible), ADR (Accountable), and Informed route distinctly" {
  let dir = sample_review_directory()
  let rules : ReadOnlyArray[@reviews.RaciRule] = [
    {
      id: "rule-prd",
      policy_version: rev_pv("pol-1"),
      scope: {
        ..@reviews.AssignmentScope::any(),
        stage: Some("Discovery"),
        artifact_kind: Some("PRD"),
      },
      role: Consulted,
      target: Team(rev_team("workspace")),
      participation: Designated,
      required_tier: SeparateActors,
      extra_conditions: [],
      rationale: Some(
        "Workspace team designated contact advises on feasibility",
      ),
    },
    {
      id: "rule-eng",
      policy_version: rev_pv("pol-1"),
      scope: {
        ..@reviews.AssignmentScope::any(),
        stage: Some("Requirements"),
        artifact_kind: Some("Engineering requirements"),
      },
      role: Responsible,
      target: NamedPerson(rev_actor("ada")),
      participation: AnyMember,
      required_tier: IndependentReview,
      extra_conditions: [],
      rationale: None,
    },
    {
      id: "rule-adr",
      policy_version: rev_pv("pol-1"),
      scope: {
        ..@reviews.AssignmentScope::any(),
        stage: Some("Architecture"),
        component: Some("Software factory"),
        artifact_kind: Some("ADR"),
      },
      role: Accountable,
      target: OrganizationalRole(rev_role("component-architect")),
      participation: AnyMember,
      required_tier: IndependentHumanApproval,
      extra_conditions: [],
      rationale: None,
    },
    {
      id: "rule-adr-informed",
      policy_version: rev_pv("pol-1"),
      scope: {
        ..@reviews.AssignmentScope::any(),
        stage: Some("Published"),
        artifact_kind: Some("ADR"),
      },
      role: Informed,
      target: NamedPerson(rev_actor("ada")),
      participation: AnyMember,
      required_tier: SeparateActors,
      extra_conditions: [],
      rationale: None,
    },
  ]

  let prd_ctx : @reviews.ActivityContext = {
    organization: None,
    suite: Some("Mission Control"),
    product: Some("Mission Control"),
    component: Some("Workspace server"),
    capability: None,
    stage: Some("Discovery"),
    step: Some("Check feasibility"),
    artifact_kind: Some("PRD"),
    artifact_ref: rev_ref("PRD-12"),
    activity_id: rev_act("pdlc-discovery"),
  }
  let eng_ctx : @reviews.ActivityContext = {
    ..prd_ctx,
    stage: Some("Requirements"),
    artifact_kind: Some("Engineering requirements"),
    artifact_ref: rev_ref("ENG-27"),
    activity_id: rev_act("sdlc-requirements"),
  }
  let adr_ctx : @reviews.ActivityContext = {
    ..prd_ctx,
    component: Some("Software factory"),
    stage: Some("Architecture"),
    artifact_kind: Some("ADR"),
    artifact_ref: rev_ref("ADR-08"),
    activity_id: rev_act("sdlc-architecture"),
  }
  let inf_ctx : @reviews.ActivityContext = {
    ..adr_ctx,
    stage: Some("Published"),
    artifact_ref: rev_ref("ADR-05"),
    activity_id: rev_act("sdlc-published"),
  }

  let prd_asgn = @reviews.resolve_raci_assignments(dir, rules, prd_ctx, 1_000L)
  let eng_asgn = @reviews.resolve_raci_assignments(dir, rules, eng_ctx, 1_000L)
  let adr_asgn = @reviews.resolve_raci_assignments(dir, rules, adr_ctx, 1_000L)
  let inf_asgn = @reviews.resolve_raci_assignments(dir, rules, inf_ctx, 1_000L)

  assert_eq(prd_asgn.length(), 1)
  assert_eq(prd_asgn[0].requested_response, Advice)
  assert_eq(eng_asgn.length(), 1)
  assert_eq(eng_asgn[0].requested_response, ReviewVerdict)
  assert_eq(adr_asgn.length(), 1)
  assert_eq(adr_asgn[0].requested_response, ExplicitApproval)
  assert_eq(inf_asgn.length(), 1)
  assert_eq(inf_asgn[0].requested_response, NoticeOnly)

  // Responding to PRD-12 with Advice succeeds; attempting to respond to Informed ADR-05 is rejected.
  let prd_resp = @reviews.record_review_response(
    dir,
    prd_asgn[0],
    prd_ctx,
    rev_req("req-prd-12"),
    rev_ver("v3"),
    rev_ver("v3"),
    rev_key("k-prd-1"),
    rev_actor("ada"),
    Authenticated,
    Advise,
    VerifiedAuthor(
      actor=rev_actor("kim"),
      revision=rev_ver("v3"),
      model_family=None,
      provider_id=None,
      supervisor=None,
    ),
    None,
    "Offline cache keeps dependencies readable.",
    1_100L,
    [],
  )
  guard prd_resp is Accepted(r_prd) else { fail("expected Accepted on PRD-12") }
  let prd_eval = @reviews.evaluate_participation(
    dir,
    prd_asgn[0],
    prd_ctx,
    rev_ver("v3"),
    [r_prd],
  )
  assert_eq(prd_eval.outcome, Satisfied)

  let inf_resp = @reviews.record_review_response(
    dir,
    inf_asgn[0],
    inf_ctx,
    rev_req("req-adr-05"),
    rev_ver("v1"),
    rev_ver("v1"),
    rev_key("k-inf-1"),
    rev_actor("ada"),
    Authenticated,
    Advise,
    VerifiedAuthor(
      actor=rev_actor("alex"),
      revision=rev_ver("v1"),
      model_family=None,
      provider_id=None,
      supervisor=None,
    ),
    None,
    "noted",
    1_100L,
    [],
  )
  assert_eq(inf_resp, NoticeOnlyRole)
  let inf_eval = @reviews.evaluate_participation(
    dir,
    inf_asgn[0],
    inf_ctx,
    rev_ver("v1"),
    [],
  )
  assert_eq(inf_eval.outcome, NoticeOnly)
}

///|
test "REV-1: departure after approval keeps credit, lost authority before response is denied, emptied team routes to workflow owner" {
  let dir = sample_review_directory()
  let rule : @reviews.RaciRule = {
    id: "rule-adr",
    policy_version: rev_pv("pol-1"),
    scope: @reviews.AssignmentScope::any(),
    role: Accountable,
    target: OrganizationalRole(rev_role("component-architect")),
    participation: AnyMember,
    required_tier: IndependentHumanApproval,
    extra_conditions: [],
    rationale: None,
  }
  let ctx : @reviews.ActivityContext = {
    organization: None,
    suite: None,
    product: None,
    component: Some("Software factory"),
    capability: None,
    stage: Some("Architecture"),
    step: None,
    artifact_kind: Some("ADR"),
    artifact_ref: rev_ref("ADR-08"),
    activity_id: rev_act("decide"),
  }
  let resolved = @reviews.resolve_raci_assignments(dir, [rule], ctx, 1_000L)[0]
  let authorship : @reviews.AuthorshipEvidence = VerifiedAuthor(
    actor=rev_actor("alex"),
    revision=rev_ver("v4"),
    model_family=None,
    provider_id=None,
    supervisor=None,
  )

  // 1. Ada approves while holding component-architect -> Accepted with persisted Authorized snapshot.
  let accepted = @reviews.record_review_response(
    dir,
    resolved,
    ctx,
    rev_req("req-adr-08"),
    rev_ver("v4"),
    rev_ver("v4"),
    rev_key("k-ada-v4"),
    rev_actor("ada"),
    Authenticated,
    Approve,
    authorship,
    None,
    "Approved.",
    1_200L,
    [],
  )
  guard accepted is Accepted(ada_resp) else { fail("expected Accepted") }

  // 2. Ada later leaves the component-architect role -> earlier approval stays credited via snapshot!
  let dir_after_departure : @reviews.ParticipantDirectory = {
    ..dir,
    role_holders: [],
  }
  let eval_after_departure = @reviews.evaluate_participation(
    dir_after_departure,
    resolved,
    ctx,
    rev_ver("v4"),
    [ada_resp],
  )
  assert_eq(eval_after_departure.outcome, Satisfied)

  // 3. A new submission by Ada AFTER losing the role is rejected with AuthorityDenied.
  let denied = @reviews.record_review_response(
    dir_after_departure,
    resolved,
    ctx,
    rev_req("req-adr-08"),
    rev_ver("v4"),
    rev_ver("v4"),
    rev_key("k-ada-after-loss"),
    rev_actor("ada"),
    Authenticated,
    Approve,
    authorship,
    None,
    "Too late",
    1_500L,
    [],
  )
  assert_true(denied is AuthorityDenied(..))

  // 4. Emptied team with AllMembers routes to workflow owner and NEVER passes with zero responses.
  let empty_team_rule : @reviews.RaciRule = {
    id: "rule-empty-team",
    policy_version: rev_pv("pol-1"),
    scope: @reviews.AssignmentScope::any(),
    role: Responsible,
    target: Team(rev_team("empty-team")),
    participation: AllMembers,
    required_tier: SeparateActors,
    extra_conditions: [],
    rationale: None,
  }
  let empty_resolved = @reviews.resolve_raci_assignments(
      dir,
      [empty_team_rule],
      ctx,
      1_000L,
    )[0]
  assert_true(
    empty_resolved.resolution is UnresolvedFallback(owner~, ..) &&
    owner == rev_actor("workflow-owner"),
  )
  let empty_eval = @reviews.evaluate_participation(
    dir,
    empty_resolved,
    ctx,
    rev_ver("v4"),
    [],
  )
  assert_true(empty_eval.outcome is Pending(..))
}

///|
test "REV-1: lost-reply retry returns Duplicate even after active revision advances from v3 to v4" {
  let dir = sample_review_directory()
  let rule : @reviews.RaciRule = {
    id: "rule-adr",
    policy_version: rev_pv("pol-1"),
    scope: @reviews.AssignmentScope::any(),
    role: Accountable,
    target: OrganizationalRole(rev_role("component-architect")),
    participation: AnyMember,
    required_tier: IndependentHumanApproval,
    extra_conditions: [],
    rationale: None,
  }
  let ctx : @reviews.ActivityContext = {
    organization: None,
    suite: None,
    product: None,
    component: Some("Software factory"),
    capability: None,
    stage: Some("Architecture"),
    step: None,
    artifact_kind: Some("ADR"),
    artifact_ref: rev_ref("ADR-08"),
    activity_id: rev_act("decide"),
  }
  let resolved = @reviews.resolve_raci_assignments(dir, [rule], ctx, 1_000L)[0]
  let authorship_v3 : @reviews.AuthorshipEvidence = VerifiedAuthor(
    actor=rev_actor("alex"),
    revision=rev_ver("v3"),
    model_family=None,
    provider_id=None,
    supervisor=None,
  )

  // Stored on v3.
  let first = @reviews.record_review_response(
    dir,
    resolved,
    ctx,
    rev_req("req-adr-08"),
    rev_ver("v3"),
    rev_ver("v3"),
    rev_key("k-v3-lost-reply"),
    rev_actor("ada"),
    Authenticated,
    Approve,
    authorship_v3,
    None,
    "Looks good on v3",
    1_000L,
    [],
  )
  guard first is Accepted(v3_record) else { fail("expected Accepted on v3") }

  // Active target moves to v4; client retries the exact lost-reply submission with k-v3-lost-reply.
  let retry = @reviews.record_review_response(
    dir,
    resolved,
    ctx,
    rev_req("req-adr-08"),
    rev_ver("v4"),
    rev_ver("v3"),
    rev_key("k-v3-lost-reply"),
    rev_actor("ada"),
    Authenticated,
    Approve,
    authorship_v3,
    None,
    "Looks good on v3",
    1_500L,
    [v3_record],
  )
  assert_eq(retry, Duplicate(v3_record))

  // Meanwhile v3_record is preserved in historical_responses and CANNOT fulfill v4!
  let eval_v4 = @reviews.evaluate_participation(
    dir,
    resolved,
    ctx,
    rev_ver("v4"),
    [v3_record],
  )
  assert_true(eval_v4.outcome is Pending(..))
  assert_eq(eval_v4.historical_responses, [v3_record])
  assert_eq(eval_v4.credited_responses, [])

  // A NEW submission referencing v3 returns StaleRevision(expected="v4", received="v3").
  let stale = @reviews.record_review_response(
    dir,
    resolved,
    ctx,
    rev_req("req-adr-08"),
    rev_ver("v4"),
    rev_ver("v3"),
    rev_key("k-new-stale"),
    rev_actor("ada"),
    Authenticated,
    Approve,
    authorship_v3,
    None,
    "Another try on v3",
    1_600L,
    [v3_record],
  )
  assert_eq(
    stale,
    StaleRevision(expected=rev_ver("v4"), received=rev_ver("v3")),
  )
}
