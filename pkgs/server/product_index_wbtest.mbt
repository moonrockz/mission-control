///|
async test "pooled Studio preview returns only the public draft and checks the Assist destination" {
  with_product_test_app((_, _) => (), (app, ws, dir, group) => {
    let draft = @app.setup_product_draft(
      "Checkout",
      Some("Deterministic checkout service."),
      "kb/checkout",
      "/product.md",
      None,
    )
    let binding = app.capture_workspace_binding_stamp(
      ws,
      app.resolve_workspace_root(ws),
    )
    let request : @app.PreviewProductDraftRequest = {
      workspace: ws,
      mode: Create(draft),
      precondition: Some({
        binding,
        destination: CreateDestination(
          bundle_dir=draft.bundle_dir,
          document_path=draft.document_path,
          bootstrap_bundle=draft.bootstrap_bundle,
          bundle_exists=false,
          document_exists=false,
        ),
      }),
    }
    let expected = app.preview_product_draft(request)
    guard expected is Available(..) else { fail(@debug.to_string(expected)) }
    let driver = InMemoryPipeWorkerDriver::{
      group,
      app_version: app.version.to_string(),
      frame_limit: @core.FrameByteLimit::default(),
      next_pid: Ref(9502),
    }
    let pool = WorkerPool(
      group,
      driver as &WorkerDriver,
      app_version=app.version.to_string(),
    )
    app.worker_pool.val = Some(pool)
    defer @async.protect_from_cancel(() => pool.shutdown())
    let command = @app.preview_product_draft.name()
    let raw = app.call(command, request.to_json())
    let spawned = driver.next_pid.val > 9502
    let reply : @app.ProductDraftPreview = @json.from_json(raw)
    let wrote_index = @fs.exists("\{dir}/kb/checkout/index.md")
    let changed = {
      ..request,
      mode: Create({ ..draft, bundle_dir: "kb/other", }),
    }
    let refused : @app.ProductDraftPreview = @json.from_json(
      app.call(command, changed.to_json()),
    )
    @expect.expect_all(s => {
      s.expect(spawned).to_equal(true)
      s.expect(raw).to_equal(expected.to_json())
      s.expect(reply).to_equal(expected)
      s.expect(wrote_index).to_equal(false)
      s.expect(refused is Unavailable(_)).to_equal(true)
    })
  })
}

///|
async test "Moonbase passes strict product validation immediately after creation" {
  with_product_test_app((_, _) => (), (app, ws, dir, _) => {
    let draft = {
      ..@app.setup_product_draft(
        "Moonbase",
        Some("A mission control center."),
        ".",
        "/products/moonbase/product.md",
        None,
      ),
      charter: Some(
        Inline(
          preamble="Plan each mission.",
          why_it_exists=Some("Keep the crew informed."),
          who_it_serves=Some("The crew."),
          what_it_does_not_do=Some("Pilot a spacecraft."),
        ),
      ),
    }
    let preview = app.preview_product_draft({
      workspace: ws,
      mode: Create(draft),
      precondition: None,
    })
    guard preview is Available(markdown~, findings~, additional_files~, ..) else {
      fail("Expected Moonbase preview")
    }
    let request : @app.SaveProductResourceRequest = {
      workspace: ws,
      mode: Create(draft),
    }
    let reply = app.save_product_resource(request)
    guard reply is Applied(written_files~, ..) else {
      fail("Expected Moonbase, got \{@debug.to_string(reply)}")
    }
    let index = @fs.read_file("\{dir}/index.md").text()
    let product = @fs.read_file("\{dir}/products/moonbase/product.md").text()
    let profile : &@knowledge.Profile = @product.ProductProfile()
    let knowledge = @knowledge.discover(
      @okf.DocumentSet::of_texts([
        ("index.md", index),
        ("products/moonbase/product.md", product),
      ]),
      profiles=[profile],
    )
    let report = @knowledge.validate(
      knowledge,
      [],
      @okf.FixedClock(@okf.Instant::of_millis(0L)),
      profiles=[profile],
    )
    let entries = knowledge.bundles()[0]
      .root_index()
      .unwrap()
      .index_model()
      .entries()
    @expect.expect(entries.length()).to_equal(1)
    let repeat = app.save_product_resource(request)
    let after = @fs.read_file("\{dir}/index.md").text()
    @expect.expect_all(s => {
      s.expect(additional_files).to_equal(["index.md"])
      s.expect(findings.is_empty()).to_equal(true)
      s.expect(written_files.contains("index.md")).to_equal(true)
      s.expect(product).to_equal(markdown)
      s.expect(entries[0].text).to_equal("Moonbase")
      s.expect(entries[0].destination).to_equal("products/moonbase/product.md")
      s.expect(entries[0].description).to_equal(draft.description)
      s.expect(report.fails(strict=true)).to_equal(false)
      s.expect(repeat is Refused(code=AlreadyExists, ..)).to_equal(true)
      s.expect(after).to_equal(index)
    })
  })
}

///|
async test "setup reviews the full index, preserves prose and refuses an intervening edit" {
  let before = "---\r\nokf_version: \"0.3\"\r\ntitle: Docs\r\n---\r\n\r\n# Docs\r\n\r\n* [Other](other.md)\r\n\r\nRead [Moonbase](products/moonbase/product.md)."
  with_product_test_app(
    (dir, _) => @fs.write_file("\{dir}/index.md", before, create_mode=CreateNew),
    (app, ws, dir, _) => {
      let draft = @app.setup_product_draft(
        "Moonbase",
        None,
        "products/moonbase",
        "/product.md",
        None,
      )
      let review = app.review_product(
        ws,
        draft,
        None,
        @app.AssociationCatalog::empty(),
      )
      guard review.preview is Available(additional_files~, target_path~, ..) &&
        review.index_text is Some(index) else {
        fail("Expected the existing index in setup review")
      }
      let path = "\{dir}/index.md"
      let edited = before + "\r\nAnother edit."
      @fs.write_file(path, edited, create_mode=CreateOrTruncate)
      try app.create_reviewed_product(ws, review) catch {
        Refusal(_) => ()
      } noraise {
        _ => fail("Expected stale review refusal")
      }
      let preserved = @fs.read_file(path).text()
      let created = @fs.exists("\{dir}/products/moonbase/product.md")
      let fresh = app.review_product(
        ws,
        draft,
        None,
        @app.AssociationCatalog::empty(),
      )
      ignore(app.create_reviewed_product(ws, fresh))
      let saved = @fs.read_file(path).text()
      let set = @okf.DocumentSet::of_texts([("index.md", saved)])
      let entries = @okf.load_bundle(set)
        .root_index()
        .unwrap()
        .index_model()
        .entries()
      @expect.expect(entries.length()).to_equal(2)
      @expect.expect_all(s => {
        s.expect(additional_files).to_equal(["index.md"])
        s.expect(target_path).to_equal("/products/moonbase/product.md")
        s.expect(index.has_prefix(before)).to_equal(true)
        s.expect(preserved).to_equal(edited)
        s.expect(created).to_equal(false)
        s.expect(fresh.index_text).to_equal(Some(saved))
        s.expect(saved.has_prefix(edited)).to_equal(true)
        s
        .expect(entries[1].destination)
        .to_equal("products/moonbase/product.md")
        s.expect(entries[1].description).to_equal(None)
      })
    },
  )
}

///|
async test "an unclosed code fence refuses preview and save without changing the index" {
  for fence in ["```", "~~~"] {
    let before = "---\nokf_version: \"0.3\"\n---\n\n# Docs\n\n\{fence}md\nExample\n"
    with_product_test_app(
      (dir, _) => {
        @fs.write_file("\{dir}/index.md", before, create_mode=CreateNew)
      },
      (app, ws, dir, _) => {
        let draft = @app.setup_product_draft(
          "Moonbase",
          None,
          ".",
          "/product.md",
          None,
        )
        let preview = app.preview_product_draft({
          workspace: ws,
          mode: Create(draft),
          precondition: None,
        })
        let result = app.save_product_resource({
          workspace: ws,
          mode: Create(draft),
        })
        let after = @fs.read_file("\{dir}/index.md").text()
        let exists = @fs.exists("\{dir}/product.md")
        @expect.expect_all(s => {
          s.expect(preview is Unavailable(_)).to_equal(true)
          s.expect(result is Refused(code=InvalidPath, ..)).to_equal(true)
          s.expect(after).to_equal(before)
          s.expect(exists).to_equal(false)
        })
      },
    )
  }
}

///|
async test "a parsed entry for the normalized target prevents a second link" {
  let before = "---\nokf_version: \"0.3\"\n---\n\n* [Moonbase](./a%20b%23%25%28x%29.md)\n"
  with_product_test_app(
    (dir, _) => @fs.write_file("\{dir}/index.md", before, create_mode=CreateNew),
    (app, ws, dir, _) => {
      let draft = @app.setup_product_draft(
        "Moonbase",
        None,
        ".",
        "/a b#%(x).md",
        None,
      )
      let reply = app.save_product_resource({
        workspace: ws,
        mode: Create(draft),
      })
      guard reply is Applied(written_files~, ..) else {
        fail("Expected product save")
      }
      let index = @fs.read_file("\{dir}/index.md").text()
      @expect.expect_all(s => {
        s.expect(index).to_equal(before)
        s.expect(written_files).to_equal(["a b#%(x).md"])
      })
    },
  )
}

///|
async test "an index conflict rolls back the product and suite edits, leaving the other writer's index" {
  with_product_test_app((_, _) => (), (_, _, dir, _) => {
    let root = @core.FolderPath(dir, machine_platform())
    let index = @core.AuthoringRelPath("index.md", machine_platform())
    let product = @core.AuthoringRelPath("product.md", machine_platform())
    let suite = @core.AuthoringRelPath("suite.md", machine_platform())
    @fs.write_file(
      "\{dir}/index.md",
      "Someone else's index",
      create_mode=CreateNew,
    )
    @fs.write_file("\{dir}/suite.md", "Old suite", create_mode=CreateNew)
    let result = apply_product_creation(
      root,
      root,
      [(product, b"Product")],
      [{ path: suite, original: b"Old suite", replacement: b"Edited suite", }],
      ExistingIndex(
        index,
        original="Expected index",
        replacement=Some("Edited index"),
      ),
    )
    let after = @fs.read_file("\{dir}/index.md").text()
    let restored = @fs.read_file("\{dir}/suite.md").text()
    let exists = @fs.exists("\{dir}/product.md")
    @expect.expect_all(s => {
      s.expect(result is Err((InvalidPath, _))).to_equal(true)
      s.expect(after).to_equal("Someone else's index")
      s.expect(restored).to_equal("Old suite")
      s.expect(exists).to_equal(false)
    })
  })
}

///|
async test "the index size limit counts UTF-8 bytes, including the appended entry" {
  with_product_test_app((_, _) => (), (app, ws, dir, _) => {
    let root = @core.FolderPath(dir, machine_platform())
    let (_, loaded, _) = app.load_products_under_lock(ws.workspace, root)
    let draft = @app.setup_product_draft(
      "Moonbase",
      Some("é"),
      ".",
      "/product.md",
      None,
    )
    guard @core.plan_product_creation(loaded, draft) is Ok(sample) else {
      fail("Expected an index")
    }
    let limit = @core.ReadLimit::standard().bytes()
    let padding = limit -
      @utf8.encode(sample.index.review_text().unwrap()).length()
    let full = "é" + "a".repeat(padding)
    guard @core.plan_product_creation(loaded, {
        ..draft,
        description: Some(full),
      })
      is Ok(plan) else {
      fail("Expected an index exactly at the discovery limit")
    }
    let oversized = { ..draft, description: Some(full + "a"), }
    let reply = app.save_product_resource({
      workspace: ws,
      mode: Create(oversized),
    })
    let created = @fs.exists("\{dir}/index.md") ||
      @fs.exists("\{dir}/product.md")
    @expect.expect_all(s => {
      s
      .expect(@utf8.encode(plan.index.review_text().unwrap()).length())
      .to_equal(limit)
      s.expect(reply is Refused(code=InvalidPath, ..)).to_equal(true)
      s.expect(created).to_equal(false)
    })
  })
}

///|
async test "creating a suite with a repeated member edits the member once" {
  with_product_test_app(
    (dir, _) => {
      @fs.write_file(
        "\{dir}/index.md",
        "---\nokf_version: \"0.3\"\n---\n",
        create_mode=CreateNew,
      )
      @fs.write_file(
        "\{dir}/product.md",
        "---\ntype: Product\ntitle: Moonbase\n---\n",
        create_mode=CreateNew,
      )
    },
    (app, ws, _, _) => {
      let moonbase : @app.ProductRef = {
        title: "Moonbase",
        bundle_label: ".",
        document_path: "/product.md",
      }
      let draft = {
        ..@app.setup_product_draft("Missions", None, ".", "/suite.md", None),
        kind: Suite,
        member_products: [moonbase, moonbase],
      }
      let result = app.save_product_resource({
        workspace: ws,
        mode: Create(draft),
      })
      guard result is Applied(written_files~, ..) else {
        fail("Expected suite save, got \{@debug.to_string(result)}")
      }
      @expect.expect(
        written_files.iter().filter(p => p == "product.md").count(),
      ).to_equal(1)
    },
  )
}

///|
async test "a late exclusive create conflict removes only the new index" {
  with_product_test_app((_, _) => (), (_, _, dir, _) => {
    let root = @core.FolderPath(dir, machine_platform())
    let index = @core.AuthoringRelPath("index.md", machine_platform())
    let product = @core.AuthoringRelPath("product.md", machine_platform())
    @fs.write_file("\{dir}/product.md", "Keep me", create_mode=CreateNew)
    let result = apply_product_creation(
      root,
      root,
      [(index, b"New index"), (product, b"New product")],
      [],
      NewIndex(index, "New index"),
    )
    // A cleanup retry must not remove a file edited by another writer.
    undo_created_product_file(root, product, b"New product")
    let after = @fs.read_file("\{dir}/product.md").text()
    let exists = @fs.exists("\{dir}/index.md")
    @expect.expect_all(s => {
      s.expect(result is Err((AlreadyExists, _))).to_equal(true)
      s.expect(after).to_equal("Keep me")
      s.expect(exists).to_equal(false)
    })
  })
}
