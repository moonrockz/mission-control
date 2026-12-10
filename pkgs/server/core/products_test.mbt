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
    [@okf.okf_v03_conformance(), @okf.advisory()],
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
    [@okf.okf_v03_conformance(), @okf.advisory()],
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
    { key: "x-editions", value: "[\"E3\",\"E5\"]", },
    { key: "x-license-tier", value: "enterprise", },
    { key: "x-meta", value: "{\"a\":\"1\",\"b\":\"2\"}", },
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
  assert_eq(attrs[0], { key: "x-tier", value: "enterprise", })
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
