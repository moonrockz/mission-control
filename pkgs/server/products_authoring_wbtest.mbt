// Whitebox tests for product authoring, zero-bundle OKF v0.3 bootstrap,
// lossless patching, optimistic concurrency, suite sync, active-children
// archive/restore policies, and worker-boundary preview/refresh parity
// (Tasks 3.2 & 3.1).

///|
async fn with_product_test_app(
  setup : async (String, String) -> Unit,
  run : async (App, @app.WorkspaceRef, String, @async.TaskGroup[Unit]) -> Unit,
) -> Unit {
  with_case(async fn(case) {
    let platform = test_platform()
    let ws_dir = case.make("prod-auth-ws")
    let user_cfg = case.make("prod-auth-user-cfg")
    setup(ws_dir, user_cfg)
    let host_env : @core.HostEnv = {
      platform,
      system_config_dir: None,
      user_config_dir: Some(@core.FolderPath(user_cfg, platform)),
      env_vars: [],
    }
    let ws_path = @core.FolderPath::FolderPath(ws_dir, platform)
    let ws_id = @core.workspace_id_of(ws_path)
    let fixed_now = millis(1_765_000_000_000L)
    let (list1, admission, _) = @core.ProjectList::empty().admit(
      PlainFolder(@core.ValidatedFolder::of_path(ws_path)),
      title=@app.ProjectTitle::ProjectTitle("products-test"),
      caption=None,
      fixed_now,
    )
    let proj_id = match admission {
      Added(entry, _) | Existing(entry, _) => entry.id
    }
    let ws_ref : @app.WorkspaceRef = { project: proj_id, workspace: ws_id, }
    @async.with_task_group(group => {
      let app = App(
        case.app.folder,
        case.app.version,
        list1,
        states=FolderStates(group, check=folder_state),
        machine=RealMachine::RealMachine(group) as &Machine,
        host_env~,
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
        now=() => fixed_now,
      )
      run(app, ws_ref, ws_dir, group)
    })
  })
}

///|
async test "zero-bundle OKF v0.3 bootstrap creates discoverable bundle, product, and scaffolded requirements" {
  with_product_test_app((_ws_dir, _user_cfg) => (), async fn(
    app,
    ws_ref,
    ws_dir,
    _group,
  ) {
    let draft : @app.CreateProductDraft = {
      kind: Product,
      bundle_dir: "kb/eventing-scala",
      document_path: "/product.md",
      bootstrap_bundle: true,
      title: "Eventing Scala",
      description: Some("Event sourcing runtime."),
      component_kind: None,
      version: Some("0.1.0"),
      versioning_strategy: Some(SemVer),
      lifecycle: Some(Experimental),
      owner: Some("scala-team"),
      suite: None,
      member_products: [],
      parent_product: None,
      repositories: ["https://github.com/example/eventing-scala"],
      tags: ["scala"],
      charter: Some(
        Inline(
          preamble="Core eventing runtime.",
          why_it_exists=Some("Deterministic deciders."),
          who_it_serves=Some("Backend teams."),
          what_it_does_not_do=Some("No UI widgets."),
        ),
      ),
      requirements: [
        ScaffoldNew(
          title="Core Runtime Requirements",
          path="/requirements/core-runtime.md",
          version=Some("0.1.0"),
          date=Some("2026-12-11"),
          status=Some("draft"),
        ),
      ],
      connections: [],
      depends_on: [],
      attributes: [{ key: "x-build", value: "sbt-2", is_scalar: true, }],
    }
    // Preview works without writing disk.
    let preview = app.preview_product_draft({
      workspace: ws_ref,
      mode: Create(draft),
      precondition: None,
    })
    guard preview
      is Available(
        markdown~,
        target_bundle~,
        target_path~,
        additional_files~,
        ..
      ) else {
      fail("expected Available preview")
    }
    assert_eq(target_bundle, "kb/eventing-scala")
    assert_eq(target_path, "/product.md")
    assert_true(markdown.contains("Eventing Scala"))
    assert_true(additional_files.contains("kb/eventing-scala/index.md"))
    assert_false(@fs.exists("\{ws_dir}/kb/eventing-scala/product.md"))

    // Save bootstraps index.md + product.md + requirements/core-runtime.md.
    let reply = app.save_product_resource({
      workspace: ws_ref,
      mode: Create(draft),
    })
    guard reply is Applied(report~, written_files~, ..) else {
      fail("expected Applied, got \{@debug.to_string(reply)}")
    }
    assert_true(written_files.contains("kb/eventing-scala/index.md"))
    assert_true(written_files.contains("kb/eventing-scala/product.md"))
    assert_true(
      written_files.contains("kb/eventing-scala/requirements/core-runtime.md"),
    )
    let index_text = @fs.read_file("\{ws_dir}/kb/eventing-scala/index.md").text()
    assert_true(index_text.contains("okf_version: \"0.3\""))
    assert_eq(report.products.length(), 1)
    let prod = report.products[0]
    assert_eq(prod.title, "Eventing Scala")
    assert_eq(prod.requirements.length(), 1)
    assert_eq(prod.attributes, [
      { key: "x-build", value: "sbt-2", is_scalar: true, },
    ])
  })
}

///|
async test "bootstrap refuses non-OKF index.md (BundleIndexMissingVersion) and disabled discovery (BundleDiscoveryDisabled)" {
  with_product_test_app(
    async fn(ws_dir, _user_cfg) {
      @fs.mkdir(
        "\{ws_dir}/docs",
        permission=0o755,
        recursive=true,
        allow_exist=true,
      )
      @fs.write_file(
        "\{ws_dir}/docs/index.md",
        "# Legacy Docs\n\nNo okf_version here.\n",
        create_mode=CreateOrTruncate,
      )
      @fs.write_file(
        "\{ws_dir}/mission-control.toml",
        "[workspace.discovery]\nokf-scan = false\n",
        create_mode=CreateOrTruncate,
      )
    },
    async fn(app, ws_ref, _ws_dir, _group) {
      let base_draft : @app.CreateProductDraft = {
        kind: Product,
        bundle_dir: "docs",
        document_path: "/product.md",
        bootstrap_bundle: true,
        title: "Legacy Product",
        description: None,
        component_kind: None,
        version: None,
        versioning_strategy: None,
        lifecycle: None,
        owner: None,
        suite: None,
        member_products: [],
        parent_product: None,
        repositories: [],
        tags: [],
        charter: None,
        requirements: [],
        connections: [],
        depends_on: [],
        attributes: [],
      }
      let r1 = app.save_product_resource({
        workspace: ws_ref,
        mode: Create(base_draft),
      })
      guard r1 is Refused(code=BundleIndexMissingVersion, ..) else {
        fail("expected BundleIndexMissingVersion, got \{@debug.to_string(r1)}")
      }
      let depth2 : @app.CreateProductDraft = {
        ..base_draft,
        bundle_dir: "kb/deep",
      }
      let r2 = app.save_product_resource({
        workspace: ws_ref,
        mode: Create(depth2),
      })
      guard r2 is Refused(code=BundleDiscoveryDisabled, ..) else {
        fail("expected BundleDiscoveryDisabled, got \{@debug.to_string(r2)}")
      }
    },
  )
}

///|
async test "sparse update preserves untouched keys, detects FingerprintConflict, and refuses invalid UTF-8 and mounted bundles" {
  with_product_test_app(
    async fn(ws_dir, user_cfg) {
      @fs.mkdir(
        "\{ws_dir}/kb/billing",
        permission=0o755,
        recursive=true,
        allow_exist=true,
      )
      @fs.write_file(
        "\{ws_dir}/kb/billing/index.md",
        "---\nokf_version: \"0.3\"\ntitle: Billing\n---\n",
        create_mode=CreateOrTruncate,
      )
      @fs.write_file(
        "\{ws_dir}/kb/billing/product.md",
        "---\ntype: Product\ntitle: Billing\nversion: \"1.0.0\"\n# keep comment\nx-editions:\n  - E3\n  - E5\ndepends_on:\n  - /other.md\n---\n\n## Charter\n\nOwns invoicing.\n\n## Custom Notes\n\nKeep me.\n",
        create_mode=CreateOrTruncate,
      )
      // Write an invalid-UTF-8 product file to verify raw-byte fingerprint parity + InvalidUtf8Encoding.
      let bad_bytes = Bytes::from_array([
        b'-', b'-', b'-', b'\n', b't', b'y', b'p', b'e', b':', b' ', b'P', b'r',
        b'o', b'd', b'u', b'c', b't', b'\n', b't', b'i', b't', b'l', b'e', b':',
        b' ', b'B', b'a', b'd', b'\n', b'-', b'-', b'-', b'\n', b'\xff', b'\xfe',
        b'\n',
      ])
      @fs.write_file(
        "\{ws_dir}/kb/billing/bad-utf8.md",
        bad_bytes,
        create_mode=CreateOrTruncate,
      )
      // Also mount a read-only external bundle.
      let ext_dir = "\{user_cfg}/ext-mount"
      @fs.mkdir(ext_dir, permission=0o755, recursive=true, allow_exist=true)
      @fs.write_file(
        "\{ext_dir}/index.md",
        "---\nokf_version: \"0.3\"\ntitle: Ext\n---\n",
        create_mode=CreateOrTruncate,
      )
      @fs.write_file(
        "\{ext_dir}/product.md",
        "---\ntype: Product\ntitle: External\n---\n\n## Charter\n\nMounted.\n",
        create_mode=CreateOrTruncate,
      )
      let escaped = ext_dir.replace_all(old="\\", new="\\\\")
      @fs.write_file(
        "\{user_cfg}/mission-control.toml",
        "[workspace.mounts.ext]\nkind = \"folder\"\nrole = \"knowledge-base\"\npath = \"\{escaped}\"\naccess = \"read-only\"\n",
        create_mode=CreateOrTruncate,
      )
    },
    async fn(app, ws_ref, ws_dir, group) {
      let initial = app.list_products(ws_ref)
      guard initial is Available(report) else { fail("expected Available") }
      let billing = report.products
        .iter()
        .find_first(p => p.title == "Billing")
        .unwrap()
      let fp1 = billing.document_fingerprint.unwrap()

      // 1. Sparse version-only update preserves comment, x-editions, depends_on, Custom Notes.
      let patch : @app.UpdateProductPatch = {
        ..@app.UpdateProductPatch::empty(
          bundle_label="kb/billing",
          document_path="/product.md",
          expected_fingerprint=fp1,
        ),
        version: Set("2.0.0"),
      }
      let r_ok = app.save_product_resource({
        workspace: ws_ref,
        mode: Update(patch),
      })
      guard r_ok is Applied(..) else {
        fail("expected Applied, got \{@debug.to_string(r_ok)}")
      }
      let updated_text = @fs.read_file("\{ws_dir}/kb/billing/product.md").text()
      assert_true(updated_text.contains("2.0.0"))
      assert_true(updated_text.contains("# keep comment"))
      assert_true(updated_text.contains("x-editions:"))
      assert_true(updated_text.contains("depends_on:"))
      assert_true(updated_text.contains("## Custom Notes"))

      // 2. Re-using stale fp1 triggers FingerprintConflict.
      let r_conflict = app.save_product_resource({
        workspace: ws_ref,
        mode: Update(patch),
      })
      guard r_conflict is FingerprintConflict(..) else {
        fail(
          "expected FingerprintConflict, got \{@debug.to_string(r_conflict)}",
        )
      }

      // 3. Invalid UTF-8 file has raw-byte fingerprint match and refuses with InvalidUtf8Encoding.
      let bad_prod = report.products
        .iter()
        .find_first(p => p.title == "Bad")
        .unwrap()
      let bad_fp = bad_prod.document_fingerprint.unwrap()
      let r_utf8 = app.save_product_resource({
        workspace: ws_ref,
        mode: Update({
          ..@app.UpdateProductPatch::empty(
            bundle_label="kb/billing",
            document_path="/bad-utf8.md",
            expected_fingerprint=bad_fp,
          ),
          version: Set("1.0.0"),
        }),
      })
      guard r_utf8 is Refused(code=InvalidUtf8Encoding, ..) else {
        fail("expected InvalidUtf8Encoding, got \{@debug.to_string(r_utf8)}")
      }

      // 4. Mounted read-only bundle refuses with ReadOnlySource.
      let ext_prod = report.products
        .iter()
        .find_first(p => p.title == "External")
        .unwrap()
      let r_ro = app.save_product_resource({
        workspace: ws_ref,
        mode: Update({
          ..@app.UpdateProductPatch::empty(
            bundle_label=ext_prod.bundle_label,
            document_path="/product.md",
            expected_fingerprint=ext_prod.document_fingerprint.unwrap(),
          ),
          version: Set("9.9.9"),
        }),
      })
      guard r_ro is Refused(code=ReadOnlySource, ..) else {
        fail("expected ReadOnlySource, got \{@debug.to_string(r_ro)}")
      }

      // 5. Worker boundary parity: preview_product_draft agrees in-process and in worker.
      let after = app.list_products(ws_ref)
      guard after is Available(after_rep) else { fail("expected Available") }
      let fresh_fp = after_rep.products
      .iter()
      .find_first(p => p.title == "Billing")
      .unwrap().document_fingerprint.unwrap()
      let preview_req : @app.PreviewProductDraftRequest = {
        workspace: ws_ref,
        mode: Update({
          ..@app.UpdateProductPatch::empty(
            bundle_label="kb/billing",
            document_path="/product.md",
            expected_fingerprint=fresh_fp,
          ),
          version: Set("3.0.0"),
        }),
        precondition: None,
      }
      let in_preview = app.preview_product_draft(preview_req)
      let driver = InMemoryPipeWorkerDriver::{
        group,
        app_version: app.version.to_string(),
        frame_limit: @core.FrameByteLimit::default(),
        next_pid: Ref(9501),
      }
      let pool = WorkerPool(
        group,
        driver as &WorkerDriver,
        app_version=app.version.to_string(),
      )
      app.worker_pool.val = Some(pool)
      let wk_preview = app.preview_product_draft(preview_req)
      assert_eq(wk_preview, in_preview)
      pool.shutdown()
    },
  )
}

///|
async test "archive and restore enforce RefuseIfActiveChildren, ChildSetChanged, Detach, Cascade, and preserve file path" {
  with_product_test_app(
    async fn(ws_dir, _user_cfg) {
      @fs.mkdir(
        "\{ws_dir}/kb/billing/api",
        permission=0o755,
        recursive=true,
        allow_exist=true,
      )
      @fs.write_file(
        "\{ws_dir}/kb/billing/index.md",
        "---\nokf_version: \"0.3\"\ntitle: Billing\n---\n",
        create_mode=CreateOrTruncate,
      )
      @fs.write_file(
        "\{ws_dir}/kb/billing/product.md",
        "---\ntype: Product\ntitle: Billing\n---\n\n## Charter\n\nInvoicing.\n",
        create_mode=CreateOrTruncate,
      )
      @fs.write_file(
        "\{ws_dir}/kb/billing/api/component.md",
        "---\ntype: Component\ntitle: Billing API\nproduct: /product.md\n---\n\n## Charter\n\nHTTP API.\n",
        create_mode=CreateOrTruncate,
      )
    },
    async fn(app, ws_ref, ws_dir, _group) {
      let initial = app.list_products(ws_ref)
      guard initial is Available(report) else { fail("expected Available") }
      let billing = report.products[0]
      let bfp = billing.document_fingerprint.unwrap()

      // 1. Default RefuseIfActiveChildren blocks and lists Billing API.
      let blocked = app.archive_product_resource({
        workspace: ws_ref,
        bundle_label: "kb/billing",
        document_path: "/product.md",
        expected_fingerprint: bfp,
        note: Some("Superseded"),
        children: RefuseIfActiveChildren,
      })
      guard blocked is BlockedByActiveChildren(children~) else {
        fail(
          "expected BlockedByActiveChildren, got \{@debug.to_string(blocked)}",
        )
      }
      assert_eq(children.length(), 1)
      assert_eq(children[0].title, "Billing API")

      // 2. Stale expected_children snapshot triggers ChildSetChanged.
      let stale_child : @app.ChildTargetSnapshot = {
        ..children[0],
        document_fingerprint: "fnv1a64:0000000000000000:0",
      }
      let changed = app.archive_product_resource({
        workspace: ws_ref,
        bundle_label: "kb/billing",
        document_path: "/product.md",
        expected_fingerprint: bfp,
        note: None,
        children: Cascade(expected_children=[stale_child]),
      })
      guard changed is ChildSetChanged(..) else {
        fail("expected ChildSetChanged, got \{@debug.to_string(changed)}")
      }

      // 3. Detach archives Billing in place and turns Billing API into standalone component.
      let detached = app.archive_product_resource({
        workspace: ws_ref,
        bundle_label: "kb/billing",
        document_path: "/product.md",
        expected_fingerprint: bfp,
        note: Some("Retired"),
        children: Detach(expected_children=children),
      })
      guard detached is Applied(report=after_detach, ..) else {
        fail("expected Applied, got \{@debug.to_string(detached)}")
      }
      assert_eq(after_detach.products.length(), 0)
      assert_eq(after_detach.archived_products.length(), 1)
      assert_eq(
        after_detach.archived_products[0].archived_note,
        Some("Retired"),
      )
      assert_eq(after_detach.standalone_components.length(), 1)
      assert_eq(after_detach.standalone_components[0].title, "Billing API")
      assert_true(@fs.exists("\{ws_dir}/kb/billing/product.md"))

      // 4. Restore from archive brings Billing back active.
      let arch_fp = after_detach.archived_products[0].document_fingerprint
      let restored = app.restore_product_resource({
        workspace: ws_ref,
        target: FromArchive(
          bundle_label="kb/billing",
          document_path="/product.md",
          expected_fingerprint=arch_fp,
        ),
      })
      guard restored is Applied(report=after_restore, ..) else {
        fail("expected Applied restore, got \{@debug.to_string(restored)}")
      }
      assert_eq(after_restore.products.length(), 1)
      assert_eq(after_restore.archived_products.length(), 0)
    },
  )
}

///|
async test "bootstrap refuses non-OKF index.md that only mentions okf_version in Markdown body" {
  with_product_test_app(
    async fn(ws_dir, _home) {
      @fs.mkdir(
        "\{ws_dir}/docs",
        permission=0o755,
        recursive=true,
        allow_exist=true,
      )
      @fs.write_file(
        "\{ws_dir}/docs/index.md",
        "# Docs\n\nExample frontmatter:\n\n```yaml\nokf_version: \"0.3\"\n```\n",
        create_mode=CreateOrTruncate,
      )
    },
    async fn(app, ws_ref, ws_dir, _group) {
      let reply = app.save_product_resource({
        workspace: ws_ref,
        mode: Create({
          kind: Product,
          bundle_dir: "docs",
          document_path: "/product.md",
          bootstrap_bundle: true,
          title: "Docs Product",
          description: None,
          component_kind: None,
          version: None,
          versioning_strategy: None,
          lifecycle: None,
          owner: None,
          suite: None,
          member_products: [],
          parent_product: None,
          repositories: [],
          tags: [],
          charter: None,
          requirements: [],
          connections: [],
          depends_on: [],
          attributes: [],
        }),
      })
      guard reply is Refused(code=BundleIndexMissingVersion, ..) else {
        fail(
          "expected BundleIndexMissingVersion, got \{@debug.to_string(reply)}",
        )
      }
      assert_false(@fs.exists("\{ws_dir}/docs/product.md"))
    },
  )
}

///|
async test "An edit, archive, restore and bin keep the type line of a declared subtype" {
  let suite_text = "---\n# The contract covers this suite.\ntype: 'Enterprise Suite' # our own type\ntitle: Acme Office\nowner: it\n---\n\n## Charter\n\nOffice work.\n"
  let type_line = "type: 'Enterprise Suite' # our own type\n"
  with_product_test_app(
    async fn(ws_dir, _) {
      write_workspace_file(
        ws_dir, ".mission-control/dictionary/types.ttl", suite_types_ttl,
      )
      write_workspace_file(
        ws_dir, "kb/index.md", "---\nokf_version: \"0.3\"\ntitle: Catalog\n---\n",
      )
      write_workspace_file(ws_dir, "kb/suite.md", suite_text)
    },
    async fn(app, ws_ref, ws_dir, _) {
      let path = "\{ws_dir}/kb/suite.md"
      let text = async fn() -> String { @fs.read_file(path).text() }
      let applied = fn(
        result : @app.ProductMutationReply,
      ) -> @app.ProductsReport raise {
        guard result is Applied(report~, ..) else {
          fail("expected Applied, got \{@debug.to_string(result)}")
        }
        report
      }
      let label = (declared : @app.DeclaredType?) => declared.map(t => t.label)
      guard app.list_products(ws_ref) is Available(listed) else {
        fail("expected a report")
      }
      assert_eq(listed.products[0].kind, Suite)
      // 1. An edit changes only the line of the owner.
      let edited = applied(
        app.save_product_resource({
          workspace: ws_ref,
          mode: Update({
            ..@app.UpdateProductPatch::empty(
              bundle_label="kb",
              document_path="/suite.md",
              expected_fingerprint=listed.products[0].document_fingerprint.unwrap(),
            ),
            owner: Set("platform"),
          }),
        }),
      )
      let edited_text = text()
      assert_eq(
        edited_text,
        suite_text.replace_all(old="owner: it", new="owner: platform"),
      )
      assert_eq(
        label(edited.products[0].declared_type),
        Some("Enterprise Suite"),
      )
      // 2. The archived entry has the built-in kind and the exact type.
      let archived = applied(
        app.archive_product_resource({
          workspace: ws_ref,
          bundle_label: "kb",
          document_path: "/suite.md",
          expected_fingerprint: edited.products[0].document_fingerprint.unwrap(),
          note: None,
          children: RefuseIfActiveChildren,
        }),
      )
      assert_true(text().contains(type_line))
      let old = archived.archived_products[0]
      assert_eq(old.kind, Suite)
      assert_eq(label(old.declared_type), Some("Enterprise Suite"))
      // 3. A restore gives the bytes before the archive.
      let restored = applied(
        app.restore_product_resource({
          workspace: ws_ref,
          target: FromArchive(
            bundle_label="kb",
            document_path="/suite.md",
            expected_fingerprint=old.document_fingerprint,
          ),
        }),
      )
      assert_eq(text(), edited_text)
      // 4. The bin has the built-in kind, and a recovery gives the same bytes.
      let binned = applied(
        app.bin_product_resource({
          workspace: ws_ref,
          bundle_label: "kb",
          document_path: "/suite.md",
          expected_fingerprint: restored.products[0].document_fingerprint.unwrap(),
          children: RefuseIfActiveChildren,
        }),
      )
      assert_false(@fs.exists(path))
      assert_eq(binned.trashed_items[0].kind, Suite)
      let recovered = applied(
        app.restore_product_resource({
          workspace: ws_ref,
          target: FromTrash(entry_id=binned.trashed_items[0].id),
        }),
      )
      assert_eq(text(), edited_text)
      assert_eq(
        label(recovered.products[0].declared_type),
        Some("Enterprise Suite"),
      )
    },
  )
}
