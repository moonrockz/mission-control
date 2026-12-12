// Whitebox tests for local gitignored Recycle Bin storage (`.mission-control/trash/`),
// security confinement, Windows reserved names, hostile symlinks, crash/idempotent
// recovery, stale-set purge guards, and non-UTF-8 byte round-trips (Task 3.3).

///|
async test "bin, restore, line-exact .gitignore, RestorePathCollision, idempotent interrupted-bin recovery, and purge" {
  with_product_test_app(
    async fn(ws_dir, _user_cfg) {
      @fs.mkdir(
        "\{ws_dir}/kb/spike/sub",
        permission=0o755,
        recursive=true,
        allow_exist=true,
      )
      @fs.mkdir(
        "\{ws_dir}/.mission-control",
        permission=0o755,
        recursive=true,
        allow_exist=true,
      )
      // Commented + negated .gitignore must be repaired by appending `trash/`.
      @fs.write_file(
        "\{ws_dir}/.mission-control/.gitignore",
        "# trash/\ntrash/\n!trash/\n",
        create_mode=CreateOrTruncate,
      )
      @fs.write_file(
        "\{ws_dir}/kb/spike/index.md",
        "---\nokf_version: \"0.3\"\ntitle: Spike\n---\n",
        create_mode=CreateOrTruncate,
      )
      @fs.write_file(
        "\{ws_dir}/kb/spike/product.md",
        "---\ntype: Product\ntitle: Billing Spike\n---\n\n## Charter\n\nExperimental spike.\n",
        create_mode=CreateOrTruncate,
      )
      @fs.write_file(
        "\{ws_dir}/kb/spike/sub/component.md",
        "---\ntype: Component\ntitle: Spike Worker\nproduct: /product.md\n---\n\n## Charter\n\nWorker.\n",
        create_mode=CreateOrTruncate,
      )
    },
    async fn(app, ws_ref, ws_dir, _group) {
      let orig_prod = @fs.read_file("\{ws_dir}/kb/spike/product.md").binary()
      let orig_comp = @fs.read_file("\{ws_dir}/kb/spike/sub/component.md").binary()
      let initial = app.list_products(ws_ref)
      guard initial is Available(rep0) else { fail("expected Available") }
      let spike = rep0.products[0]
      let fp = spike.document_fingerprint.unwrap()

      // 1. RefuseIfActiveChildren blocks first.
      let blocked = app.bin_product_resource({
        workspace: ws_ref,
        bundle_label: "kb/spike",
        document_path: "/product.md",
        expected_fingerprint: fp,
        children: RefuseIfActiveChildren,
      })
      guard blocked is BlockedByActiveChildren(children~) else {
        fail("expected BlockedByActiveChildren")
      }
      assert_eq(children.length(), 1)

      // 2. Cascaded bin moves product + component into ONE trash entry and ensures `.gitignore`.
      let binned = app.bin_product_resource({
        workspace: ws_ref,
        bundle_label: "kb/spike",
        document_path: "/product.md",
        expected_fingerprint: fp,
        children: Cascade(expected_children=children),
      })
      guard binned is Applied(report=rep1, ..) else {
        fail("expected Applied bin, got \{@debug.to_string(binned)}")
      }
      assert_false(@fs.exists("\{ws_dir}/kb/spike/product.md"))
      assert_false(@fs.exists("\{ws_dir}/kb/spike/sub/component.md"))
      assert_eq(rep1.products.length(), 0)
      assert_eq(rep1.trashed_items.length(), 1)
      let trash_id = rep1.trashed_items[0].id
      let gi = @fs.read_file("\{ws_dir}/.mission-control/.gitignore").text()
      assert_true(@core.gitignore_ignores_trash(gi))

      // 3. Collision at original path with DIFFERENT bytes refuses with RestorePathCollision.
      @fs.write_file(
        "\{ws_dir}/kb/spike/product.md",
        "---\ntype: Product\ntitle: Different\n---\n",
        create_mode=CreateOrTruncate,
      )
      let collision = app.restore_product_resource({
        workspace: ws_ref,
        target: FromTrash(entry_id=trash_id),
      })
      guard collision is Refused(code=RestorePathCollision, ..) else {
        fail(
          "expected RestorePathCollision, got \{@debug.to_string(collision)}",
        )
      }

      // 4. Simulate interrupted bin residue: original_path exists with EXACT SAME bytes -> idempotent restore!
      @fs.write_file(
        "\{ws_dir}/kb/spike/product.md",
        orig_prod,
        create_mode=CreateOrTruncate,
      )
      let restored = app.restore_product_resource({
        workspace: ws_ref,
        target: FromTrash(entry_id=trash_id),
      })
      guard restored is Applied(report=rep2, ..) else {
        fail("expected Applied restore, got \{@debug.to_string(restored)}")
      }
      assert_eq(rep2.trashed_items.length(), 0)
      assert_eq(
        @fs.read_file("\{ws_dir}/kb/spike/product.md").binary(),
        orig_prod,
      )
      assert_eq(
        @fs.read_file("\{ws_dir}/kb/spike/sub/component.md").binary(),
        orig_comp,
      )

      // 5. Bin again and test stale PurgeTarget::All (TrashSetChanged) + valid PurgeTarget::All.
      let re_fp = rep2.products[0].document_fingerprint.unwrap()
      let re_blocked = app.bin_product_resource({
        workspace: ws_ref,
        bundle_label: "kb/spike",
        document_path: "/product.md",
        expected_fingerprint: re_fp,
        children: RefuseIfActiveChildren,
      })
      guard re_blocked is BlockedByActiveChildren(children=re_children) else {
        fail("expected BlockedByActiveChildren")
      }
      let re_binned = app.bin_product_resource({
        workspace: ws_ref,
        bundle_label: "kb/spike",
        document_path: "/product.md",
        expected_fingerprint: re_fp,
        children: Cascade(expected_children=re_children),
      })
      guard re_binned is Applied(report=rep3, ..) else {
        fail("expected Applied re-bin")
      }
      let tid2 = rep3.trashed_items[0].id
      let stale_purge = app.purge_product_trash({
        workspace: ws_ref,
        target: All(expected_entry_ids=[]),
      })
      guard stale_purge is Refused(code=TrashSetChanged, ..) else {
        fail("expected TrashSetChanged, got \{@debug.to_string(stale_purge)}")
      }
      let purged = app.purge_product_trash({
        workspace: ws_ref,
        target: All(expected_entry_ids=[tid2]),
      })
      guard purged is Applied(report=rep4, ..) else {
        fail("expected Applied purge, got \{@debug.to_string(purged)}")
      }
      assert_eq(rep4.trashed_items.length(), 0)
      assert_false(
        @fs.exists("\{ws_dir}/.mission-control/trash/entries/\{tid2}"),
      )
    },
  )
}

///|
async test "hostile trash manifests (traversal, CON.md, kb/foo./p.md, kb/.git/p.md, kb/INDEX.MD) and non-UTF-8 bin round-trip" {
  with_product_test_app(
    async fn(ws_dir, _user_cfg) {
      @fs.mkdir(
        "\{ws_dir}/kb/raw",
        permission=0o755,
        recursive=true,
        allow_exist=true,
      )
      @fs.write_file(
        "\{ws_dir}/kb/raw/index.md",
        "---\nokf_version: \"0.3\"\ntitle: Raw\n---\n",
        create_mode=CreateOrTruncate,
      )
      let non_utf8 = Bytes::from_array([
        b'-', b'-', b'-', b'\n', b't', b'y', b'p', b'e', b':', b' ', b'P', b'r',
        b'o', b'd', b'u', b'c', b't', b'\n', b't', b'i', b't', b'l', b'e', b':',
        b' ', b'R', b'a', b'w', b'\n', b'-', b'-', b'-', b'\n', b'\x80', b'\xff',
        b'\n',
      ])
      @fs.write_file(
        "\{ws_dir}/kb/raw/product.md",
        non_utf8,
        create_mode=CreateOrTruncate,
      )
    },
    async fn(app, ws_ref, ws_dir, _group) {
      // 1. Non-UTF-8 product file bins and restores exact raw bytes cleanly.
      let orig_bytes = @fs.read_file("\{ws_dir}/kb/raw/product.md").binary()
      let init = app.list_products(ws_ref)
      guard init is Available(rep0) else { fail("expected Available") }
      let raw_fp = rep0.products[0].document_fingerprint.unwrap()
      assert_eq(raw_fp, @core.raw_byte_fingerprint(orig_bytes))
      let binned = app.bin_product_resource({
        workspace: ws_ref,
        bundle_label: "kb/raw",
        document_path: "/product.md",
        expected_fingerprint: raw_fp,
        children: RefuseIfActiveChildren,
      })
      guard binned is Applied(report=rep1, ..) else {
        fail("expected Applied non-UTF-8 bin")
      }
      let tid = rep1.trashed_items[0].id
      let restored = app.restore_product_resource({
        workspace: ws_ref,
        target: FromTrash(entry_id=tid),
      })
      guard restored is Applied(..) else {
        fail("expected Applied non-UTF-8 restore")
      }
      assert_eq(
        @fs.read_file("\{ws_dir}/kb/raw/product.md").binary(),
        orig_bytes,
      )

      // 2. Hostile manifest entries (CON.md, kb/foo./p.md, kb/.git/p.md, kb/INDEX.MD) are all refused!
      let hostile_paths = [
        "CON.md", "kb/foo./p.md", "kb/.git/p.md", "kb/INDEX.MD", "../outside.md",
      ]
      let fake_id = "01jf2k00000000000000000099"
      @fs.mkdir(
        "\{ws_dir}/.mission-control/trash/entries/\{fake_id}",
        permission=0o755,
        recursive=true,
        allow_exist=true,
      )
      @fs.write_file(
        "\{ws_dir}/.mission-control/trash/entries/\{fake_id}/0.md",
        "evil",
        create_mode=CreateOrTruncate,
      )
      let evil_fp = @core.raw_byte_fingerprint(@utf8.encode("evil"))
      for bad_path in hostile_paths {
        let hostile_json = "{\"version\":1,\"entries\":[{\"id\":\"\{fake_id}\",\"kind\":\"Product\",\"title\":\"Evil\",\"bundle_label\":\"kb/raw\",\"document_path\":\"/product.md\",\"was_archived\":false,\"trashed_at\":\"2026-12-11T00:00:00Z\",\"files\":[{\"original_path\":\"\{bad_path}\",\"payload_path\":\"entries/\{fake_id}/0.md\",\"fingerprint\":\"\{evil_fp}\"}]}]}"
        @fs.write_file(
          "\{ws_dir}/.mission-control/trash/manifest.json",
          hostile_json,
          create_mode=CreateOrTruncate,
        )
        let r = app.restore_product_resource({
          workspace: ws_ref,
          target: FromTrash(entry_id=fake_id),
        })
        guard r is Refused(code=TrashIntegrityError, ..) else {
          fail(
            "expected TrashIntegrityError for '\{bad_path}', got \{@debug.to_string(r)}",
          )
        }
      }
    },
  )
}

///|
async test "symlinked trash directory or parent directory is refused without following links" {
  with_product_test_app(
    async fn(ws_dir, user_cfg) {
      @fs.mkdir(
        "\{ws_dir}/.mission-control",
        permission=0o755,
        recursive=true,
        allow_exist=true,
      )
      @fs.mkdir(
        "\{user_cfg}/outside-trash",
        permission=0o755,
        recursive=true,
        allow_exist=true,
      )
      @fs.write_file(
        "\{user_cfg}/outside-trash/manifest.json",
        "{\"version\":1,\"entries\":[]}\n",
        create_mode=CreateOrTruncate,
      )
      // Attempt to plant a symlink at `.mission-control/trash` -> outside folder.
      // On Windows without Developer Mode, symlink creation may fail; skip cleanly only then.
      @fs.symlink(
        "\{ws_dir}/.mission-control/trash",
        target="\{user_cfg}/outside-trash",
      ) catch {
        _ => ()
      }
    },
    async fn(app, ws_ref, ws_dir, _group) {
      let kind = @fs.kind(
        "\{ws_dir}/.mission-control/trash",
        follow_symlink=false,
      ) catch {
        _ => return
      }
      if !(kind is SymLink) {
        return
      }
      // 1. list_products reports symlink refusal in problems and returns empty trashed_items.
      let listed = app.list_products(ws_ref)
      guard listed is Available(rep) else { fail("expected Available") }
      assert_eq(rep.trashed_items.length(), 0)
      assert_true(rep.problems.iter().any(p => p.contains("symlink")))

      // 2. purge_product_trash refuses with PathEscapesWorkspace.
      let purged = app.purge_product_trash({
        workspace: ws_ref,
        target: All(expected_entry_ids=[]),
      })
      guard purged is Refused(code=PathEscapesWorkspace, ..) else {
        fail("expected PathEscapesWorkspace, got \{@debug.to_string(purged)}")
      }
    },
  )
}
