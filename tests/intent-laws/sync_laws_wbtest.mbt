// Property-based laws for intent synchronization domain types in
// `moonrockz/intent` across all four targets (`wasm`, `wasm-gc`, `js`,
// `native`).

///|
let prose_pool : ReadOnlyArray[String] = [
  "Alert operators when spend crosses the monthly budget.", "Support removing obsolete bookmarks from the main list.",
  "Keep workspace paths confined under canonical roots.", "Require explicit review before reconciling drifted prose.",
  "Preserve comments and custom extension metadata.", "Track delivery progress without counting fenced examples.",
]

///|
let owner_pool : ReadOnlyArray[String] = [
  "billing-core", "platform-ops", "bookmarks-ui", "workflow-engine", "security-team",
]

///|
fn make_product_doc_text(
  id : String,
  status : String,
  owner : String,
  comment : String,
  purpose : String,
  scope : String,
  crlf : Bool,
) -> String {
  let eol = if crlf { "\r\n" } else { "\n" }
  [
    "---",
    "# \{comment}",
    "type: Product Intent",
    "id: \{id}",
    "status: \{status}",
    "x-owner-team: \{owner}",
    "---",
    "# \{id}",
    "",
    "## Purpose",
    purpose,
    "",
    "## Scope",
    "- \{scope}",
    "",
  ].join(eol)
}

///|
fn make_sample_link(
  product_urn : String,
  intent_id : String,
  product_path : String,
  framework : @intent.AdapterId,
  target_workspace : String,
  origin_path : String,
  product_fp : @intent.SemanticFingerprint,
  framework_fp : @intent.SemanticFingerprint,
) -> @intent.SyncLink raise {
  @intent.SyncLink(
    product_urn=@intent.ProductUrn(product_urn),
    intent_id=@intent.IntentKey(intent_id),
    product_path=@intent.DocumentPath(product_path),
    framework~,
    target_workspace=@intent.WorkspaceKey(target_workspace),
    origin_path=@intent.DocumentPath(origin_path),
    product_fingerprint=product_fp,
    framework_fingerprint=framework_fp,
  )
}

///|
test "law: CRLF/LF and x-intent-sync edits keep SemanticFingerprint equal while changing ExactByteDigest" {
  @expect.for_all(
    (input : PairInput) => {
      let id = slug_pool[pick(input.a, slug_pool.length())]
      let owner = owner_pool[pick(input.b, owner_pool.length())]
      let prose = prose_pool[pick(input.c, prose_pool.length())]
      let lf_doc = make_product_doc_text(
        id,
        "Ready",
        owner,
        "Comment \{id}",
        prose,
        prose,
        false,
      )
      let crlf_doc = make_product_doc_text(
        id,
        "Ready",
        owner,
        "Comment \{id}",
        prose,
        prose,
        true,
      )
      let lf_sfp = @intent.SemanticFingerprint::of_product_document(lf_doc)
      let crlf_sfp = @intent.SemanticFingerprint::of_product_document(crlf_doc)
      let lf_ebd = @intent.ExactByteDigest::of_utf8(lf_doc)
      let crlf_ebd = @intent.ExactByteDigest::of_utf8(crlf_doc)
      let link = make_sample_link(
        "urn:mc:product:billing",
        id,
        "kb/\{id}.md",
        @intent.AdapterId::openspec(),
        "component-a",
        "openspec/changes/\{id}",
        lf_sfp,
        @intent.SemanticFingerprint::of_text("fw-a"),
      )
      let linked_doc = @intent.upsert_intent_sync_frontmatter(lf_doc, link)
      let link2 = link.with_fingerprints(
        product_fingerprint=lf_sfp,
        framework_fingerprint=@intent.SemanticFingerprint::of_text("fw-b"),
      )
      let meta_edited_doc = @intent.upsert_intent_sync_frontmatter(
        linked_doc, link2,
      )
      @expect.expect_all(s => {
        s.expect(lf_sfp).to_equal(crlf_sfp)
        s.expect(lf_ebd != crlf_ebd).to_equal(true)
        s
        .expect(@intent.SemanticFingerprint::of_product_document(linked_doc))
        .to_equal(lf_sfp)
        s
        .expect(
          @intent.SemanticFingerprint::of_product_document(meta_edited_doc),
        )
        .to_equal(lf_sfp)
        s
        .expect(
          @intent.ExactByteDigest::of_utf8(linked_doc) !=
          @intent.ExactByteDigest::of_utf8(meta_edited_doc),
        )
        .to_equal(true)
      })
    },
    count=80U,
    max_size=20U,
    seed=0x1494_0101UL,
  )
}

///|
test "law: strip_intent_sync_frontmatter is idempotent and upsert round-trips comments and x-* keys" {
  @expect.for_all(
    (input : PairInput) => {
      let id = slug_pool[pick(input.a, slug_pool.length())]
      let owner = owner_pool[pick(input.b, owner_pool.length())]
      let prose = prose_pool[pick(input.c, prose_pool.length())]
      let comment = "Keep comment for \{id}"
      let doc = make_product_doc_text(
        id, "Ready", owner, comment, prose, prose, false,
      )
      let fp = @intent.SemanticFingerprint::of_product_document(doc)
      let link = make_sample_link(
        "urn:mc:product:core",
        id,
        "kb/\{id}.md",
        @intent.AdapterId::superpowers(),
        "svc-\{id}",
        "docs/superpowers/specs/2026-12-10-\{id}-design.md",
        fp,
        @intent.SemanticFingerprint::of_text("fw-\{prose}"),
      )
      let upserted = @intent.upsert_intent_sync_frontmatter(doc, link)
      let stripped1 = @intent.strip_intent_sync_frontmatter(upserted)
      let stripped2 = @intent.strip_intent_sync_frontmatter(stripped1)
      let parsed = @intent.parse_intent_sync_frontmatter(
        @intent.DocumentPath("kb/\{id}.md"),
        upserted,
      )
      @expect.expect_all(s => {
        s.expect(stripped1).to_equal(doc)
        s.expect(stripped2).to_equal(stripped1)
        s.expect(upserted.contains("# \{comment}")).to_equal(true)
        s.expect(upserted.contains("x-owner-team: \{owner}")).to_equal(true)
        s.expect(parsed).to_equal(Some(link))
      })
    },
    count=80U,
    max_size=20U,
    seed=0x1494_0102UL,
  )
}

///|
test "law: DraftDigest changes whenever planned output or resolution changes under identical source fingerprints" {
  @expect.for_all(
    (input : PairInput) => {
      let id = slug_pool[pick(input.a, slug_pool.length())]
      let p1 = prose_pool[pick(input.b, prose_pool.length())]
      let p2 = prose_pool[(pick(input.b, prose_pool.length()) + 1) %
        prose_pool.length()]
      let fp = @intent.SemanticFingerprint::of_text(p1)
      let link = make_sample_link(
        "urn:mc:product:core",
        id,
        "kb/\{id}.md",
        @intent.AdapterId::openspec(),
        "svc",
        "openspec/changes/\{id}",
        fp,
        fp,
      )
      let tokens = [
        @intent.ExpectedFileToken(
          workspace_role=ProductWorkspace,
          path=@intent.DocumentPath("kb/\{id}.md"),
          expected_digest=Some(@intent.ExactByteDigest::of_utf8(p1)),
        ),
      ]
      let w1 = [
        @intent.PlannedFileWrite(
          workspace_role=FrameworkWorkspace,
          path=@intent.DocumentPath("openspec/changes/\{id}/proposal.md"),
          kind=UpdateFile,
          content=p1,
        ),
      ]
      let w2 = [
        @intent.PlannedFileWrite(
          workspace_role=FrameworkWorkspace,
          path=@intent.DocumentPath("openspec/changes/\{id}/proposal.md"),
          kind=UpdateFile,
          content=p2,
        ),
      ]
      let d_out1 = @intent.DraftDigest::compute(
        link~,
        writes=w1[:],
        expected_tokens=tokens[:],
        resolutions=[],
      )
      let d_out2 = @intent.DraftDigest::compute(
        link~,
        writes=w2[:],
        expected_tokens=tokens[:],
        resolutions=[],
      )
      let d_res1 = @intent.DraftDigest::compute(
        link~,
        writes=w1[:],
        expected_tokens=tokens[:],
        resolutions=[
          @intent.ConflictDecision(section=Scope, resolution=KeepProductScope),
        ],
      )
      let d_res2 = @intent.DraftDigest::compute(
        link~,
        writes=w1[:],
        expected_tokens=tokens[:],
        resolutions=[
          @intent.ConflictDecision(section=Scope, resolution=KeepFramework),
        ],
      )
      @expect.expect_all(s => {
        s.expect(d_out1 != d_out2).to_equal(true)
        s.expect(d_res1 != d_res2).to_equal(true)
      })
    },
    count=80U,
    max_size=20U,
    seed=0x1494_0103UL,
  )
}

///|
test "law: classify_drift deterministically covers all six DriftState cases" {
  @expect.for_all(
    (input : PairInput) => {
      let base_p = @intent.SemanticFingerprint::of_text("prod-base-\{input.a}")
      let changed_p = @intent.SemanticFingerprint::of_text(
        "prod-changed-\{input.a}",
      )
      let base_f = @intent.SemanticFingerprint::of_text("fw-base-\{input.b}")
      let changed_f = @intent.SemanticFingerprint::of_text(
        "fw-changed-\{input.b}",
      )
      @expect.expect_all(s => {
        s
        .expect(
          @intent.classify_drift(
            recorded_product=base_p,
            recorded_framework=base_f,
            current_product=Some(base_p),
            current_framework=Some(base_f),
          ),
        )
        .to_equal(InSync)
        s
        .expect(
          @intent.classify_drift(
            recorded_product=base_p,
            recorded_framework=base_f,
            current_product=Some(changed_p),
            current_framework=Some(base_f),
          ),
        )
        .to_equal(ProductChanged)
        s
        .expect(
          @intent.classify_drift(
            recorded_product=base_p,
            recorded_framework=base_f,
            current_product=Some(base_p),
            current_framework=Some(changed_f),
          ),
        )
        .to_equal(FrameworkChanged)
        s
        .expect(
          @intent.classify_drift(
            recorded_product=base_p,
            recorded_framework=base_f,
            current_product=Some(changed_p),
            current_framework=Some(changed_f),
          ),
        )
        .to_equal(BothChanged)
        s
        .expect(
          @intent.classify_drift(
            recorded_product=base_p,
            recorded_framework=base_f,
            current_product=None,
            current_framework=Some(base_f),
          ),
        )
        .to_equal(MissingProduct)
        s
        .expect(
          @intent.classify_drift(
            recorded_product=base_p,
            recorded_framework=base_f,
            current_product=Some(base_p),
            current_framework=None,
          ),
        )
        .to_equal(MissingFramework)
      })
    },
    count=80U,
    max_size=20U,
    seed=0x1494_0104UL,
  )
}

///|
test "law: PortableIntentUri round-trips across arbitrary valid product URNs, keys, and bundle paths" {
  @expect.for_all(
    (input : PairInput) => {
      let prod = slug_pool[pick(input.a, slug_pool.length())]
      let key = slug_pool[pick(input.b, slug_pool.length())]
      let dir = slug_pool[pick(input.c, slug_pool.length())]
      let uri = @intent.PortableIntentUri::build(
        product_urn=@intent.ProductUrn("urn:mc:product:\{prod}"),
        intent_id=@intent.IntentKey(key),
        path=@intent.DocumentPath("kb/\{dir}/\{key}.md"),
      )
      let parsed = @intent.PortableIntentUri(uri.as_str())
      @expect.expect_all(s => {
        s.expect(parsed).to_equal(uri)
        s
        .expect(parsed.product_urn().as_str())
        .to_equal("urn:mc:product:\{prod}")
        s.expect(parsed.intent_id().as_str()).to_equal(key)
        s.expect(parsed.path().as_str()).to_equal("kb/\{dir}/\{key}.md")
      })
    },
    count=80U,
    max_size=20U,
    seed=0x1494_0105UL,
  )
}

///|
test "law: Draft product intent is always refused for both OpenSpec and Superpowers materialize" {
  @expect.for_all(
    (input : PairInput) => {
      let id = slug_pool[pick(input.a, slug_pool.length())]
      let owner = owner_pool[pick(input.b, owner_pool.length())]
      let prose = prose_pool[pick(input.c, prose_pool.length())]
      let text = make_product_doc_text(
        id, "Draft", owner, "draft", prose, prose, false,
      )
      let doc = @intent.parse_product_intent_document(
        path=@intent.DocumentPath("kb/\{id}.md"),
        raw_text=text,
        default_product_urn=@intent.ProductUrn("urn:mc:product:core"),
      )
      let ws = @intent.WorkspaceKey("svc-\{id}")
      let os_res : Result[@intent.MaterializePlan, @intent.IntentSyncError] = Ok(
        @core.OpenSpecSyncAdapter().plan_materialize(
          @intent.MaterializeInput(
            product_doc=doc,
            slug=id,
            target_workspace=ws,
          ),
        ),
      ) catch {
        err => Err(err)
      }
      let sp_res : Result[@intent.MaterializePlan, @intent.IntentSyncError] = Ok(
        @core.SuperpowersSyncAdapter().plan_materialize(
          @intent.MaterializeInput(
            product_doc=doc,
            slug=id,
            target_workspace=ws,
            date=Some("2026-12-10"),
          ),
        ),
      ) catch {
        err => Err(err)
      }
      @expect.expect_all(s => {
        s.expect(os_res is Err(NotReady(..))).to_equal(true)
        s.expect(sp_res is Err(NotReady(..))).to_equal(true)
      })
    },
    count=60U,
    max_size=20U,
    seed=0x1494_0106UL,
  )
}

///|
test "law: BothChanged always emits explicit conflicts and requires approval" {
  @expect.for_all(
    (input : PairInput) => {
      let id = slug_pool[pick(input.a, slug_pool.length())]
      let p1 = prose_pool[pick(input.b, prose_pool.length())]
      let p2 = prose_pool[(pick(input.b, prose_pool.length()) + 1) %
        prose_pool.length()]
      let text = make_product_doc_text(
        id, "Ready", "team-a", "c", p1, p1, false,
      )
      let doc = @intent.parse_product_intent_document(
        path=@intent.DocumentPath("kb/\{id}.md"),
        raw_text=text,
        default_product_urn=@intent.ProductUrn("urn:mc:product:core"),
      )
      let adapter = @core.OpenSpecSyncAdapter()
      let mat = adapter.plan_materialize(
        @intent.MaterializeInput(
          product_doc=doc,
          slug=id,
          target_workspace=@intent.WorkspaceKey("svc"),
        ),
      )
      let fw_files : Array[(@intent.DocumentPath, String)] = []
      let mut prod_linked = ""
      for w in mat.writes() {
        match w.workspace_role() {
          FrameworkWorkspace =>
            fw_files.push((w.path(), w.content() + "\nfw-edit-\{p2}\n"))
          ProductWorkspace => prod_linked = w.content() + "\nprod-edit-\{p2}\n"
        }
      }
      let prod_edited = @intent.parse_product_intent_document(
        path=@intent.DocumentPath("kb/\{id}.md"),
        raw_text=prod_linked,
        default_product_urn=@intent.ProductUrn("urn:mc:product:core"),
      )
      let draft = adapter.plan_reconcile(
        @intent.ReconcileInput(
          link=mat.link(),
          product_doc=Some(prod_edited),
          framework_files=fw_files,
        ),
      )
      @expect.expect_all(s => {
        s.expect(draft.drift()).to_equal(BothChanged)
        s.expect(draft.approval_required()).to_equal(true)
        s.expect(draft.conflicts().length() >= 1).to_equal(true)
        s.expect(draft.writes().is_empty()).to_equal(true)
      })
    },
    count=60U,
    max_size=20U,
    seed=0x1494_0107UL,
  )
}

///|
test "law: Superpowers fenced, blockquote, and indented-code checkboxes never affect TaskProgress and custom dirs work" {
  @expect.for_all(
    (input : TaskFlagsInput) => {
      let real_count = pick(input.count, 8) + 1
      let lines : Array[String] = ["# Plan", "", "## Tasks", ""]
      let mut expected_done = 0
      for i in 0..<real_count {
        let done = ((input.mask >> i) & 1U) == 1U
        if done {
          expected_done += 1
        }
        let mark = if done { "x" } else { " " }
        lines.push("- [\{mark}] Real task \{i + 1}")
      }
      lines.push("")
      lines.push("Documentation paragraph:")
      lines.push("")
      lines.push("```markdown")
      lines.push("- [ ] Fenced backtick 1")
      lines.push("- [x] Fenced backtick 2")
      lines.push("```")
      lines.push("~~~markdown")
      lines.push("- [X] Fenced tilde 1")
      lines.push("~~~")
      lines.push("> - [x] Blockquote task")
      lines.push("")
      lines.push("Paragraph resetting list state.")
      lines.push("")
      lines.push("    - [x] Indented code block task")
      let opts = @core.SuperpowersAdapterOptions(
        specs_dir=@intent.DocumentPath("alt/specs"),
        plans_dir=@intent.DocumentPath("alt/plans"),
      )
      let proj = @core.SuperpowersIntentAdapter(options=opts).project(
        workspace_urn="urn:mc:ws:demo-12345678",
        [
          (
            @intent.DocumentPath("alt/specs/2026-12-10-demo-design.md"),
            "# Demo\n\nPurpose.",
          ),
          (
            @intent.DocumentPath("alt/plans/2026-12-10-demo.md"),
            lines.join("\n"),
          ),
        ],
      )
      @expect.expect(proj.items().length()).to_equal(1)
      let prog = proj.items()[0].task_progress()
      @expect.expect_all(s => {
        s.expect(prog.completed()).to_equal(expected_done)
        s.expect(prog.total()).to_equal(real_count)
      })
    },
    count=60U,
    max_size=16U,
    seed=0x1494_0108UL,
  )
}
