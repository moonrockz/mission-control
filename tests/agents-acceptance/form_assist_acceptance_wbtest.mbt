// Instrumented CTX-1 workspace evidence collection acceptance tests (task 2.1):
// exercises every source class, physical containment boundaries, forbidden
// paths, missing/unreadable sources, mid-collection cancellation, and the
// 128-candidate / 16 KiB excerpt / 512 KiB aggregate read limits across all
// four MoonBit targets.

///|
fn fa_acc_folder(raw : String) -> @server_core.FolderPath {
  @server_core.FolderPath(raw, @server_core.Linux) catch {
    _ => panic()
  }
}

///|
fn fa_acc_ws_ref(slug : String) -> @app.WorkspaceRef {
  let pid = @app.ProjectId("urn:mc:proj:\{slug}") catch { _ => panic() }
  let wid = @app.WorkspaceId("urn:mc:ws:\{slug}") catch { _ => panic() }
  { project: pid, workspace: wid, }
}

///|
fn fa_acc_eligibility() -> @server_core.ComputedFormEligibility {
  let ws = fa_acc_ws_ref("ctx")
  let draft : @app.CreateProductDraft = {
    kind: Product,
    bundle_dir: "kb",
    document_path: "/products/billing/product.md",
    bootstrap_bundle: false,
    title: "Billing Service",
    description: None,
    component_kind: None,
    version: None,
    versioning_strategy: Some(SemVer),
    lifecycle: Some(Active),
    owner: None,
    suite: Some({
      title: "Commerce Suite",
      bundle_label: "kb",
      document_path: "/suites/commerce/suite.md",
    }),
    member_products: [],
    parent_product: None,
    repositories: [],
    tags: ["billing"],
    charter: None,
    requirements: [],
    connections: [],
    depends_on: [],
    attributes: [],
  }
  let target : @app.ProductFormTarget = {
    version: @app.product_form_target_version,
    workspace: ws,
    form_id: "create-billing",
    revision: 1L,
    mode: CreateForm(draft~, placement={
      bundle_preset: Preset(WorkspaceKb),
      bundle_dir: "kb",
      document_path: "/products/billing/product.md",
      bootstrap_bundle: false,
      bundle_dir_touched: true,
      doc_path_touched: false,
      bootstrap_bundle_touched: false,
      parent_doc_path: None,
    }),
    visible: {
      title: "Billing Service",
      description: None,
      owner: None,
      version: None,
      versioning_strategy: Some(SemVer),
      lifecycle: Some(Active),
      component_kind: None,
      tags: ["billing"],
      repositories: [],
      charter: NoCharter,
      attributes: [],
      cleared_fields: [],
    },
    requested_fields: [],
  }
  @server_core.compute_product_form_eligibility(target, stored=None, writable_bundles=[
    "kb",
  ]) catch {
    _ => panic()
  }
}

///|
priv struct InstrumentedEvidenceMachine {
  real_paths : Map[String, @server_core.RealPathAnswer]
  files : Map[String, @server_core.FileText]
  mut real_path_calls : Int32
  mut read_file_calls : Int32
  mut bytes_read : Int32
  read_paths : Array[String]
  cancel_after_reads : Int32?
  mut cancelled : Bool
}

///|
fn[T] run_instrumented_inquiry(
  inquiry : @server_core.FormEvidenceInquiry[T],
  m : InstrumentedEvidenceMachine,
) -> T {
  let mut step = inquiry
  for ;; {
    match step {
      EvidenceDone(v) => return v
      ResolveEvidencePath(path, cont) => {
        m.real_path_calls += 1
        let key = path.to_string()
        let ans = m.real_paths.get(key).unwrap_or(Resolved(path))
        step = cont(ans)
      }
      ReadPrefix(path, limit, cont) => {
        m.read_file_calls += 1
        let key = path.to_string()
        m.read_paths.push(key)
        if m.cancel_after_reads is Some(n) && m.read_file_calls >= n {
          m.cancelled = true
        }
        let ans : @server_core.EvidencePrefix = match m.files.get(key) {
          Some(Found(text)) => {
            let data = @utf8.encode(text)
            let count = @cmp.minimum(data.length(), limit.bytes())
            m.bytes_read += count
            Prefix(data[:count].to_owned(), truncated=count < data.length())
          }
          None | Some(Missing) => Missing
          _ => Unreadable
        }
        step = cont(ans)
      }
    }
  }
}

///|
test "CTX-1 acceptance: collects every source class, enforces physical boundaries, excludes secrets, and omits forbidden paths safely" {
  let ws_root = fa_acc_folder("/repos/commerce")
  let mount_root = fa_acc_folder("/mounts/org-standards")
  let session_store_root = fa_acc_folder("/repos/commerce/session-alias")
  let ws_id = @app.WorkspaceId("urn:mc:ws:ctx") catch { _ => panic() }
  let report : @app.ProductsReport = {
    workspace: ws_id,
    products: [
      {
        kind: Suite,
        title: "Commerce Suite",
        description: "Core commerce domain suite.",
        bundle_label: "kb",
        document_path: "/suites/commerce/suite.md",
        access: ReadWrite,
        document_fingerprint: Some("fnv1a64:0001:10"),
        version: Some("2.0.0"),
        versioning_strategy: Some(SemVer),
        lifecycle: Some(Active),
        owner: Some("commerce-team"),
        repositories: [],
        tags: ["commerce"],
        source_paths: [],
        shared_components: [],
        policy: None,
        suite: None,
        member_products: [],
        attributes: [],
        charter: Missing,
        requirements: [],
        connections: [],
        components: [],
        problem_count: 0,
        declared_type: None,
      },
      {
        kind: Product,
        title: "Checkout",
        description: "Handles carts and payments.",
        bundle_label: "kb",
        document_path: "/products/checkout/product.md",
        access: ReadWrite,
        document_fingerprint: Some("fnv1a64:0002:10"),
        version: Some("1.4.0"),
        versioning_strategy: Some(SemVer),
        lifecycle: Some(Active),
        owner: Some("checkout-team"),
        repositories: [],
        tags: ["commerce"],
        source_paths: [],
        shared_components: [],
        policy: None,
        suite: None,
        member_products: [],
        attributes: [],
        charter: Missing,
        requirements: [],
        connections: [],
        components: [],
        problem_count: 0,
        declared_type: None,
      },
    ],
    standalone_components: [],
    archived_products: [],
    archived_components: [],
    trashed_items: [],
    writable_bundles: ["kb"],
    capabilities: [],
    archived_capabilities: [],
    baseline_policy: None,
    findings: [],
    problems: [],
  }
  let dictionary : @app.WorkspaceDictionary = {
    ambiguities: [],
    workspace: ws_id,
    graphs: [],
    concepts: [
      {
        exact_matches: [],
        different_from: [],
        builtin_ancestor: None,
        iri: "urn:mc:dict:billing",
        kind: Concept,
        source_graph: None,
        graph_id: "urn:mc:dict:local",
        graph_name: "local",
        origin: Local,
        access: ReadWrite,
        pref_label: "Billing",
        definition: "Invoicing and payment settlement.",
        alt_labels: ["invoicing"],
        deprecated: false,
        broader: [],
        narrower: [],
        related: [],
        constraints: [],
        turtle: "",
        jsonld: "",
      },
    ],
    findings: [],
    problems: [],
  }
  let intent : @app.WorkspaceIntent = {
    workspace: ws_id,
    items: [
      {
        id: "chg-1",
        slug: "add-billing-ledger",
        title: "Add Billing Ledger",
        adapter: @app.AdapterId::openspec(),
        stage: "apply",
        status: Active,
        origin_path: "openspec/changes/add-billing-ledger",
        task_progress: { completed: 1, total: 3, },
        packet: {
          documents: [
            {
              review: None,
              step: 1,
              role: Proposal,
              title: "Proposal",
              path: "openspec/changes/add-billing-ledger/proposal.md",
              summary: "Tracks invoices per customer account.",
              source_lines: [],
              requirements: [],
              tasks: [],
            },
          ],
        },
      },
    ],
    specs: [
      {
        review: None,
        step: 1,
        role: Custom("specification"),
        title: "Billing Spec",
        path: "openspec/specs/billing/spec.md",
        summary: "WHEN an invoice settles it SHALL emit a receipt.",
        source_lines: [],
        requirements: [],
        tasks: [],
      },
    ],
    diagnostics: [],
  }
  let machine : InstrumentedEvidenceMachine = {
    real_paths: Map([
      // Valid mount doc stays inside mount_root.
      (
        "/mounts/org-standards/handbook.md",
        Resolved(fa_acc_folder("/mounts/org-standards/handbook.md")),
      ),
      // Symlink in mount escaping outside mount_root -> MUST NOT BE READ!
      (
        "/mounts/org-standards/escape-link.md",
        Resolved(fa_acc_folder("/etc/secret-outside-mount")),
      ),
      // Valid repo README inside ws_root.
      (
        "/repos/commerce/README.md",
        Resolved(fa_acc_folder("/repos/commerce/README.md")),
      ),
      // Symlink in repo escaping to /etc/passwd -> MUST NOT BE READ!
      (
        "/repos/commerce/symlink-escape.md",
        Resolved(fa_acc_folder("/etc/passwd")),
      ),
      // Symlink pointing into excluded session storage root -> MUST NOT BE READ!
      (
        "/repos/commerce/session-link.md",
        Resolved(fa_acc_folder("/repos/commerce/session-alias/history.jsonl")),
      ),
    ]),
    files: Map([
      (
        "/mounts/org-standards/handbook.md",
        Found("Org standards for billing owners and SemVer."),
      ),
      (
        "/mounts/org-standards/escape-link.md",
        Found("TOP SECRET SHOULD NEVER BE READ"),
      ),
      (
        "/repos/commerce/README.md",
        Found("# Commerce Repository\nOwner: @commerce-team"),
      ),
      ("/repos/commerce/symlink-escape.md", Found("root:x:0:0")),
      ("/repos/commerce/session-link.md", Found("private-session-token")),
      ("/repos/commerce/unreadable.md", Failed("permission denied")),
    ]),
    real_path_calls: 0,
    read_file_calls: 0,
    bytes_read: 0,
    read_paths: [],
    cancel_after_reads: None,
    cancelled: false,
  }
  let input : @server_core.FormEvidenceCollectionInput = {
    eligibility: fa_acc_eligibility(),
    workspace_physical_root: ws_root,
    excluded_physical_roots: [session_store_root],
    products_report: Some(report),
    loaded_products: None,
    dictionary: Some(dictionary),
    intent: Some(intent),
    mounts: [
      {
        mount_name: "org-standards",
        physical_root: mount_root,
        rel_paths: ["handbook.md", "escape-link.md", "missing-mount.md"],
      },
    ],
    repo_context_paths: [
      "README.md", "symlink-escape.md", "session-link.md", "unreadable.md", "missing-repo.md",
      ".git/config", ".env", "mission-control.local.toml", "../outside.md",
    ],
    max_candidates: @server_core.max_form_assist_candidates,
    max_excerpt_bytes: @server_core.max_form_assist_excerpt_bytes,
    max_total_read_bytes: @server_core.max_form_assist_total_read_bytes,
  }
  let res = run_instrumented_inquiry(
    @server_core.collect_form_assist_evidence_inquiry(input),
    machine,
  )
  guard res is Ok(collected) else { fail("expected Ok collected evidence") }
  let categories : Array[@server_core.FormEvidenceCategory] = collected.candidates
    .iter()
    .map(c => c.category)
    .collect()
  // Pack into final packet to confirm forbidden paths never leak into omissions or packet body.
  let packet = @server_core.pack_form_assist_context(
    input.eligibility,
    user_prompt="Suggest description and owner.",
    candidates=collected.candidates,
    collector_omissions=collected.omissions,
  )
  @expect.expect_all(s => {
    // Source classes represented: ProductLink, ProductCatalog, Dictionary, OpenSpec, Mount, Repository.
    s.expect(categories.contains(ProductLink)).to_be_true()
    s.expect(categories.contains(ProductCatalog)).to_be_true()
    s.expect(categories.contains(Dictionary)).to_be_true()
    s.expect(categories.contains(OpenSpec)).to_be_true()
    s.expect(categories.contains(Mount)).to_be_true()
    s.expect(categories.contains(Repository)).to_be_true()
    // Escape symlinks, session store link, .git/config, .env, mission-control.local.toml, and ../outside.md were NEVER read!
    s
    .expect(machine.read_paths.contains("/mounts/org-standards/escape-link.md"))
    .to_be_false()
    s
    .expect(machine.read_paths.contains("/repos/commerce/symlink-escape.md"))
    .to_be_false()
    s
    .expect(machine.read_paths.contains("/repos/commerce/session-link.md"))
    .to_be_false()
    s
    .expect(machine.read_paths.contains("/repos/commerce/.git/config"))
    .to_be_false()
    s.expect(machine.read_paths.contains("/repos/commerce/.env")).to_be_false()
    // Forbidden host target paths never leak into packet or omissions.
    s.expect(packet.prompt_body.contains("/etc/passwd")).to_be_false()
    s.expect(packet.prompt_body.contains("secret-outside-mount")).to_be_false()
    s.expect(packet.prompt_body.contains("session-alias")).to_be_false()
    s.expect(machine.real_path_calls > 0).to_be_true()
    s.expect(packet.omissions.is_empty()).to_be_false()
  })
}

///|
test "CTX-1 acceptance: enforces 128-candidate, 16 KiB excerpt, 512 KiB aggregate read limits, and mid-collection cancellation" {
  let ws_root = fa_acc_folder("/repos/big")
  // Build 150 repo paths (exceeds 128 candidate cap) and verify reads stop at 128.
  let many_paths : Array[String] = []
  let files : Map[String, @server_core.FileText] = Map([])
  for i in 0..<150 {
    let rel = "doc-\{i}.md"
    many_paths.push(rel)
    files["/repos/big/\{rel}"] = Found("Short content for doc \{i}.")
  }
  let m_cand : InstrumentedEvidenceMachine = {
    real_paths: Map([]),
    files,
    real_path_calls: 0,
    read_file_calls: 0,
    bytes_read: 0,
    read_paths: [],
    cancel_after_reads: None,
    cancelled: false,
  }
  let cand_input : @server_core.FormEvidenceCollectionInput = {
    eligibility: fa_acc_eligibility(),
    workspace_physical_root: ws_root,
    excluded_physical_roots: [],
    products_report: None,
    loaded_products: None,
    dictionary: None,
    intent: None,
    mounts: [],
    repo_context_paths: ReadOnlyArray::from_array(many_paths),
    max_candidates: @server_core.max_form_assist_candidates,
    max_excerpt_bytes: @server_core.max_form_assist_excerpt_bytes,
    max_total_read_bytes: @server_core.max_form_assist_total_read_bytes,
  }
  let cand_res = run_instrumented_inquiry(
    @server_core.collect_form_assist_evidence_inquiry(cand_input),
    m_cand,
  )
  guard cand_res is Ok(cand_out) else {
    fail("expected Ok for candidate limit")
  }
  // Aggregate 512 KiB read limit + 16 KiB per-excerpt limit:
  // 40 files each 20 KiB -> each truncated to 16 KiB, and after 32 files (32 * 16 KiB = 512 KiB)
  // the remaining 8 files MUST NOT BE READ!
  let big_paths : Array[String] = []
  let big_files : Map[String, @server_core.FileText] = Map([])
  let chunk_20k = "abcdefghij".repeat(2048) // 20,480 bytes
  for i in 0..<40 {
    let rel = "large-\{i}.md"
    big_paths.push(rel)
    big_files["/repos/big/\{rel}"] = Found(chunk_20k)
  }
  let m_bytes : InstrumentedEvidenceMachine = {
    real_paths: Map([]),
    files: big_files,
    real_path_calls: 0,
    read_file_calls: 0,
    bytes_read: 0,
    read_paths: [],
    cancel_after_reads: None,
    cancelled: false,
  }
  let bytes_res = run_instrumented_inquiry(
    @server_core.collect_form_assist_evidence_inquiry({
      ..cand_input,
      repo_context_paths: ReadOnlyArray::from_array(big_paths),
    }),
    m_bytes,
  )
  guard bytes_res is Ok(bytes_out) else { fail("expected Ok for byte limit") }
  // Split a four-byte character at the aggregate boundary. Count the raw
  // bytes, even though the incomplete character cannot be displayed.
  let partial = {
    ..m_bytes,
    read_file_calls: 0,
    bytes_read: 0,
    read_paths: [],
    files: Map([
      ("/repos/big/a.md", Found("abc")),
      ("/repos/big/b.md", Found("z🌍tail")),
      ("/repos/big/c.md", Found("extra")),
    ]),
  }
  let limited = run_instrumented_inquiry(
    @server_core.collect_form_assist_evidence_inquiry({
      ..cand_input,
      repo_context_paths: ["a.md", "b.md", "c.md"],
      max_excerpt_bytes: 5,
      max_total_read_bytes: 7,
    }),
    partial,
  )
  guard limited is Ok(prefixes) else { fail("expected partial prefix") }
  assert_eq(partial.bytes_read, 7)
  assert_eq(partial.read_file_calls, 2)
  assert_eq(prefixes.total_read_bytes, 7)
  assert_eq(prefixes.candidates[1].excerpt, "z")
  assert_true(prefixes.candidates[1].excerpt_truncated)
  // Cancellation stops pending work immediately after 2 reads.
  let m_cancel : InstrumentedEvidenceMachine = {
    real_paths: Map([]),
    files,
    real_path_calls: 0,
    read_file_calls: 0,
    bytes_read: 0,
    read_paths: [],
    cancel_after_reads: Some(2),
    cancelled: false,
  }
  let cancel_res = run_instrumented_inquiry(
    @server_core.collect_form_assist_evidence_inquiry(cand_input, is_cancelled=() => {
      m_cancel.cancelled
    }),
    m_cancel,
  )
  @expect.expect_all(s => {
    // Hard 128-candidate limit stopped file reads at 128.
    s.expect(cand_out.inspected_candidates).to_equal(128)
    s.expect(m_cand.read_file_calls).to_equal(128)
    // Hard 16 KiB excerpt + 512 KiB aggregate read limit stopped file reads at 32.
    s.expect(bytes_out.files_read).to_equal(32)
    s.expect(m_bytes.read_file_calls).to_equal(32)
    s.expect(m_bytes.bytes_read).to_equal(524_288)
    s.expect(bytes_out.total_read_bytes).to_equal(m_bytes.bytes_read)
    s
    .expect(
      bytes_out.total_read_bytes <=
      @server_core.max_form_assist_total_read_bytes,
    )
    .to_be_true()
    s.expect(bytes_out.candidates[0].excerpt_truncated).to_be_true()
    s.expect(bytes_out.candidates[0].excerpt.length() <= 16_384).to_be_true()
    // Cancellation stopped after exactly 2 reads and returned Err(Cancelled).
    s.expect(cancel_res).to_equal(Err(Cancelled))
    s.expect(m_cancel.read_file_calls).to_equal(2)
  })
}

///|
test "task 2.4 doc fixture: truncated mount attribution matches documented JSON example" {
  let ws_root = fa_acc_folder("/repos/docs-fixture")
  let mount_root = fa_acc_folder("/mounts/org-standards")
  let big_handbook = "Organization product standards for billing and SemVer. ".repeat(
    120,
  )
  let m : InstrumentedEvidenceMachine = {
    real_paths: Map([
      (
        "/mounts/org-standards/handbook.md",
        Resolved(fa_acc_folder("/mounts/org-standards/handbook.md")),
      ),
    ]),
    files: Map([("/mounts/org-standards/handbook.md", Found(big_handbook))]),
    real_path_calls: 0,
    read_file_calls: 0,
    bytes_read: 0,
    read_paths: [],
    cancel_after_reads: None,
    cancelled: false,
  }
  let elig = fa_acc_eligibility()
  let collected = match
    run_instrumented_inquiry(
      @server_core.collect_form_assist_evidence_inquiry({
        eligibility: elig,
        workspace_physical_root: ws_root,
        excluded_physical_roots: [],
        products_report: None,
        loaded_products: None,
        dictionary: None,
        intent: None,
        mounts: [
          {
            mount_name: "org-standards",
            physical_root: mount_root,
            rel_paths: ["handbook.md"],
          },
        ],
        repo_context_paths: ["README.md"],
        max_candidates: @server_core.max_form_assist_candidates,
        max_excerpt_bytes: @server_core.max_form_assist_excerpt_bytes,
        max_total_read_bytes: @server_core.max_form_assist_total_read_bytes,
      }),
      m,
    ) {
    Ok(c) => c
    Err(_) => fail("expected Ok collected")
  }
  let packet = @server_core.pack_form_assist_context(
    elig,
    user_prompt="Suggest description and owner.",
    candidates=collected.candidates,
    collector_omissions=collected.omissions,
    budget_bytes=2600,
  )
  let expected_source : @app.ProductFormEvidenceSource = {
    id: "src-1",
    label: "Mount org-standards: handbook.md",
    category: "mount",
    excerpt_truncated: true,
  }
  let expected_omission : @app.ProductFormOmission = {
    category: "mount",
    omitted_count: 1,
    reason: "truncated to context budget",
  }
  @expect.expect_all(s => {
    s.expect(packet.sources).to_equal([expected_source])
    s.expect(packet.omissions).to_equal([expected_omission])
  })
}

///|
test "task 3.1 TURN-1: canonical request digest, replay binding, legacy codec compatibility, and single-turn decider enforcement" {
  let elig = fa_acc_eligibility()
  let form_rev1 = elig.target
  let form_rev2 : @app.ProductFormTarget = { ..form_rev1, revision: 2L, }
  let form_req_owner : @app.ProductFormTarget = {
    ..form_rev1,
    requested_fields: [Owner],
  }
  let d1 = @server_core.canonical_form_assist_request_digest(
    workspace_id="urn:mc:ws:ctx",
    prompt="Suggest description.",
    provider_id=Some("claude"),
    model=None,
    effort=None,
    mutation_policy=Some(ReadOnly),
    form=form_rev1,
  )
  let d1_same = @server_core.canonical_form_assist_request_digest(
    workspace_id="urn:mc:ws:ctx",
    prompt="Suggest description.",
    provider_id=Some("claude"),
    model=None,
    effort=None,
    mutation_policy=Some(ReadOnly),
    form=form_rev1,
  )
  let d_rev2 = @server_core.canonical_form_assist_request_digest(
    workspace_id="urn:mc:ws:ctx",
    prompt="Suggest description.",
    provider_id=Some("claude"),
    model=None,
    effort=None,
    mutation_policy=Some(ReadOnly),
    form=form_rev2,
  )
  let d_owner = @server_core.canonical_form_assist_request_digest(
    workspace_id="urn:mc:ws:ctx",
    prompt="Suggest description.",
    provider_id=Some("claude"),
    model=None,
    effort=None,
    mutation_policy=Some(ReadOnly),
    form=form_req_owner,
  )
  // Replay decisions:
  let r_match = @server_core.evaluate_start_request_replay(
    existing_action_id="assist-form",
    existing_digest=Some(d1),
    incoming_action_id="assist-form",
    incoming_digest=Some(d1_same),
  )
  let r_diff_rev = @server_core.evaluate_start_request_replay(
    existing_action_id="assist-form",
    existing_digest=Some(d1),
    incoming_action_id="assist-form",
    incoming_digest=Some(d_rev2),
  )
  let r_cross_action = @server_core.evaluate_start_request_replay(
    existing_action_id="general",
    existing_digest=None,
    incoming_action_id="assist-form",
    incoming_digest=Some(d1),
  )
  // Codec backward compatibility: non-assist SessionStarted omits start_request_digest;
  // older JSON lacking start_request_digest decodes cleanly.
  let codec = @agents_core.session_event_codec()
  let sid = @agents_core.SessionId("sess-legacy-1") catch { _ => panic() }
  let legacy_ev = @agents_core.SessionStarted(
    session_id=sid,
    provider_id=@agents_core.ProviderId::claude(),
    mutation_policy=ReadOnly,
    action_id=@agents_core.ActionId::general(),
    target=@agents_core.Workspace(workspace_id="urn:mc:ws:ctx"),
    target_label=None,
    client_request_id=None,
    start_request_digest=None,
  )
  let encoded_legacy = codec.encode(legacy_ev)
  let legacy_has_digest_key = match encoded_legacy.payload() {
    Json(j) => j.stringify().contains("start_request_digest")
    _ => false
  }
  let decoded_legacy = codec.decode(
    encoded_legacy.event_type(),
    encoded_legacy.payload(),
  )
  // Decider enforces single-turn AssistForm (rejects follow-up SubmitTurn).
  let decider = @agents_core.agent_session_decider()
  let caps = @agents_core.CapabilitySet(
    stream_granularity=TokenDeltas,
    can_resume=true,
    structured_output=true,
    allowed_mutations=[ReadOnly],
    transport=LocalCli,
  )
  let aid = @agents_core.ActionId("assist-form") catch { _ => panic() }
  let req_id = @agents_core.ClientRequestId("req-fa-1") catch { _ => panic() }
  let owner = @agents_core.TurnOwner(instance_id="inst-1", run_nonce="n-1") catch {
    _ => panic()
  }
  let mut st = decider.initial()
  let evs1 = match
    decider.decide(
      StartSession(
        session_id=sid,
        provider_id=@agents_core.ProviderId::claude(),
        capabilities=caps,
        policy_ceiling=ReadOnly,
        mutation_policy=ReadOnly,
        action_id=aid,
        target=Workspace(workspace_id="urn:mc:ws:ctx"),
        target_label=None,
        client_request_id=Some(req_id),
        start_request_digest=Some(d1),
      ),
      st,
    ) {
    Ok(e) => e
    Err(_) => fail("expected StartSession Ok")
  }
  for e in evs1 {
    st = decider.evolve(st, e)
  }
  // Mismatched digest replay in decider is rejected!
  let decider_mismatch = decider.decide(
    StartSession(
      session_id=sid,
      provider_id=@agents_core.ProviderId::claude(),
      capabilities=caps,
      policy_ceiling=ReadOnly,
      mutation_policy=ReadOnly,
      action_id=aid,
      target=Workspace(workspace_id="urn:mc:ws:ctx"),
      target_label=None,
      client_request_id=Some(req_id),
      start_request_digest=Some(d_rev2),
    ),
    st,
  )
  let t1 = @agents_core.TurnId("turn-1") catch { _ => panic() }
  let t2 = @agents_core.TurnId("turn-2") catch { _ => panic() }
  let evs2 = match
    decider.decide(
      SubmitTurn(
        turn_id=t1,
        prompt=@agents_core.PromptText("Suggest description.") catch {
          _ => panic()
        },
        owner~,
        client_request_id=Some(req_id),
      ),
      st,
    ) {
    Ok(e) => e
    Err(_) => fail("expected SubmitTurn turn-1 Ok")
  }
  for e in evs2 {
    st = decider.evolve(st, e)
  }
  let evs3 = match
    decider.decide(
      CompleteTurn(
        turn_id=t1,
        answer="done",
        structured_output=None,
        usage=None,
      ),
      st,
    ) {
    Ok(e) => e
    Err(_) => fail("expected CompleteTurn Ok")
  }
  for e in evs3 {
    st = decider.evolve(st, e)
  }
  let follow_up_res = decider.decide(
    SubmitTurn(
      turn_id=t2,
      prompt=@agents_core.PromptText("Second turn") catch { _ => panic() },
      owner~,
      client_request_id=None,
    ),
    st,
  )
  @expect.expect_all(s => {
    s.expect(d1).to_equal(d1_same)
    s.expect(d1 != d_rev2).to_be_true()
    s.expect(d1 != d_owner).to_be_true()
    s.expect(r_match).to_equal(ReuseExisting)
    s.expect(r_diff_rev is RejectMismatch(_)).to_be_true()
    s.expect(r_cross_action is RejectMismatch(_)).to_be_true()
    s.expect(legacy_has_digest_key).to_be_false()
    s.expect(decoded_legacy).to_equal(legacy_ev)
    s.expect(decider_mismatch).to_equal(Err(StartRequestDigestMismatch))
    s
    .expect(follow_up_res)
    .to_equal(Err(SingleTurnActionDisallowsFollowUp(action_id=aid)))
  })
}

///|
test "task 3.2 P1 gate: private path safety verifier rejects checkout, .git, mounts, aliases, and uncertain containment" {
  let ws = fa_acc_folder("/real/repos/app")
  let git_dir = fa_acc_folder("/real/repos/app/.git")
  let mount_dir = fa_acc_folder("/real/mounts/org")
  let protected_roots : ReadOnlyArray[@server_core.FolderPath] = [
    ws, git_dir, mount_dir,
  ]
  // Inside checkout -> refused
  let in_ws = @server_core.verify_private_path_outside_protected_roots(
    candidate=fa_acc_folder("/real/repos/app/tmp"),
    resolved_nearest_parent=Some(ws),
    missing_suffix=["tmp"],
    protected_roots~,
  )
  // Symlink alias resolving inside mount -> refused
  let alias_mount = @server_core.verify_private_path_outside_protected_roots(
    candidate=fa_acc_folder("/tmp/alias/scratch"),
    resolved_nearest_parent=Some(mount_dir),
    missing_suffix=["scratch"],
    protected_roots~,
  )
  // Uncertain containment (no resolvable parent) -> fail closed
  let uncertain = @server_core.verify_private_path_outside_protected_roots(
    candidate=fa_acc_folder("/unknown/dir"),
    resolved_nearest_parent=None,
    protected_roots~,
  )
  // Safe external private dir -> allowed
  let safe_ext = @server_core.verify_private_path_outside_protected_roots(
    candidate=fa_acc_folder("/var/lib/mc/assist-scratch/tmp"),
    resolved_nearest_parent=Some(fa_acc_folder("/var/lib/mc")),
    missing_suffix=["assist-scratch", "tmp"],
    protected_roots~,
  )
  @expect.expect_all(s => {
    s.expect(in_ws is Err(OverlapsProtectedRoot(..))).to_be_true()
    s.expect(alias_mount is Err(OverlapsProtectedRoot(..))).to_be_true()
    s.expect(uncertain is Err(UncertainContainment(..))).to_be_true()
    s
    .expect(safe_ext)
    .to_equal(Ok(fa_acc_folder("/var/lib/mc/assist-scratch/tmp")))
  })
}

///|
test "task 3.3 P1 gate: private form input stays strictly on stdin across Claude/Codex and strict bridge rejects bare/malformed/dual-channel answers" {
  let secret_draft_marker = "CONFIDENTIAL_DRAFT_TITLE_98765"
  let secret_custom_key = "x-secret-key-42"
  let secret_evidence = "PRIVATE_EVIDENCE_EXCERPT_XYZ"
  let prompt_body = "Title: \{secret_draft_marker}\nKey: \{secret_custom_key}\nEvidence: \{secret_evidence}"
  let ctx = @agents_core.ContextPacket(
    action_id=@agents_core.ActionId("assist-form") catch { _ => panic() },
    target=Workspace(workspace_id="urn:mc:ws:ctx"),
    prompt=@agents_core.PromptText(prompt_body) catch { _ => panic() },
    system_context=@server_core.assist_form_static_system_context,
    output_schema=Some(@server_core.assist_form_static_answer_schema()),
  )
  let req = @agents_core.TurnRequest(
    turn_id=@agents_core.TurnId("turn-1") catch { _ => panic() },
    context=ctx,
    mutation_policy=ReadOnly,
    working_dir=@agents_core.WorkingDir("/repos/app") catch { _ => panic() },
    stdin_prompt=true,
  )
  let claude_args = @claude.build_args(req) catch { _ => panic() }
  let codex_args = @codex.build_args(
    req,
    output_schema_path=Some(
      @agents_core.WorkingDir("/var/lib/mc/schema.json") catch {
        _ => panic()
      },
    ),
  ) catch {
    _ => panic()
  }
  let claude_argv_joined = claude_args.iter().collect().join(" ")
  let codex_argv_joined = codex_args.iter().collect().join(" ")
  let schema_str = @server_core.assist_form_static_answer_schema().stringify()
  // Strict 4-field bridge pre-check tests:
  let valid_final = @server_core.decode_strict_assist_form_bridge_turn(
    structured_output=None,
    answer_text="{\"kind\":\"final\",\"calls\":[],\"final_answer\":null,\"final_structured_json\":\"{\\\"suggestions\\\":[{\\\"field\\\":\\\"Description\\\",\\\"value\\\":{\\\"TextValue\\\":\\\"Billing service.\\\"},\\\"rationale\\\":\\\"From README\\\",\\\"source_ids\\\":[\\\"src-1\\\"]}],\\\"note\\\":null}\"}",
  )
  let valid_calls = @server_core.decode_strict_assist_form_bridge_turn(
    structured_output=None,
    answer_text="{\"kind\":\"tool_calls\",\"calls\":[{\"tool\":\"list_products\",\"arguments_json\":\"{}\"}],\"final_answer\":null,\"final_structured_json\":null}",
  )
  // Bare form JSON (no 4-field bridge wrapper) MUST FAIL!
  let bare_form = @server_core.decode_strict_assist_form_bridge_turn(
    structured_output=None,
    answer_text="{\"suggestions\":[{\"field\":\"Description\",\"value\":{\"TextValue\":\"Billing.\"},\"rationale\":\"r\",\"source_ids\":[]}],\"note\":null}",
  )
  // Dual-channel (both final_answer and final_structured_json non-null) MUST FAIL!
  let dual_channel = @server_core.decode_strict_assist_form_bridge_turn(
    structured_output=None,
    answer_text="{\"kind\":\"final\",\"calls\":[],\"final_answer\":\"Here you go\",\"final_structured_json\":\"{\\\"suggestions\\\":[],\\\"note\\\":null}\"}",
  )
  // Extra 5th field MUST FAIL!
  let extra_field = @server_core.decode_strict_assist_form_bridge_turn(
    structured_output=None,
    answer_text="{\"kind\":\"final\",\"calls\":[],\"final_answer\":null,\"final_structured_json\":\"{\\\"suggestions\\\":[],\\\"note\\\":null}\",\"extra\":true}",
  )
  // Oversized (> 32 KiB) inner answer MUST FAIL!
  let huge = "a".repeat(33_000)
  let oversized = @server_core.decode_strict_assist_form_bridge_turn(
    structured_output=None,
    answer_text="{\"kind\":\"final\",\"calls\":[],\"final_answer\":null,\"final_structured_json\":\"{\\\"suggestions\\\":[{\\\"field\\\":\\\"Description\\\",\\\"value\\\":{\\\"TextValue\\\":\\\"\{huge}\\\"},\\\"rationale\\\":\\\"r\\\",\\\"source_ids\\\":[]}],\\\"note\\\":null}\"}",
  )
  // Attached mode refuses missing structured output on structured provider & refuses prose snippets.
  let attached_missing = @server_core.decode_attached_assist_form_answer(
    structured_output=None,
    final_text="{\"suggestions\":[],\"note\":null}",
    text_only_provider=false,
  )
  let attached_snippet = @server_core.decode_attached_assist_form_answer(
    structured_output=None,
    final_text="Sure! Here is JSON: {\"suggestions\":[],\"note\":null}",
    text_only_provider=true,
  )
  @expect.expect_all(s => {
    // Private form data NEVER appears in Claude argv, Codex argv, or static JSON schema!
    s.expect(claude_argv_joined.contains(secret_draft_marker)).to_be_false()
    s.expect(claude_argv_joined.contains(secret_custom_key)).to_be_false()
    s.expect(claude_argv_joined.contains(secret_evidence)).to_be_false()
    s.expect(codex_argv_joined.contains(secret_draft_marker)).to_be_false()
    s.expect(codex_argv_joined.contains(secret_custom_key)).to_be_false()
    s.expect(codex_argv_joined.contains(secret_evidence)).to_be_false()
    s.expect(codex_args.contains("-")).to_be_true()
    s.expect(schema_str.contains(secret_draft_marker)).to_be_false()
    s.expect(schema_str.contains(secret_custom_key)).to_be_false()
    // Strict bridge pre-check verdicts:
    s.expect(valid_final is Ok(BridgeFinalAnswer(_))).to_be_true()
    s.expect(valid_calls is Ok(BridgeToolCalls(_))).to_be_true()
    s.expect(bare_form is Err(_)).to_be_true()
    s.expect(dual_channel is Err(_)).to_be_true()
    s.expect(extra_field is Err(_)).to_be_true()
    s.expect(oversized is Err(_)).to_be_true()
    s.expect(attached_missing is Err(_)).to_be_true()
    s.expect(attached_snippet is Err(_)).to_be_true()
  })
}

///|
test "CTX-1 regression: in-root symlink to .env is excluded and >128 dictionary concepts cannot starve OpenSpec, Mount, or Repository evidence" {
  let ws_root = fa_acc_folder("/repos/big-fair")
  let mount_root = fa_acc_folder("/mounts/org-fair")
  // Build 140 dictionary concepts (> 128 cap) alongside 1 OpenSpec spec, 1 Mount doc,
  // 1 valid README.md, and 1 in-workspace symlink `CODEOWNERS -> .env`!
  let ws_id = @app.WorkspaceId("urn:mc:ws:fair") catch { _ => panic() }
  let concepts : Array[@app.WireDictionaryConcept] = []
  for i in 0..<140 {
    concepts.push({
      exact_matches: [],
      different_from: [],
      builtin_ancestor: None,
      iri: "urn:mc:term:t-\{i}",
      kind: Concept,
      source_graph: None,
      graph_id: "urn:mc:dict:project",
      graph_name: "project",
      origin: Local,
      access: ReadWrite,
      pref_label: "Term \{i}",
      definition: "Definition for term \{i}.",
      alt_labels: [],
      deprecated: false,
      broader: [],
      narrower: [],
      related: [],
      constraints: [],
      turtle: "",
      jsonld: "",
    })
  }
  let dict : @app.WorkspaceDictionary = {
    ambiguities: [],
    workspace: ws_id,
    graphs: [],
    concepts: ReadOnlyArray::from_array(concepts),
    findings: [],
    problems: [],
  }
  let intent : @app.WorkspaceIntent = {
    workspace: ws_id,
    items: [],
    specs: [
      {
        review: None,
        step: 1,
        role: Custom("specification"),
        title: "Checkout Specification",
        path: "openspec/specs/billing/checkout/spec.md",
        summary: "Checkout handles deterministic payments.",
        source_lines: [],
        requirements: [],
        tasks: [],
      },
    ],
    diagnostics: [],
  }
  let machine : InstrumentedEvidenceMachine = {
    real_paths: Map([
      // In-workspace symlink pointing to `.env` inside ws_root MUST be blocked!
      (
        "/repos/big-fair/CODEOWNERS",
        Resolved(fa_acc_folder("/repos/big-fair/.env")),
      ),
    ]),
    files: Map([
      (
        "/repos/big-fair/README.md",
        Found("# Fair Repo\n\nDeterministic payments."),
      ),
      ("/repos/big-fair/.env", Found("SECRET_API_KEY=do-not-exfiltrate")),
      ("/mounts/org-fair/guide.md", Found("# Org Guide\n\nUse SemVer.")),
    ]),
    real_path_calls: 0,
    read_file_calls: 0,
    bytes_read: 0,
    read_paths: [],
    cancel_after_reads: None,
    cancelled: false,
  }
  let input : @server_core.FormEvidenceCollectionInput = {
    eligibility: fa_acc_eligibility(),
    workspace_physical_root: ws_root,
    excluded_physical_roots: [],
    products_report: None,
    loaded_products: None,
    dictionary: Some(dict),
    intent: Some(intent),
    mounts: [
      {
        mount_name: "org-fair",
        physical_root: mount_root,
        rel_paths: ["guide.md"],
      },
    ],
    repo_context_paths: ["README.md", "CODEOWNERS"],
    max_candidates: @server_core.max_form_assist_candidates,
    max_excerpt_bytes: @server_core.max_form_assist_excerpt_bytes,
    max_total_read_bytes: @server_core.max_form_assist_total_read_bytes,
  }
  let res = run_instrumented_inquiry(
    @server_core.collect_form_assist_evidence_inquiry(input),
    machine,
  )
  guard res is Ok(out) else { fail("expected Ok from fair collection") }
  let cats = out.candidates.map(c => c.category)
  @expect.expect_all(s => {
    s
    .expect(out.inspected_candidates <= @server_core.max_form_assist_candidates)
    .to_be_true()
    s
    .expect(
      out.total_read_bytes <= @server_core.max_form_assist_total_read_bytes,
    )
    .to_be_true()
    // Per-category quotas guarantee OpenSpec, Mount, and Repository are ALL present!
    s.expect(cats.contains(Dictionary)).to_be_true()
    s.expect(cats.contains(OpenSpec)).to_be_true()
    s.expect(cats.contains(Mount)).to_be_true()
    s.expect(cats.contains(Repository)).to_be_true()
    // Symlinked `.env` was NEVER read and its secret NEVER entered candidates!
    s.expect(machine.read_paths.contains("/repos/big-fair/.env")).to_be_false()
    s
    .expect(machine.read_paths.contains("/repos/big-fair/CODEOWNERS"))
    .to_be_false()
    s
    .expect(
      out.candidates.iter().any(c => c.excerpt.contains("SECRET_API_KEY")),
    )
    .to_be_false()
    s
    .expect(
      out.omissions.iter().any(o => o.reason == "excluded by physical boundary"),
    )
    .to_be_true()
  })
}
