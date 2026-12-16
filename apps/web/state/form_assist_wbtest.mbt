// Pure state unit tests for Products Studio `Assist form` (Tasks 4.1, 4.2, 4.3):
// - Zero assist RPCs on ordinary navigation, workspace switch, and form open
// - Lazy read-only provider loading, default locks, explicit replacement checkboxes
//   (including single scalar custom attribute while complex attributes stay protected)
// - Lossless form capture (incomplete create before Save enabled; invalid/duplicate attrs rejected)
// - Disconnected / unregistered / zero-provider guards
// - `UI-1` request/cancel/reconnect/staleness: late start ack, duplicate terminal events,
//   workspace A->B->A, reopened form, typing while waiting or confirming, cancel from Sessions,
//   preservation of unrelated Agent drawer prompt & selection
// - Conditional subset preview: partial subset merge, placement-change confirmation,
//   deselected title keeps original destination, invalid subset leaves draft intact,
//   independent OKF Markdown preview, explicit Save required.

///|
fn fa_test_provider(
  id : String,
  allowed : Array[@app.AgentMutationPolicyDto],
  preferred~ : Bool = false,
) -> @app.AgentProviderStatus {
  {
    id,
    display_name: id,
    availability: Available(version="1.0.0"),
    declared_capabilities: {
      stream_granularity: TokenDeltas,
      can_resume: true,
      structured_output: true,
      allowed_mutations: allowed,
    },
    effective_allowed_mutations: allowed,
    is_default: preferred,
    is_preferred: preferred,
    models: [{ id: "claude-sonnet", efforts: [Low, Medium, High], }],
    default_efforts: [Low, Medium, High],
  }
}

///|
fn fa_test_binding(
  proj : @app.ProjectId,
  ws : @app.WorkspaceId,
) -> @app.WorkspaceBindingStamp {
  {
    project: proj,
    workspace: ws,
    registered_root: "/code/research",
    physical_root: "/code/research",
    repo_identity: "/code/research",
    branch: Some("main"),
    head_tip: Some("abc1234"),
    workspace_generation: 0L,
  }
}

///|
fn fa_setup_studio_model(
  is_create~ : Bool = true,
) -> (Model, @app.ProjectId, @app.WorkspaceId, @app.WorkspaceId) raise {
  let view = connected_view()
  let proj = id(1)
  let w1 = test_ws(1, "/code/research", "main")
  let w2 = test_ws(2, "/code/research-2", "feat")
  view.send(HashChanged(ProjectRoute(proj)))
  view.send(
    WorkspacesListed(
      proj,
      Populated(try! @app.WorkspaceSet([w1, w2], default_id=w1.id)),
    ),
  )
  let prod = test_product(
    "Billing",
    "kb",
    "/products/billing/product.md",
    fingerprint="fp-billing-1",
    attributes=[
      { key: "x-tier", value: "gold", is_scalar: true, },
      { key: "x-nested", value: "{a: 1}", is_scalar: false, },
    ],
  )
  let report = empty_report(w1.id, products=[prod], writable_bundles=["kb"])
  view.send(ActionChosen(SelectStripItem(Products)))
  view.send(ProductsListed(w1.id, Available(report)))
  if is_create {
    view.send(
      ProductsAction(
        StartCreate(
          kind=Product,
          suite=None,
          parent_product=None,
          default_bundle=None,
        ),
      ),
    )
  } else {
    view.send(
      ProductsAction(
        StartEditProduct(
          bundle_label="kb",
          document_path="/products/billing/product.md",
          focus_charter=false,
        ),
      ),
    )
  }
  (view.model, proj, w1.id, w2.id)
}

///|
test "Task 4.1: zero assist reads on ordinary navigation; lazy provider load; incomplete create & intentional attribute replacement" {
  let view = connected_view()
  let proj = id(1)
  let w1 = test_ws(1, "/code/research", "main")
  view.send(HashChanged(ProjectRoute(proj)))
  view.send(
    WorkspacesListed(
      proj,
      Populated(try! @app.WorkspaceSet([w1], default_id=w1.id)),
    ),
  )
  let (_, nav_fx) = step(view.model, ActionChosen(SelectStripItem(Products)))
  assert_false(
    nav_fx
    .iter()
    .any(e => {
      e is Call(ListFormAssistProviders(_, _)) ||
      e is Call(StartAgentSession(_, _))
    }),
  )

  let (m0, _, ws1, _) = fa_setup_studio_model(is_create=true)
  // Opening create form emits ZERO assist reads and leaves Assist closed.
  assert_eq(m0.products_authoring.assist.phase, AssistClosed)
  assert_eq(m0.products_authoring.assist.providers, AssistProvidersIdle)

  // Prefill Owner & Lifecycle while Title stays blank (cannot Save yet!).
  let (m1, _) = step(m0, ProductsAction(SetDraftOwner("platform-team")))
  let (m2, _) = step(m1, ProductsAction(SetDraftLifecycle("active")))
  let draft = m2.products_authoring.draft.unwrap()
  assert_false(draft.can_save())
  // Title is blank (eligible by default); Owner & Lifecycle are locked by default!
  let blanks = draft_blank_eligible_fields(draft)
  let locked = draft_replaceable_locked_fields(draft)
  assert_true(blanks.iter().any(f => f == Title))
  assert_true(locked.iter().any(f => f == Owner))
  assert_true(locked.iter().any(f => f == Lifecycle))

  // Opening Assist panel triggers lazy `ListFormAssistProviders` once.
  let (m3, open_fx) = step(m2, FormAssistAction(ToggleAssistPanel))
  assert_eq(m3.products_authoring.assist.phase, AssistComposing)
  assert_true(open_fx.iter().any(e => e is Call(ListFormAssistProviders(1, _))))

  // Load providers: one WorkspaceWrite-only (excluded!) and one ReadOnly-capable (selected!).
  let (m4, _) = step(
    m3,
    FormAssistProvidersLoaded(1, [
      fa_test_provider("write-only", [WorkspaceWrite]),
      fa_test_provider("claude", [ReadOnly, WorkspaceWrite], preferred=true),
    ]),
  )
  assert_eq(
    m4.products_authoring.assist.effective_provider().map(p => p.id),
    Some("claude"),
  )

  // Submitting incomplete create (blank Title) SUCCEEDS before Save is enabled,
  // with fixed ReadOnly policy and empty requested_fields (Owner & Lifecycle protected!).
  let (m5, sub_fx) = step(m4, FormAssistAction(SubmitAssistForm))
  let mut saw_start = false
  for eff in sub_fx {
    match eff {
      Call(StartAgentSession(_, req)) => {
        saw_start = true
        assert_eq(req.action, Some("assist-form"))
        assert_eq(req.mutation_policy, Some(ReadOnly))
        assert_eq(req.provider_id, Some("claude"))
        guard req.target is Some(ProductForm(form)) else {
          fail("expected ProductForm target")
        }
        assert_eq(form.visible.title, "")
        assert_eq(form.visible.owner, Some("platform-team"))
        assert_eq(form.requested_fields.length(), 0)
      }
      _ => ()
    }
  }
  assert_true(saw_start)
  assert_true(m5.products_authoring.assist.phase is AssistStarting(..))

  // Edit form: intentional replacement of one scalar custom attribute (`x-tier`),
  // while complex attribute (`x-nested`) is NEVER offered or unlocked!
  let (me0, _, _, _) = fa_setup_studio_model(is_create=false)
  let edraft = me0.products_authoring.draft.unwrap()
  let elocked = draft_replaceable_locked_fields(edraft)
  assert_true(elocked.iter().any(f => f == CustomAttribute(key="x-tier")))
  assert_false(elocked.iter().any(f => f == CustomAttribute(key="x-nested")))
  let (me1, _) = step(me0, FormAssistAction(ToggleAssistPanel))
  let (me2, _) = step(
    me1,
    FormAssistProvidersLoaded(1, [
      fa_test_provider("claude", [ReadOnly], preferred=true),
    ]),
  )
  let (me3, _) = step(
    me2,
    FormAssistAction(ToggleRequestedField(CustomAttribute(key="x-tier"))),
  )
  // Even if someone tried to toggle complex attr, capture_form_target filters it out!
  let (me4, _) = step(
    me3,
    FormAssistAction(ToggleRequestedField(CustomAttribute(key="x-nested"))),
  )
  let (_, edit_fx) = step(me4, FormAssistAction(SubmitAssistForm))
  let mut checked_edit = false
  for eff in edit_fx {
    if eff is Call(StartAgentSession(_, req)) {
      guard req.target is Some(ProductForm(form)) else {
        fail("expected ProductForm")
      }
      assert_eq(form.requested_fields, [CustomAttribute(key="x-tier")])
      checked_edit = true
    }
  }
  assert_true(checked_edit)
  ignore(ws1)
}

///|
test "Task 4.1: disconnected state, no read-only provider, and invalid custom attribute reject submit cleanly" {
  let (m0, _, _, _) = fa_setup_studio_model(is_create=true)
  let (m1, _) = step(m0, FormAssistAction(ToggleAssistPanel))
  // Provider list has ZERO ReadOnly-capable providers -> explains limitation, sends zero start RPCs!
  let (m2, _) = step(
    m1,
    FormAssistProvidersLoaded(1, [
      fa_test_provider("write-only", [WorkspaceWrite]),
    ]),
  )
  let (m3, fx_no_prov) = step(m2, FormAssistAction(SubmitAssistForm))
  assert_false(fx_no_prov.iter().any(e => e is Call(StartAgentSession(_, _))))
  assert_true(
    m3.products_authoring.assist.phase
    is AssistTerminalNotice(kind=NoticeFailed, ..),
  )

  // Disconnected state sends zero start RPCs and preserves manual editing.
  let (m4, _) = step(
    m1,
    FormAssistProvidersLoaded(1, [
      fa_test_provider("claude", [ReadOnly], preferred=true),
    ]),
  )
  let (m5, _) = step(m4, ConnectionChanged(Reconnecting))
  let (m6, fx_disc) = step(m5, FormAssistAction(SubmitAssistForm))
  assert_false(fx_disc.iter().any(e => e is Call(StartAgentSession(_, _))))
  assert_true(
    m6.products_authoring.assist.phase
    is AssistTerminalNotice(kind=NoticeFailed, ..),
  )
  // Manual editing still works while disconnected!
  let (m7, _) = step(m6, ProductsAction(SetDraftTitle("Manual Title")))
  assert_eq(m7.products_authoring.draft.unwrap().title, "Manual Title")

  // Invalid custom attribute key blocks capture losslessly without coercing to blank.
  let (m8, _) = step(m4, ProductsAction(AddDraftAttribute))
  let (m9, _) = step(m8, ProductsAction(UpdateDraftAttributeKey(0, "title")))
  let (m10, _) = step(m9, ProductsAction(UpdateDraftAttributeValue(0, "bad")))
  let (m11, fx_bad) = step(m10, FormAssistAction(SubmitAssistForm))
  assert_false(fx_bad.iter().any(e => e is Call(StartAgentSession(_, _))))
  assert_true(!m11.products_authoring.assist.capture_issues.is_empty())
}

///|
test "Task 4.2: UI-1 late start reconnect, duplicate terminal dedup, workspace A->B->A, reopened form, typing guard, cancel from Sessions, and drawer preservation" {
  let (m0, proj, w1, w2) = fa_setup_studio_model(is_create=true)
  // Seed unrelated Agent Sessions drawer prompt & selection — must remain untouched!
  let m0_with_drawer = {
    ..m0,
    agents: {
      ..m0.agents,
      selected_session_id: Some("unrelated-sess-1"),
      composer: { ..m0.agents.composer, prompt: "My unsent drawer prompt", },
    },
  }
  let (m1, _) = step(m0_with_drawer, FormAssistAction(ToggleAssistPanel))
  let (m2, _) = step(
    m1,
    FormAssistProvidersLoaded(1, [
      fa_test_provider("claude", [ReadOnly], preferred=true),
    ]),
  )
  let (m3, fx_start) = step(m2, FormAssistAction(SubmitAssistForm))
  // Unrelated drawer prompt & selection untouched!
  assert_eq(m3.agents.composer.prompt, "My unsent drawer prompt")
  assert_eq(m3.agents.selected_session_id, Some("unrelated-sess-1"))
  let cid = m3.products_authoring.assist.pending_start_request_id().unwrap()
  assert_true(
    fx_start.iter().any(e => e is Call(StartAgentSession(id, _)) && id == cid),
  )

  // Simulate disconnect BEFORE start ack -> transitions to AssistReconcilingStart;
  // on reconnect, replays exact frozen StartAgentSession ONCE!
  let (m_disc, _) = step(m3, ConnectionChanged(Reconnecting))
  assert_true(
    m_disc.products_authoring.assist.phase is AssistReconcilingStart(..),
  )
  let (m_reconn, fx_reconn) = step(m_disc, ConnectionChanged(Connected))
  let replay_starts = fx_reconn
    .iter()
    .filter(e => e is Call(StartAgentSession(id, _)) && id == cid)
    .count()
  assert_eq(replay_starts, 1)

  // Start ack arrives -> transitions to AssistRunning and fires 1 watermarked ReadAgentSession.
  let (m_run, fx_read) = step(
    m_reconn,
    AgentStartSucceeded(cid, {
      session_id: "sess-fa-1",
      turn_id: "turn-1",
      start_sequence: 2L,
    }),
  )
  assert_eq(
    m_run.products_authoring.assist.active_session_id(),
    Some("sess-fa-1"),
  )
  assert_true(
    fx_read.iter().any(e => e is Call(ReadAgentSession("sess-fa-1", _, _))),
  )
  // Unrelated drawer state STILL untouched!
  assert_eq(m_run.agents.composer.prompt, "My unsent drawer prompt")
  assert_eq(m_run.agents.selected_session_id, Some("unrelated-sess-1"))

  // Duplicate terminal events (live TurnCompleted + snapshot AgentSessionRead) reconcile ONCE!
  let outcome : @app.ProductFormAssistOutcome = {
    version: @app.product_form_outcome_version,
    workspace: { project: proj, workspace: w1, },
    form_id: m_run.products_authoring.active_form_id,
    revision: m_run.products_authoring.draft_revision,
    binding: fa_test_binding(proj, w1),
    expected_fingerprint: None,
    default_destination: CreateDestination(
      bundle_dir="kb",
      document_path="/products/product/product.md",
      bootstrap_bundle=false,
      bundle_exists=true,
      document_exists=false,
    ),
    sources: [
      {
        id: "src-1",
        label: "README.md",
        category: "repo_doc",
        excerpt_truncated: false,
      },
    ],
    omissions: [],
    status: SuggestionsReady(
      suggestions=[
        {
          field: Description,
          value: TextValue("Event-sourced billing engine."),
          rationale: "From README.md",
          source_ids: ["src-1"],
          grounded: true,
        },
        {
          field: Owner,
          value: TextValue("billing-team"),
          rationale: "From CODEOWNERS",
          source_ids: ["src-1"],
          grounded: true,
        },
      ],
      findings=[],
      placement_impact=None,
    ),
  }
  let completed_ev : @app.AgentSessionEvent = {
    session_id: "sess-fa-1",
    sequence: 5L,
    turn_id: Some("turn-1"),
    payload: TurnCompleted(
      turn_id="turn-1",
      answer="2 verified suggestion(s) ready.",
      structured_output=Some(outcome.to_json()),
      usage=None,
    ),
  }
  let (m_rev1, _) = step(m_run, AgentSessionEventReceived(completed_ev))
  assert_true(m_rev1.products_authoring.assist.phase is AssistReviewing(..))
  // User dismisses Owner, then duplicate TurnCompleted arrives -> dismissal MUST survive!
  let (m_rev2, _) = step(m_rev1, FormAssistAction(DismissSuggestion(Owner)))
  let (m_rev3, _) = step(m_rev2, AgentSessionEventReceived(completed_ev))
  guard m_rev3.products_authoring.assist.phase
    is AssistReviewing(selected_fields~, dismissed_fields~, ..) else {
    fail("expected AssistReviewing")
  }
  assert_eq(selected_fields, [Description])
  assert_eq(dismissed_fields, [Owner])

  // Cancel from Sessions drawer (`TurnCancelled` event) reflects Cancelled in Studio without mutating draft!
  let (m_c0, _) = step(
    m_run,
    AgentSessionEventReceived({
      session_id: "sess-fa-1",
      sequence: 6L,
      turn_id: Some("turn-1"),
      payload: TurnCancelled(turn_id="turn-1", usage=None),
    }),
  )
  assert_true(
    m_c0.products_authoring.assist.phase
    is AssistTerminalNotice(kind=NoticeCancelled, ..),
  )
  assert_eq(m_c0.products_authoring.draft.unwrap().description, "")

  // Typing while waiting invalidates delayed TurnCompleted!
  let (m_typed, _) = step(m_run, ProductsAction(SetDraftOwner("typed-owner")))
  assert_true(
    m_typed.products_authoring.assist.phase
    is AssistTerminalNotice(kind=NoticeSuperseded, ..),
  )
  let (m_after_late, _) = step(m_typed, AgentSessionEventReceived(completed_ev))
  assert_eq(m_after_late.products_authoring.draft.unwrap().owner, "typed-owner")
  assert_true(
    m_after_late.products_authoring.assist.phase
    is AssistTerminalNotice(kind=NoticeSuperseded, ..),
  )

  // Workspace A -> B -> A increments workspace_generation so stale events never apply!
  let gen_a1 = m_run.products_authoring.workspace_generation
  let (m_b, _) = step(m_run, HashChanged(WorkspaceRoute(proj, w2)))
  let (m_a2, _) = step(m_b, HashChanged(WorkspaceRoute(proj, w1)))
  assert_true(m_a2.products_authoring.workspace_generation > gen_a1)
  assert_eq(m_a2.products_authoring.draft, None)
  let (m_a2_reopen, _) = step(
    m_a2,
    ProductsAction(
      StartCreate(
        kind=Product,
        suite=None,
        parent_product=None,
        default_bundle=None,
      ),
    ),
  )
  // New form gets strictly greater form_id -> old completed_ev cannot apply!
  assert_not_eq(
    m_a2_reopen.products_authoring.active_form_id,
    m_run.products_authoring.active_form_id,
  )
  let (m_a2_late, _) = step(
    m_a2_reopen,
    AgentSessionEventReceived(completed_ev),
  )
  assert_eq(m_a2_late.products_authoring.assist.phase, AssistClosed)
}

///|
test "Task 4.3 state: subset preview merges only selected fields, enforces placement confirmation, handles invalid subset, and leaves OKF preview independent" {
  let (m0, proj, w1, _) = fa_setup_studio_model(is_create=true)
  // Switch bundle preset to PerResourceKb so Title controls kb/<slug>!
  let (m1, _) = step(m0, ProductsAction(SelectDraftBundlePreset(PerResourceKb)))
  let (m2, _) = step(m1, ProductsAction(SetDraftTitle("Alpha")))
  let (m3, _) = step(m2, FormAssistAction(ToggleAssistPanel))
  let (m4, _) = step(
    m3,
    FormAssistProvidersLoaded(1, [
      fa_test_provider("claude", [ReadOnly], preferred=true),
    ]),
  )
  let (m5, _) = step(m4, FormAssistAction(ToggleRequestedField(Title)))
  let (m6, _) = step(m5, FormAssistAction(SubmitAssistForm))
  let cid = m6.products_authoring.assist.pending_start_request_id().unwrap()
  let (m7, _) = step(
    m6,
    AgentStartSucceeded(cid, {
      session_id: "sess-sub-1",
      turn_id: "turn-1",
      start_sequence: 2L,
    }),
  )
  let orig_dest : @app.ProductDestinationExpectation = CreateDestination(
    bundle_dir="kb/alpha",
    document_path="/product.md",
    bootstrap_bundle=true,
    bundle_exists=false,
    document_exists=false,
  )
  let prop_dest : @app.ProductDestinationExpectation = CreateDestination(
    bundle_dir="kb/beta",
    document_path="/product.md",
    bootstrap_bundle=true,
    bundle_exists=false,
    document_exists=false,
  )
  let outcome : @app.ProductFormAssistOutcome = {
    version: @app.product_form_outcome_version,
    workspace: { project: proj, workspace: w1, },
    form_id: m7.products_authoring.active_form_id,
    revision: m7.products_authoring.draft_revision,
    binding: fa_test_binding(proj, w1),
    expected_fingerprint: None,
    default_destination: orig_dest,
    sources: [
      {
        id: "src-1",
        label: "README.md",
        category: "repo_doc",
        excerpt_truncated: false,
      },
    ],
    omissions: [],
    status: SuggestionsReady(
      suggestions=[
        {
          field: Title,
          value: TextValue("Beta"),
          rationale: "Matches README heading.",
          source_ids: ["src-1"],
          grounded: true,
        },
        {
          field: Description,
          value: TextValue("Beta billing platform."),
          rationale: "Matches README summary.",
          source_ids: ["src-1"],
          grounded: true,
        },
      ],
      findings=[],
      placement_impact=Some({
        original_bundle_dir: "kb/alpha",
        original_document_path: "/product.md",
        original_bootstrap_bundle: true,
        proposed_bundle_dir: "kb/beta",
        proposed_document_path: "/product.md",
        proposed_bootstrap_bundle: true,
        changes_destination: true,
        original_precondition: orig_dest,
        proposed_precondition: prop_dest,
      }),
    ),
  }
  let (m8, _) = step(
    m7,
    AgentSessionEventReceived({
      session_id: "sess-sub-1",
      sequence: 5L,
      turn_id: Some("turn-1"),
      payload: TurnCompleted(
        turn_id="turn-1",
        answer="2 suggestions ready.",
        structured_output=Some(outcome.to_json()),
        usage=None,
      ),
    }),
  )

  // 1. Applying with Title selected BEFORE confirming placement change is blocked!
  let (m_block, fx_block) = step(m8, FormAssistAction(ApplySelectedSuggestions))
  assert_false(
    fx_block.iter().any(e => e is Call(PreviewProductAssistSubset(_, _))),
  )
  assert_eq(m_block.products_authoring.draft.unwrap().title, "Alpha")

  // 2. Deselecting Title previews ORIGINAL destination (`kb/alpha`) without placement confirmation!
  let (m_no_title, _) = step(
    m8,
    FormAssistAction(ToggleSuggestionSelected(Title)),
  )
  let (m_sub_req, fx_sub) = step(
    m_no_title,
    FormAssistAction(ApplySelectedSuggestions),
  )
  let mut preview_seq = 0
  for eff in fx_sub {
    if eff is Call(PreviewProductAssistSubset(seq, req)) {
      preview_seq = seq
      assert_eq(req.precondition.map(p => p.destination), Some(orig_dest))
    }
  }
  assert_true(preview_seq > 0)

  // 2a. Invalid subset (Unavailable) leaves draft unchanged!
  let (m_unavail, _) = step(
    m_sub_req,
    ProductAssistSubsetPreviewReplied(
      w1,
      preview_seq,
      Unavailable("Destination occupied"),
    ),
  )
  assert_eq(m_unavail.products_authoring.draft.unwrap().description, "")
  assert_true(
    m_unavail.products_authoring.assist.phase
    is AssistReviewing(preview_state=SubsetPreviewFailed(..), ..),
  )

  // 2b. Valid subset reply merges ONLY Description (Title stays "Alpha", bundle stays "kb/alpha")!
  let (m_sub_req2, fx_sub2) = step(
    m_unavail,
    FormAssistAction(ApplySelectedSuggestions),
  )
  let mut seq2 = 0
  for eff in fx_sub2 {
    if eff is Call(PreviewProductAssistSubset(seq, _)) {
      seq2 = seq
    }
  }
  let (m_merged, _) = step(
    m_sub_req2,
    ProductAssistSubsetPreviewReplied(
      w1,
      seq2,
      Available(
        markdown="# Alpha\n",
        target_bundle="kb/alpha",
        target_path="/product.md",
        findings=[],
        additional_files=["kb/alpha/index.md"],
      ),
    ),
  )
  let final_draft = m_merged.products_authoring.draft.unwrap()
  assert_eq(final_draft.title, "Alpha")
  assert_eq(final_draft.bundle_dir, "kb/alpha")
  assert_eq(final_draft.description, "Beta billing platform.")
  // No SaveProductResource was emitted — user must still choose Save explicitly!
  assert_eq(m_merged.products_authoring.pending_mutation, NoPendingMutation)
  // Independent OKF Markdown tab preview still works cleanly after merge!
  let (_, md_fx) = step(m_merged, ProductsAction(SelectStudioTab(OkfMarkdown)))
  assert_true(md_fx.iter().any(e => e is Call(PreviewProductDraft(_, _))))

  // 3. Confirming placement change with Title selected previews `kb/beta` and updates bundle_dir on merge!
  let (m_conf, _) = step(m8, FormAssistAction(TogglePlacementConfirmed))
  let (m_conf_req, fx_conf) = step(
    m_conf,
    FormAssistAction(ApplySelectedSuggestions),
  )
  let mut seq3 = 0
  for eff in fx_conf {
    if eff is Call(PreviewProductAssistSubset(seq, req)) {
      seq3 = seq
      assert_eq(req.precondition.map(p => p.destination), Some(prop_dest))
    }
  }
  let (m_conf_merged, _) = step(
    m_conf_req,
    ProductAssistSubsetPreviewReplied(
      w1,
      seq3,
      Available(
        markdown="# Beta\n",
        target_bundle="kb/beta",
        target_path="/product.md",
        findings=[],
        additional_files=["kb/beta/index.md"],
      ),
    ),
  )
  assert_eq(m_conf_merged.products_authoring.draft.unwrap().title, "Beta")
  assert_eq(
    m_conf_merged.products_authoring.draft.unwrap().bundle_dir,
    "kb/beta",
  )

  // 4. Regression: unchecking placement confirmation while SubsetPreviewPending
  //    invalidates the pending preview so a late reply CANNOT merge Title!
  let (m_uncheck, _) = step(
    m_conf_req,
    FormAssistAction(TogglePlacementConfirmed),
  )
  let (m_late_after_uncheck, _) = step(
    m_uncheck,
    ProductAssistSubsetPreviewReplied(
      w1,
      seq3,
      Available(
        markdown="# Beta\n",
        target_bundle="kb/beta",
        target_path="/product.md",
        findings=[],
        additional_files=["kb/beta/index.md"],
      ),
    ),
  )
  assert_eq(
    m_late_after_uncheck.products_authoring.draft.unwrap().title,
    "Alpha",
  )
  assert_eq(
    m_late_after_uncheck.products_authoring.draft.unwrap().bundle_dir,
    "kb/alpha",
  )

  // 5. Regression: AgentSessionReadFailed and AgentCancelFailed recover Studio
  //    Assist without mutating `model.agents.notice`!
  let (m_run_cancel, _) = step(m7, FormAssistAction(CancelAssistForm))
  assert_true(
    m_run_cancel.products_authoring.assist.phase is AssistCancelling(..),
  )
  let (m_cancel_err, _) = step(m_run_cancel, AgentCancelFailed("RPC timeout"))
  assert_true(
    m_cancel_err.products_authoring.assist.phase
    is AssistTerminalNotice(kind=NoticeFailed, ..),
  )
  assert_eq(m_cancel_err.agents.notice, None)
  let (m_read_err, _) = step(
    m7,
    AgentSessionReadFailed("sess-sub-1", 1, "Network dropped"),
  )
  assert_true(
    m_read_err.products_authoring.assist.phase
    is AssistTerminalNotice(kind=NoticeFailed, ..),
  )
  assert_eq(m_read_err.agents.notice, None)

  // 6. Regression: case-variant duplicate x-Tier/x-tier rejected, blank Linked
  //    charter path rejected, and cleared scalar x-* remains replaceable!
  let ws_ref = m8.active_workspace_ref().unwrap()
  let alpha_prod : @app.DeclaredProduct = {
    source_paths: [],
    shared_components: [],
    policy: None,
    kind: Product,
    bundle_label: "kb/alpha",
    document_path: "/product.md",
    document_fingerprint: Some("fp-1"),
    access: ReadWrite,
    title: "Alpha",
    description: "Desc",
    owner: None,
    version: None,
    versioning_strategy: None,
    lifecycle: None,
    suite: None,
    member_products: [],
    repositories: [],
    tags: [],
    charter: Missing,
    requirements: [],
    components: [],
    connections: [],
    attributes: [{ key: "x-tier", value: "gold", is_scalar: true, }],
    problem_count: 0,
    declared_type: None,
  }
  let edit_draft = ProductStudioDraft::from_product(alpha_prod)
  let cleared_attr_draft : ProductStudioDraft = {
    ..edit_draft,
    attributes: [
      {
        key: "x-tier",
        value: "",
        is_scalar: true,
        original_key: Some("x-tier"),
      },
    ],
  }
  assert_true(
    draft_replaceable_locked_fields(cleared_attr_draft)
    .iter()
    .any(f => f == CustomAttribute(key="x-tier")),
  )
  let dup_case_draft : ProductStudioDraft = {
    ..edit_draft,
    attributes: [
      { key: "x-Tier", value: "a", is_scalar: true, original_key: None, },
      { key: "x-tier", value: "b", is_scalar: true, original_key: None, },
    ],
  }
  assert_true(
    dup_case_draft.capture_form_target(
      workspace=ws_ref,
      form_id="f-dup",
      revision=1L,
      requested_fields=[],
      writable_bundles=["kb/alpha"],
    )
    is Err(_),
  )
  let blank_linked_draft : ProductStudioDraft = {
    ..edit_draft,
    charter_mode: Linked,
    charter_path: "",
  }
  assert_true(
    blank_linked_draft.capture_form_target(
      workspace=ws_ref,
      form_id="f-linked",
      revision=1L,
      requested_fields=[],
      writable_bundles=["kb/alpha"],
    )
    is Err(_),
  )

  // 7. Regression: ReloadDraftFromReport invalidates active Assist review!
  let m_with_report = step(
      m8,
      ProductsListed(
        w1,
        Available({
          workspace: w1,
          products: [alpha_prod],
          capabilities: [],
          archived_capabilities: [],
          baseline_policy: None,
          standalone_components: [],
          archived_products: [],
          archived_components: [],
          trashed_items: [],
          writable_bundles: ["kb/alpha"],
          findings: [],
          problems: [],
        }),
      ),
    ).0
  let m_edit_rev : Model = {
    ..m_with_report,
    products_authoring: {
      ..m_with_report.products_authoring,
      draft: Some(edit_draft),
    },
  }
  let m_reloaded = step(m_edit_rev, ProductsAction(ReloadDraftFromReport)).0
  assert_true(
    m_reloaded.products_authoring.assist.phase is AssistClosed ||
    m_reloaded.products_authoring.assist.phase is AssistComposing,
  )
}

///|
test "Assist first starts from independent pages use distinct IDs and advance the shared session counter" {
  fn submit(page : String) -> String raise {
    let (model, _, _, _) = fa_setup_studio_model(is_create=true)
    let initial = { ..model, agents: { ..model.agents, client_nonce: page, }, }
    let opened = step(initial, FormAssistAction(ToggleAssistPanel)).0
    let ready = step(
        opened,
        FormAssistProvidersLoaded(1, [
          fa_test_provider("claude", [ReadOnly], preferred=true),
        ]),
      ).0
    let (pending, effects) = step(ready, FormAssistAction(SubmitAssistForm))
    let cid = pending.products_authoring.assist
      .pending_start_request_id()
      .unwrap()
    assert_true(
      effects
      .iter()
      .any(e => {
        e is Call(StartAgentSession(id, request)) &&
        id == cid &&
        request.client_request_id == Some(cid)
      }),
    )
    assert_eq(cid, ready.agents.allocate_client_request_id().1)
    assert_true(cid != pending.agents.allocate_client_request_id().1)
    cid
  }
  assert_true(submit("first-page") != submit("second-page"))
}

///|
test "Assist lists retain the exact verified items through Studio and save mode" {
  let (model, _, _, _) = fa_setup_studio_model(is_create=true)
  let tags : ReadOnlyArray[String] = ["sales enterprise", "日本語"]
  let repos : ReadOnlyArray[String] = ["org/project", "org/one,two"]
  let draft = apply_selected_form_suggestions_to_draft(
    model.products_authoring.draft.unwrap(),
    [
      {
        field: Tags,
        value: StringListValue(tags),
        rationale: "tags",
        source_ids: [],
        grounded: false,
      },
      {
        field: Repositories,
        value: StringListValue(repos),
        rationale: "repos",
        source_ids: [],
        grounded: false,
      },
    ],
    [Tags, Repositories],
    [],
  )
  guard draft.to_save_mode() is Create(saved) else {
    fail("expected a create draft")
  }
  assert_eq(saved.tags, tags)
  assert_eq(saved.repositories, repos)
}

///|
test "F7/F8/F9: Studio Assist exact model efforts, single-submit guard, and global Escape priority" {
  let (m0, _, _, _) = fa_setup_studio_model(is_create=true)
  let p_claude : @app.AgentProviderStatus = {
    id: "claude",
    display_name: "Claude Code",
    availability: Available(version="2.0.0"),
    declared_capabilities: {
      stream_granularity: TokenDeltas,
      can_resume: true,
      structured_output: true,
      allowed_mutations: [ReadOnly],
    },
    effective_allowed_mutations: [ReadOnly],
    is_default: true,
    is_preferred: true,
    models: [
      { id: "claude-sonnet-4-6", efforts: [Low, High], },
      { id: "claude-no-effort", efforts: [], },
    ],
    default_efforts: [Low, Medium, High],
  }
  let m1 = step(m0, FormAssistAction(ToggleAssistPanel)).0
  let m2 = step(m1, FormAssistProvidersLoaded(1, [p_claude])).0
  assert_eq(m2.products_authoring.assist.efforts(), [Low, High])

  // Select High on claude-sonnet-4-6, then switch to Custom… -> unknown model clears effort (F7).
  let m3 = step(m2, FormAssistAction(SelectAssistEffort(Some(High)))).0
  assert_eq(m3.products_authoring.assist.valid_effort(), Some(High))
  let m4 = step(m3, FormAssistAction(ChooseAssistModel("", true))).0
  assert_true(m4.products_authoring.assist.custom_model)
  assert_eq(m4.products_authoring.assist.efforts(), [])
  assert_eq(m4.products_authoring.assist.selected_effort, None)
  // Blank custom model disables submission and reducer emits zero calls (F8).
  assert_false(
    m4.products_authoring.assist.can_submit(
      m4,
      m4.products_authoring.draft.unwrap(),
    ),
  )
  assert_eq(step(m4, FormAssistAction(SubmitAssistForm)).1.length(), 0)

  // Unknown custom model offers no efforts (does NOT fall back to default_efforts!).
  let m5 = step(m4, FormAssistAction(SetAssistModel("custom-unknown-v1"))).0
  assert_eq(m5.products_authoring.assist.efforts(), [])
  assert_eq(m5.products_authoring.assist.valid_effort(), None)

  // Typing an exact advertised model ID in custom input restores its exact efforts.
  let m6 = step(m5, FormAssistAction(SetAssistModel("claude-sonnet-4-6"))).0
  assert_eq(m6.products_authoring.assist.efforts(), [Low, High])
  let m7 = step(m6, FormAssistAction(SelectAssistEffort(Some(High)))).0
  assert_eq(m7.products_authoring.assist.valid_effort(), Some(High))

  // Switching to an advertised model with empty efforts clears effort (no default fallback).
  let m8 = step(
      m7,
      FormAssistAction(ChooseAssistModel("claude-no-effort", false)),
    ).0
  assert_eq(m8.products_authoring.assist.efforts(), [])
  assert_eq(m8.products_authoring.assist.selected_effort, None)

  // Switching back to Provider default restores default_efforts.
  let m9 = step(m8, FormAssistAction(ChooseAssistModel("", false))).0
  assert_eq(m9.products_authoring.assist.efforts(), [Low, Medium, High])
  let m10 = step(m9, FormAssistAction(SelectAssistEffort(Some(Medium)))).0
  // Provider refresh removing Medium reconciles selected_effort to None (F7).
  let m10_load = step(m10, FormAssistAction(RetryLoadAssistProviders)).0
  let p_refreshed : @app.AgentProviderStatus = {
    ..p_claude,
    default_efforts: [Low],
  }
  let m11 = step(
      m10_load,
      FormAssistProvidersLoaded(
        m10_load.products_authoring.assist.providers_gen,
        [p_refreshed],
      ),
    ).0
  // Same-provider refresh preserves explicit Provider default (`""`) and reconciles effort against it.
  assert_eq(m11.products_authoring.assist.selected_model, "")
  assert_false(m11.products_authoring.assist.custom_model)
  assert_eq(m11.products_authoring.assist.efforts(), [Low])
  assert_eq(m11.products_authoring.assist.selected_effort, None)

  // F9: Global Escape dismisses Assist composing panel and restores focus to toggle.
  assert_true(
    m11.shortcut_msg(DismissOverlay) is Some(FormAssistAction(CloseAssistPanel)),
  )
  let (closed, close_fx) = step(m11, FormAssistAction(CloseAssistPanel))
  assert_false(closed.products_authoring.assist.is_open())
  assert_true(close_fx.contains(FocusElementId(studio_assist_toggle_id)))
  // Higher-priority surface (Agent drawer) wins over Assist panel (one dismissal per keypress).
  let m_with_drawer = { ..m11, agents: { ..m11.agents, open: true, }, }
  assert_true(
    m_with_drawer.shortcut_msg(DismissOverlay) is Some(AgentDrawerClosed),
  )

  // F8: Form with all supported fields populated and zero opt-in replacements
  // disables submission in both can_submit and SubmitAssistForm (emits zero RPCs).
  let full_draft : ProductStudioDraft = {
    ..m11.products_authoring.draft.unwrap(),
    title: "Billing",
    description: "Invoicing service",
    owner: "payments-team",
    version: "1.0.0",
    versioning_strategy_text: "semver",
    lifecycle_text: "active",
    tags_text: "billing",
    repositories_text: "github.com/acme/billing",
    charter_mode: Inline,
    charter_preamble: "Handles invoicing.",
    charter_why: "Accurate billing.",
    charter_who: "Finance.",
    charter_not: "No tax filing.",
    attributes: [],
  }
  let m_full = {
    ..m11,
    products_authoring: { ..m11.products_authoring, draft: Some(full_draft), },
  }
  assert_false(m_full.products_authoring.assist.can_submit(m_full, full_draft))
  let (m_full_after, full_fx) = step(m_full, FormAssistAction(SubmitAssistForm))
  assert_eq(full_fx.length(), 0)
  assert_eq(m_full_after.products_authoring.assist.phase, AssistComposing)

  // F8: Two consecutive SubmitAssistForm dispatches emit ONLY ONE StartAgentSession,
  // and Provider default submits `model: None`!
  let (started1, fx1) = step(m11, FormAssistAction(SubmitAssistForm))
  let start_reqs1 = fx1.filter_map(e => {
    match e {
      Call(StartAgentSession(_, req)) => Some(req)
      _ => None
    }
  })
  assert_eq(start_reqs1.length(), 1)
  assert_eq(start_reqs1[0].model, None)
  // Escape while AssistStarting MUST NOT dismiss the active turn (F9).
  assert_false(
    started1.shortcut_msg(DismissOverlay)
    is Some(FormAssistAction(CloseAssistPanel)),
  )
  let (started2, fx2) = step(started1, FormAssistAction(SubmitAssistForm))
  assert_eq(started2, started1)
  assert_eq(fx2.length(), 0)
}
