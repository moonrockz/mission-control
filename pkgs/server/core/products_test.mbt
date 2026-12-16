// Unit tests for opt-in `ProductProfile` rule-plan wiring (Task 4.1) and pure
// product projection / `inspect_workspace_products` (Task 4.2).

///|
fn prod_linux(path : String) -> @core.FolderPath raise {
  @core.FolderPath(path, Linux)
}

///|
fn prod_ws_id() -> @app.WorkspaceId raise {
  @core.workspace_id_of(prod_linux("/repo"))
}

///|
fn prod_bundle_source(
  ws_id : @app.WorkspaceId,
  root : @core.FolderPath,
  rel : String,
  container~ : @app.BundleContainer = Workspace,
  access~ : @app.SourceAccess = ReadWrite,
) -> @core.DomainBundleSource raise {
  bundle_source(ws_id, root, rel, container~, access~)
}

///|
fn run_products_inquiry(
  inquiry : @core.Inquiry[@app.WorkspaceProducts],
  files : Map[String, String],
  links~ : Map[String, @core.FolderPath] = Map([]),
) -> @app.WorkspaceProducts {
  let mut step = inquiry
  while true {
    match step {
      Done(value) => return value
      RealPath(path, resume_fn) => {
        let resolved = match links.get(path.to_string()) {
          Some(target) => target
          None => path
        }
        step = resume_fn(Resolved(resolved))
      }
      ReadFile(path, resume_fn) | ReadFileUpTo(path, _, resume_fn) => {
        let answer : @core.FileText = match files.get(path.to_string()) {
          Some(text) => Found(text)
          None => Missing
        }
        step = resume_fn(answer)
      }
      Names(dir, resume_fn) => {
        let dir_str = dir.to_string()
        let prefix = if dir_str == "/" { "/" } else { dir_str + "/" }
        let entries : Array[String] = []
        for path, _ in files {
          guard path.has_prefix(prefix) else { continue }
          let rest = path[prefix.length():].to_owned()
          let name = match rest.find("/") {
            Some(at) => rest[:at].to_owned()
            None => rest
          }
          if !entries.contains(name) {
            entries.push(name)
          }
        }
        entries.sort_by((a, b) => a.lexical_compare(b))
        let listing : @core.Listing = if entries.is_empty() {
          Missing
        } else {
          Entries(ReadOnlyArray::from_array(entries))
        }
        step = resume_fn(listing)
      }
      Look(path, resume_fn) => {
        let p = path.to_string()
        if files.contains(p) {
          step = resume_fn(File)
        } else {
          let prefix = if p == "/" { "/" } else { p + "/" }
          let is_dir = files.keys().any(k => k.has_prefix(prefix))
          step = resume_fn(if is_dir { Folder } else { Missing })
        }
      }
      _ => abort("unexpected inquiry step in products_test")
    }
  }
  abort("unreachable")
}

///|
test "Task 4.1: ProductProfile is opt-in via kb.use and leaves non-opted-in workspaces unchanged" {
  let openspec = @openspec.OpenSpecProfile()
  let dict = @core.DictionaryProfile(findings=[], audited_paths=[])
  let without_product = @core.build_server_policy_layer(
    @packs.KbSettings::empty(),
    openspec~,
    dictionary=dict,
  )
  let plan_without = @packs.RulePlan::merge(
    [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
    without_product,
    [],
  )
  assert_false(
    plan_without
    .rules()
    .iter()
    .any(r => r.name.to_string() == "product-missing-charter"),
  )
  let with_settings = match
    @core.parse_committed_project_kb_settings([
      ("mission-control.toml", "[kb]\nuse = [\"product\"]\n"),
    ]) {
    Loaded(settings~, ..) => settings
    Failed(reason~, ..) => fail("unexpected parse failure: \{reason}")
  }
  let with_product = @core.build_server_policy_layer(
    with_settings,
    openspec~,
    dictionary=dict,
  )
  let plan_with = @packs.RulePlan::merge(
    [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
    with_product,
    [],
  )
  assert_true(
    plan_with
    .rules()
    .iter()
    .any(r => r.name.to_string() == "product-missing-charter"),
  )
}

///|
test "Task 4.2: inspect_workspace_products projects suites, custom JSON attributes, whole-bundle & subfolder scopes, cross-bundle links, mounted bundles, standalone components, policy filtering, and symlink confinement" {
  let root = prod_linux("/repo")
  let ws_id = prod_ws_id()
  let mount_root = prod_linux("/mnt/shared")
  let mount_src : @core.DomainResolvedMount = {
    id: @app.SourceId("urn:mc:src:mnt-shared"),
    name: @app.SourceName("shared"),
    kind: @app.MountKind::folder(),
    role: KnowledgeBase,
    target: HostPath(mount_root),
    resolved_root: mount_root,
    access: ReadOnly,
    trust: UserMount,
    origin: @app.ConfigOrigin("/home/ada/.config/mission-control.toml"),
    status: Available,
  }
  let b_office = prod_bundle_source(ws_id, root, "kb/office")
  let b_payments = prod_bundle_source(ws_id, root, "kb/payments")
  let b_standalone = prod_bundle_source(ws_id, root, "kb/standalone")
  let b_mounted = prod_bundle_source(
    ws_id,
    mount_root,
    "auth",
    container=Mount(mount_src.id),
    access=ReadOnly,
  )
  let files : Map[String, String] = Map([
    (
      "/repo/mission-control.toml", "[kb]\ndisable = [\"charter-recommended-section\"]\n[kb.severity]\ncomponent-missing-product = \"info\"\n",
    ),
    (
      "/repo/kb/office/index.md", "---\nokf_version: \"0.3\"\ntitle: Office\n---\n",
    ),
    (
      "/repo/kb/office/suite.md", "---\ntype: Product Suite\ntitle: Microsoft Office\nversion: \"365\"\nversioning_strategy: custom\nlifecycle: active\nowner: workplace-it\nproducts: [/word/product.md]\nx-license-tier: enterprise\nx-editions:\n  - E3\n  - E5\nx-meta:\n  b: 2\n  a: 1\n---\n\n## Charter\n\nOffice productivity suite.\n",
    ),
    (
      "/repo/kb/office/word/product.md", "---\ntype: Product\ntitle: Word\nversion: \"2024\"\n---\n\n## Charter\n\nWord processor.\n",
    ),
    (
      "/repo/kb/office/word/editor/component.md", "---\ntype: Component\ntitle: Editor\nkind: ui\n---\n\n## Charter\n\nRich text editor.\n",
    ),
    (
      "/repo/kb/office/word/editor/reqs/v1.md", "---\ntype: Requirements\ntitle: Editor v1\nversion: \"1.0.0\"\ndate: \"2026-12-09\"\n---\n",
    ),
    (
      "/repo/kb/office/escaped.md", "---\ntype: Product\ntitle: Escaped\n---\n\n## Charter\n\nShould be skipped.\n",
    ),
    (
      "/repo/kb/payments/index.md", "---\nokf_version: \"0.3\"\ntitle: Payments\n---\n",
    ),
    (
      "/repo/kb/payments/gateway.md", "---\ntype: Component\ntitle: Gateway\nproduct: ../office/word/product.md\nconnections:\n  - target: ../office/word/editor/component.md\n    relation: serves\n    protocol: HTTPS\n---\n\n## Charter\n\nPayment gateway.\n",
    ),
    (
      "/repo/kb/standalone/index.md", "---\nokf_version: \"0.3\"\ntitle: Standalone\n---\n",
    ),
    (
      "/repo/kb/standalone/cli.md", "---\ntype: Component\ntitle: Standalone CLI\nkind: cli\n---\n\n## Charter\n\nIndependent CLI tool.\n",
    ),
    (
      "/mnt/shared/auth/index.md", "---\nokf_version: \"0.3\"\ntitle: Auth\n---\n",
    ),
    (
      "/mnt/shared/auth/product.md", "---\ntype: Product\ntitle: Auth Service\n---\n\n## Charter\n\nIdentity provider.\n",
    ),
  ])
  let links : Map[String, @core.FolderPath] = Map([
    ("/repo/kb/office/escaped.md", prod_linux("/outside/secret.md")),
  ])
  let sources : @core.DomainWorkspaceSources = {
    workspace: ws_id,
    sources: [
      Mounted(Resolved(mount_src)),
      Bundle(b_office),
      Bundle(b_payments),
      Bundle(b_standalone),
      Bundle(b_mounted),
    ],
    problems: [],
  }
  let res = run_products_inquiry(
    @core.inspect_workspace_products(ws_id, root, sources),
    files,
    links~,
  )
  guard res is Available(report) else { fail("expected Available products") }
  // Symlinked outside-root product is skipped.
  assert_false(report.products.iter().any(p => p.title == "Escaped"))
  assert_true(report.problems.iter().any(p => p.contains("escaped.md")))
  // Stable bundle labels (never synthetic bundle-0).
  assert_false(
    report.products.iter().any(p => p.bundle_label.has_prefix("bundle-")),
  )
  // Suite with canonical custom attributes (scalar + compact JSON array + sorted-key object).
  let suite = report.products
    .iter()
    .find_first(p => p.title == "Microsoft Office")
    .unwrap()
  assert_eq(suite.kind, Suite)
  assert_eq(suite.bundle_label, "kb/office")
  assert_eq(suite.member_products.length(), 1)
  assert_eq(suite.member_products[0].title, "Word")
  assert_eq(suite.attributes, [
    { key: "x-editions", value: "[\"E3\",\"E5\"]", is_scalar: false, },
    { key: "x-license-tier", value: "enterprise", is_scalar: true, },
    { key: "x-meta", value: "{\"a\":\"1\",\"b\":\"2\"}", is_scalar: false, },
  ])
  // Word has both subfolder-contained Editor AND cross-bundle Gateway!
  let word = report.products.iter().find_first(p => p.title == "Word").unwrap()
  assert_eq(word.suite.map(s => s.title), Some("Microsoft Office"))
  assert_eq(word.components.length(), 2)
  let editor = word.components
    .iter()
    .find_first(c => c.title == "Editor")
    .unwrap()
  assert_eq(editor.requirements.length(), 1)
  assert_eq(editor.requirements[0].version, Some("1.0.0"))
  let gateway = word.components
    .iter()
    .find_first(c => c.title == "Gateway")
    .unwrap()
  assert_eq(gateway.bundle_label, "kb/payments")
  assert_eq(gateway.connections.length(), 1)
  assert_eq(gateway.connections[0].target_title, "Editor")
  assert_eq(gateway.connections[0].target_bundle, "kb/office")
  assert_eq(gateway.connections[0].protocol, Some("HTTPS"))
  // Mounted bundle uses `<mount_name>:<location>` and ReadOnly access.
  let auth = report.products
    .iter()
    .find_first(p => p.title == "Auth Service")
    .unwrap()
  assert_eq(auth.bundle_label, "shared:auth")
  assert_eq(auth.access, ReadOnly)
  // Standalone component appears in `standalone_components`.
  assert_eq(report.standalone_components.length(), 1)
  assert_eq(report.standalone_components[0].title, "Standalone CLI")
  // PolicyLayer disabled `charter-recommended-section` and downgraded
  // `component-missing-product` to `info` (so standalone CLI problem_count == 0).
  assert_false(
    report.findings.iter().any(f => f.rule == "charter-recommended-section"),
  )
  let cmp_finding = report.findings
    .iter()
    .find_first(f => f.rule == "component-missing-product")
    .unwrap()
  assert_eq(cmp_finding.severity, Info)
  assert_eq(report.standalone_components[0].problem_count, 0)
}

///|
test "extract_custom_attributes excludes all built-in OKF concept keys while keeping x-* keys" {
  let ws_id = prod_ws_id()
  let root = prod_linux("/work/demo")
  let b_billing = prod_bundle_source(ws_id, root, "kb/billing")
  let files : Map[String, String] = Map([
    ("/work/demo/kb/billing/index.md", "---\nokf_version: \"0.3\"\n---\n"),
    (
      "/work/demo/kb/billing/product.md", "---\ntype: Product\ntitle: Billing\nverified: \"2026-12-09\"\nresource: \"urn:mc:res:billing\"\nx-tier: enterprise\n---\n\n## Charter\n\nBilling product.\n",
    ),
  ])
  let sources : @core.DomainWorkspaceSources = {
    workspace: ws_id,
    sources: [Bundle(b_billing)],
    problems: [],
  }
  let reply = run_products_inquiry(
    @core.inspect_workspace_products(ws_id, root, sources),
    files,
  )
  guard reply is Available(report) else { fail("expected Available") }
  assert_eq(report.products.length(), 1)
  let attrs = report.products[0].attributes
  assert_eq(attrs.length(), 1)
  assert_eq(attrs[0], { key: "x-tier", value: "enterprise", is_scalar: true, })
}

///|
test "inspect_workspace_products preserves cross-bundle linked charter bundle_label and findings" {
  let ws_id = prod_ws_id()
  let root = prod_linux("/work/demo")
  let b_billing = prod_bundle_source(ws_id, root, "kb/billing")
  let b_shared = prod_bundle_source(ws_id, root, "kb/shared")
  let files : Map[String, String] = Map([
    ("/work/demo/kb/billing/index.md", "---\nokf_version: \"0.3\"\n---\n"),
    (
      "/work/demo/kb/billing/product.md", "---\ntype: Product\ntitle: Billing\ncharter: ../shared/charter.md\n---\n\nBilling product.\n",
    ),
    ("/work/demo/kb/shared/index.md", "---\nokf_version: \"0.3\"\n---\n"),
    (
      "/work/demo/kb/shared/charter.md", "---\ntype: Charter\ntitle: Shared Billing Charter\n---\n\nDefines shared billing mission without recommended sections.\n",
    ),
  ])
  let sources : @core.DomainWorkspaceSources = {
    workspace: ws_id,
    sources: [Bundle(b_billing), Bundle(b_shared)],
    problems: [],
  }
  let reply = run_products_inquiry(
    @core.inspect_workspace_products(ws_id, root, sources),
    files,
  )
  guard reply is Available(report) else { fail("expected Available") }
  assert_eq(report.products.length(), 1)
  let billing = report.products[0]
  guard billing.charter is Present(ch) else { fail("expected Present charter") }
  assert_eq(
    ch.source,
    LinkedDocument(bundle_label="kb/shared", document_path="/charter.md"),
  )
  assert_true(
    report.findings
    .iter()
    .any(f => {
      f.bundle_label == "kb/shared" &&
      f.document_path == "/charter.md" &&
      f.rule == "charter-recommended-section"
    }),
  )
}

///|
fn run_loaded_products_inquiry(
  inquiry : @core.Inquiry[@core.LoadedWorkspaceProducts],
  files : Map[String, String],
) -> @core.LoadedWorkspaceProducts {
  let mut step = inquiry
  while true {
    match step {
      Done(value) => return value
      RealPath(path, resume_fn) => step = resume_fn(Resolved(path))
      ReadFile(path, resume_fn) | ReadFileUpTo(path, _, resume_fn) => {
        let answer : @core.FileText = match files.get(path.to_string()) {
          Some(text) => Found(text)
          None => Missing
        }
        step = resume_fn(answer)
      }
      Names(dir, resume_fn) => {
        let dir_str = dir.to_string()
        let prefix = if dir_str == "/" { "/" } else { dir_str + "/" }
        let entries : Array[String] = []
        for path, _ in files {
          guard path.has_prefix(prefix) else { continue }
          let rest = path[prefix.length():].to_owned()
          let name = match rest.find("/") {
            Some(at) => rest[:at].to_owned()
            None => rest
          }
          if !entries.contains(name) {
            entries.push(name)
          }
        }
        entries.sort_by((a, b) => a.lexical_compare(b))
        step = resume_fn(
          if entries.is_empty() {
            Missing
          } else {
            Entries(ReadOnlyArray::from_array(entries))
          },
        )
      }
      Look(path, resume_fn) => {
        let p = path.to_string()
        if files.contains(p) {
          step = resume_fn(File)
        } else {
          let prefix = if p == "/" { "/" } else { p + "/" }
          let is_dir = files.keys().any(k => k.has_prefix(prefix))
          step = resume_fn(if is_dir { Folder } else { Missing })
        }
      }
      _ => abort("unexpected inquiry step in products_test")
    }
  }
  abort("unreachable")
}

///|
test "archived resources partition separately, mark active-to-archived links Unresolved, and surface writable_bundles" {
  let ws_id = prod_ws_id()
  let root = prod_linux("/work/demo")
  let b_billing = prod_bundle_source(ws_id, root, "kb/billing")
  let files : Map[String, String] = Map([
    ("/work/demo/kb/billing/index.md", "---\nokf_version: \"0.3\"\n---\n"),
    (
      "/work/demo/kb/billing/product.md", "---\ntype: Product\ntitle: Billing\nversion: \"2.0.0\"\nversioning_strategy: semver\nconnections:\n  - target: /legacy.md\n    relation: replaces\n---\n\n## Charter\n\nIntro line.\n\n### Why it exists\n\nInvoicing.\n",
    ),
    (
      "/work/demo/kb/billing/legacy.md", "---\ntype: Component\ntitle: Legacy Store\narchived: true\narchived_at: \"2026-12-09\"\narchived_note: Retired\n---\n\n## Charter\n\nOld store.\n",
    ),
  ])
  let sources : @core.DomainWorkspaceSources = {
    workspace: ws_id,
    sources: [Bundle(b_billing)],
    problems: [],
  }
  let reply = run_products_inquiry(
    @core.inspect_workspace_products(ws_id, root, sources),
    files,
  )
  guard reply is Available(report) else { fail("expected Available") }
  assert_eq(report.products.length(), 1)
  assert_eq(report.standalone_components.length(), 0)
  assert_eq(report.archived_components.length(), 1)
  assert_eq(report.archived_components[0].title, "Legacy Store")
  assert_eq(report.archived_components[0].archived_at, Some("2026-12-09"))
  assert_eq(report.archived_components[0].archived_note, Some("Retired"))
  assert_eq(report.writable_bundles, ["kb/billing"])
  let billing = report.products[0]
  assert_true(billing.document_fingerprint is Some(_))
  assert_eq(billing.connections.length(), 1)
  assert_eq(billing.connections[0].target_kind, Unresolved)
  guard billing.charter is Present(ch) else { fail("expected charter") }
  assert_eq(ch.preamble, "Intro line.")
  assert_eq(ch.why_it_exists, Some("Invoicing."))

  // Preview a sparse update that sets an invalid SemVer version.
  let loaded = run_loaded_products_inquiry(
    @core.load_local_writable_product_bundles(root, sources),
    files,
  )
  let bad_patch : @app.UpdateProductPatch = {
    ..@app.UpdateProductPatch::empty(
      bundle_label="kb/billing",
      document_path="/product.md",
      expected_fingerprint=billing.document_fingerprint.unwrap(),
    ),
    version: Set("not-semver"),
  }
  let preview = @core.preview_product_draft_against_loaded(
    loaded,
    Update(bad_patch),
  )
  guard preview is Available(markdown~, findings~, ..) else {
    fail("expected Available preview")
  }
  assert_true(markdown.contains("not-semver"))
  assert_true(findings.iter().any(f => f.rule == "version-strategy-mismatch"))
}

///|
test "parse_product_authoring_rel_path, trash manifest validation, and line-exact gitignore enforce all security rules" {
  // Windows reserved names, dot-segments, traversal, index.md/log.md rejected
  assert_true(
    @core.parse_product_authoring_rel_path("kb/billing/product.md") is Ok(_),
  )
  assert_true(@core.parse_product_authoring_rel_path("CON.md") is Err(_))
  assert_true(@core.parse_product_authoring_rel_path("kb/foo./p.md") is Err(_))
  assert_true(@core.parse_product_authoring_rel_path("kb/.git/p.md") is Err(_))
  assert_true(
    @core.parse_product_authoring_rel_path("kb/.hidden/p.md") is Err(_),
  )
  assert_true(@core.parse_product_authoring_rel_path("kb/INDEX.MD") is Err(_))
  assert_true(@core.parse_product_authoring_rel_path("kb/log.md") is Err(_))
  assert_true(@core.parse_product_authoring_rel_path("../escape.md") is Err(_))

  // Line-exact .gitignore check handles comments and !trash/ negations
  assert_false(@core.gitignore_ignores_trash("# trash/\n"))
  assert_true(@core.gitignore_ignores_trash("trash/\n"))
  assert_false(@core.gitignore_ignores_trash("trash/\n!trash/\n"))
  assert_true(@core.gitignore_ignores_trash("trash/\n!trash/\ntrash/\n"))
  assert_eq(
    @core.ensure_gitignore_ignores_trash("# comment\n!trash/\n"),
    "# comment\n!trash/\ntrash/\n",
  )

  // Trash manifest round-trip and hostile rejection
  let manifest : @core.TrashManifest = {
    version: 1,
    entries: [
      {
        id: "01jf2k00000000000000000001",
        kind: Product,
        title: "Spike",
        bundle_label: "kb/spike",
        document_path: "/product.md",
        was_archived: false,
        trashed_at: "2026-12-11T18:00:00Z",
        files: [
          {
            original_path: "kb/spike/product.md",
            payload_path: "entries/01jf2k00000000000000000001/0.md",
            fingerprint: "fnv1a64:0123456789abcdef:42",
          },
        ],
      },
    ],
  }
  let encoded = @core.encode_trash_manifest(manifest)
  assert_eq(@core.parse_and_validate_trash_manifest(encoded), Ok(manifest))
  let bad_payload = encoded.replace_all(
    old="entries/01jf2k00000000000000000001/0.md",
    new="../outside.md",
  )
  assert_true(@core.parse_and_validate_trash_manifest(bad_payload) is Err(_))
  let bad_orig = encoded.replace_all(old="kb/spike/product.md", new="kb/CON.md")
  assert_true(@core.parse_and_validate_trash_manifest(bad_orig) is Err(_))

  // Leading-slash bundle dirs and backslash refs are rejected rather than normalized.
  assert_true(@core.parse_product_bundle_dir("/etc/passwd") is Err(_))
  assert_true(@core.parse_product_bundle_dir("/") is Err(_))
  assert_true(@core.parse_product_bundle_dir("kb\\billing") is Err(_))
  assert_eq(@core.parse_product_bundle_dir("."), Ok("."))
  assert_true(
    @core.resolve_bundle_file_ref("kb/billing", "/product.md", "reqs\\v1.md")
    is Err(_),
  )

  // TrashEntryId smart constructor boundary checks.
  let valid_id = try! @core.TrashEntryId("01jf2k00000000000000000001")
  assert_eq(valid_id.as_str(), "01jf2k00000000000000000001")
  let bad_ids = [
    "TOO_SHORT", "01JF2K00000000000000000001", "01jf2i00000000000000000001",
  ]
  for bad in bad_ids {
    let parsed : Result[@core.TrashEntryId, @core.TrashManifestError] = Ok(
      @core.TrashEntryId(bad),
    ) catch {
      e => Err(e)
    }
    assert_true(parsed is Err(InvalidEntryId(_)))
  }
}

///|
test "active_descendants_of traverses nested suites transitively and terminates on cycles" {
  let ws_id = try! @app.WorkspaceId("urn:mc:ws:w-00000099")
  let comp_d : @app.DeclaredComponent = {
    title: "Component D",
    description: "",
    bundle_label: "kb/suite",
    document_path: "/d/component.md",
    access: ReadWrite,
    document_fingerprint: Some("fp-d"),
    kind: Some("service"),
    lifecycle: Some(Active),
    owner: None,
    version: None,
    versioning_strategy: None,
    repositories: [],
    source_paths: [],
    attributes: [],
    charter: Missing,
    requirements: [],
    connections: [],
    policy: None,
    problem_count: 0,
    declared_type: None,
  }
  let prod_c : @app.DeclaredProduct = {
    kind: Product,
    title: "Product C",
    description: "",
    bundle_label: "kb/suite",
    document_path: "/c/product.md",
    access: ReadWrite,
    document_fingerprint: Some("fp-c"),
    lifecycle: Some(Active),
    owner: None,
    version: None,
    versioning_strategy: None,
    suite: Some({
      title: "Suite B",
      bundle_label: "kb/suite",
      document_path: "/b/suite.md",
    }),
    member_products: [],
    tags: [],
    repositories: [],
    source_paths: [],
    attributes: [],
    charter: Missing,
    requirements: [],
    connections: [],
    components: [comp_d],
    shared_components: [],
    policy: None,
    problem_count: 0,
    declared_type: None,
  }
  let suite_b : @app.DeclaredProduct = {
    ..prod_c,
    kind: Suite,
    title: "Suite B",
    document_path: "/b/suite.md",
    document_fingerprint: Some("fp-b"),
    suite: Some({
      title: "Suite A",
      bundle_label: "kb/suite",
      document_path: "/a/suite.md",
    }),
    member_products: [
      {
        title: "Product C",
        bundle_label: "kb/suite",
        document_path: "/c/product.md",
      },
      // Cycle back to Suite A to verify cycle safety!
      {
        title: "Suite A",
        bundle_label: "kb/suite",
        document_path: "/a/suite.md",
      },
    ],
    components: [],
  }
  let suite_a : @app.DeclaredProduct = {
    ..suite_b,
    title: "Suite A",
    document_path: "/a/suite.md",
    document_fingerprint: Some("fp-a"),
    suite: None,
    member_products: [
      {
        title: "Suite B",
        bundle_label: "kb/suite",
        document_path: "/b/suite.md",
      },
    ],
  }
  let report : @app.ProductsReport = {
    workspace: ws_id,
    products: [suite_a, suite_b, prod_c],
    standalone_components: [],
    capabilities: [],
    archived_products: [],
    archived_components: [],
    archived_capabilities: [],
    baseline_policy: None,
    trashed_items: [],
    writable_bundles: ["kb/suite"],
    findings: [],
    problems: [],
  }
  let desc = @core.active_descendants_of(report, "kb/suite", "/a/suite.md")
  assert_eq(desc.length(), 3)
  assert_eq(desc[0].title, "Component D")
  assert_eq(desc[1].title, "Product C")
  assert_eq(desc[2].title, "Suite B")
}

///|
test "requirements_draft_to_paths preserves cross-bundle links and refuses workspace escapes" {
  let ok = @core.requirements_draft_to_paths("kb/a", "/product.md", [
    LinkExisting(bundle_label=Some("kb/b"), path="/req.md"),
    LinkExisting(bundle_label=Some("kb/b"), path="requirements/v1.md"),
    LinkExisting(bundle_label=Some("kb/a"), path="/requirements/local.md"),
    LinkExisting(bundle_label=None, path="../c/spec.md"),
  ])
  assert_eq(
    ok,
    Ok([
      "../b/req.md", "../b/requirements/v1.md", "/requirements/local.md", "../c/spec.md",
    ]),
  )

  let escaped = @core.requirements_draft_to_paths("kb/a", "/product.md", [
    LinkExisting(bundle_label=None, path="../../../etc/passwd.md"),
  ])
  assert_true(escaped is Err(_))
}

///|
test "The reply gives the declared type of each resource next to its built-in kind" {
  let root = prod_linux("/repo")
  let ws_id = prod_ws_id()
  let typed = (type_ : String, title : String, more : String) => {
    "---\ntype: \{type_}\ntitle: \{title}\ndescription: Text\n\{more}---\n\n## Charter\n\nIt exists.\n"
  }
  let class_of = (name : String, label : String, parent : String) => {
    "acme:\{name} a owl:Class ; rdfs:label \"\{label}\" ; rdfs:subClassOf mc:\{parent} ."
  }
  let files : Map[String, String] = Map([
    (
      "/repo/.mission-control/dictionary/types.ttl",
      classes(
        [
          class_of("EnterpriseSuite", "Enterprise Suite", "ProductSuite"),
          class_of("DataPipeline", "Data Pipeline", "Component"),
          class_of("RegulatedCapability", "Regulated Capability", "Capability"),
          class_of("Contract", "Contract Terms", "RequirementsDocument"),
        ].join("\n"),
      ),
    ),
    ("/repo/kb/index.md", "---\nokf_version: \"0.3\"\ntitle: Catalog\n---\n"),
    ("/repo/kb/suite.md", typed("Enterprise Suite", "Office", "")),
    (
      "/repo/kb/terms.md",
      typed("Contract Terms", "Terms", "product: /suite.md\n"),
    ),
    ("/repo/kb/word/product.md", typed("Product", "Word", "")),
    (
      "/repo/kb/word/feed.md",
      typed(
        "Data Pipeline", "Feed", "kind: service\nproduct: /word/product.md\n",
      ),
    ),
    (
      "/repo/kb/approve.md",
      typed("Regulated Capability", "Approve", "components: [/word/feed.md]\n"),
    ),
    ("/repo/kb/old.md", typed("Enterprise Suite", "Old", "archived: true\n")),
    (
      "/repo/kb/old-feed.md",
      typed("Data Pipeline", "Old feed", "kind: batch\narchived: true\n"),
    ),
    (
      "/repo/kb/old-approve.md",
      typed("Regulated Capability", "Old approve", "archived: true\n"),
    ),
  ])
  let sources : @core.DomainWorkspaceSources = {
    workspace: ws_id,
    sources: [local_dictionary(), Bundle(prod_bundle_source(ws_id, root, "kb"))],
    problems: [],
  }
  let reply = run_products_inquiry(
    @core.inspect_workspace_products(ws_id, root, sources),
    files,
  )
  guard reply is Available(report) else { fail("expected a report") }
  let declared = (name : String, label : String) => {
    Some(
      ({ iri: "https://acme.example/terms#\{name}", label, } : @app.DeclaredType),
    )
  }
  let suite_type = declared("EnterpriseSuite", "Enterprise Suite")
  let pipeline_type = declared("DataPipeline", "Data Pipeline")
  let capability_type = declared("RegulatedCapability", "Regulated Capability")
  assert_eq(
    report.products
    .iter()
    .map(p => (p.title, p.kind, p.declared_type))
    .collect(),
    [("Office", Suite, suite_type), ("Word", Product, None)],
  )
  let office = report.products[0]
  assert_eq(
    office.requirements.iter().map(r => (r.title, r.declared_type)).collect(),
    [("Terms", declared("Contract", "Contract Terms"))],
  )
  // The architectural kind of a component is a different fact.
  assert_eq(
    report.products[1].components
    .iter()
    .map(c => (c.title, c.kind, c.declared_type))
    .collect(),
    [("Feed", Some("service"), pipeline_type)],
  )
  assert_eq(
    report.capabilities.iter().map(c => (c.title, c.declared_type)).collect(),
    [("Approve", capability_type)],
  )
  assert_eq(
    report.archived_products
    .iter()
    .map(p => (p.title, p.kind, p.declared_type))
    .collect(),
    [("Old", Suite, suite_type)],
  )
  assert_eq(
    report.archived_components
    .iter()
    .map(c => (c.title, c.component_kind, c.declared_type))
    .collect(),
    [("Old feed", Some("batch"), pipeline_type)],
  )
  assert_eq(
    report.archived_capabilities
    .iter()
    .map(c => (c.title, c.declared_type))
    .collect(),
    [("Old approve", capability_type)],
  )
}
