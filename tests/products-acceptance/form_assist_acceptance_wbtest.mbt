// Acceptance tests for `add-studio-form-assist` Tasks 3.5 & 3.6 (`CHECK-1` and
// conditional `preview_product_draft` preconditions) against real temporary
// workspaces on disk with checkout, `.git`, and mount snapshot verification.

///|
async fn fa_snapshot_dir(root : String) -> Array[(String, Int32)] {
  let acc : Array[(String, Int32)] = []
  async fn walk(dir : String, prefix : String) -> Unit {
    let entries = @fs.readdir(dir) catch { _ => return }
    entries.sort()
    for name in entries {
      let full = "\{dir}/\{name}"
      let rel = if prefix.is_empty() { name } else { "\{prefix}/\{name}" }
      let kind = @fs.kind(full) catch { _ => continue }
      match kind {
        Directory => {
          acc.push(("\{rel}/", 0))
          walk(full, rel)
        }
        Regular => {
          let bytes = @fs.read_file(full).binary() catch {
            _ => Bytes::make(0, b'\x00')
          }
          acc.push((rel, bytes.length()))
        }
        _ => acc.push((rel, -1))
      }
    }
  }
  walk(root, "")
  acc
}

///|
async test "Tasks 3.5 & 3.6: CHECK-1 workspace overrides, additional files, conditional previews, and zero checkout/mount writes" {
  with_workspace(async fn(ws) {
    // Prepare workspace with mount, workspace rule override, and an existing product.
    write_text(
      ws.mount_dir,
      "index.md",
      "---\ntitle: Shared Mount\nokf_version: \"0.3\"\n---\n# Shared Mount\n",
    )
    // Escape Windows separators so the TOML parser also reads the severity override.
    let mount_path = ws.mount_dir.to_string().replace_all(old="\\", new="\\\\")
    write_text(
      ws.root,
      "mission-control.toml",
      "[[mounts]]\nname = \"shared\"\npath = \"\{mount_path}\"\n\n[kb.severity]\n\"version-strategy-mismatch\" = \"error\"\n",
    )
    write_text(
      ws.root,
      "kb/existing/index.md",
      "---\ntitle: Existing\nokf_version: \"0.3\"\n---\n# Existing\n",
    )
    write_text(
      ws.root,
      "kb/existing/product.md",
      "---\ntitle: Existing Product\ntype: Product\ndescription: Already described.\n---\n# Existing Product\n\n## Charter\n\nExisting charter.\n",
    )

    let (server, ws_ref) = ensure_registered(ws)
    let root_before = fa_snapshot_dir(ws.root.to_string())
    let mount_before = fa_snapshot_dir(ws.mount_dir.to_string())

    // 1. Preview a create draft with bootstrap + linked charter + scaffolded requirements
    //    AND verify workspace rule override (`version-strategy-mismatch` -> Error) is honored!
    let mismatch_version_draft : @app.CreateProductDraft = {
      kind: Product,
      bundle_dir: "kb/new-prod",
      document_path: "/product.md",
      bootstrap_bundle: true,
      title: "New Product",
      description: Some("Verified product description."),
      component_kind: None,
      version: Some("not-a-semver"),
      versioning_strategy: Some(SemVer),
      lifecycle: Some(Experimental),
      owner: Some("core-team"),
      suite: None,
      member_products: [],
      parent_product: None,
      repositories: [],
      tags: ["core"],
      charter: Some(Linked(path="/charter.md", create_if_missing=true)),
      requirements: [
        ScaffoldNew(
          title="Core Requirements",
          path="/requirements/core.md",
          version=Some("0.1.0"),
          date=Some("2026-12-13"),
          status=Some("draft"),
        ),
      ],
      connections: [],
      depends_on: [],
      attributes: [],
    }
    let p_override = server.call(@app.preview_product_draft, {
      workspace: ws_ref,
      mode: Create(mismatch_version_draft),
      precondition: None,
    })
    guard p_override is Available(additional_files~, findings~, ..) else {
      fail("expected Available preview for create draft")
    }
    assert_true(additional_files.contains("kb/new-prod/index.md"))
    assert_true(additional_files.contains("kb/new-prod/charter.md"))
    assert_true(additional_files.contains("kb/new-prod/requirements/core.md"))
    assert_true(
      findings
      .iter()
      .any(f => f.rule == "version-strategy-mismatch" && f.severity is Error),
    )

    // Providing valid SemVer clears the workspace-overridden blocking error!
    let ok_draft = { ..mismatch_version_draft, version: Some("0.1.0"), }
    let p_ok = server.call(@app.preview_product_draft, {
      workspace: ws_ref,
      mode: Create(ok_draft),
      precondition: None,
    })
    guard p_ok is Available(findings=ok_findings, ..) else {
      fail("expected Available preview with description")
    }
    assert_false(ok_findings.iter().any(f => f.severity is Error))

    // Zero writes to checkout or mount during previews!
    assert_eq(fa_snapshot_dir(ws.root.to_string()), root_before)
    assert_eq(fa_snapshot_dir(ws.mount_dir.to_string()), mount_before)

    // 2. Conditional precondition on create (both selected & deselected destinations)
    //    and edit (fresh succeeds, stale raw file on disk fails closed!).
    let binding : @app.WorkspaceBindingStamp = {
      project: ws_ref.project,
      workspace: ws_ref.workspace,
      registered_root: ws.root.to_string(),
      physical_root: ws.root.to_string(),
      repo_identity: ws.root.to_string(),
      branch: None,
      head_tip: None,
      workspace_generation: 0L,
    }
    let p_create_cond = server.call(@app.preview_product_draft, {
      workspace: ws_ref,
      mode: Create(ok_draft),
      precondition: Some({
        binding,
        destination: CreateDestination(
          bundle_dir="kb/new-prod",
          document_path="/product.md",
          bootstrap_bundle=true,
          bundle_exists=false,
          document_exists=false,
        ),
      }),
    })
    assert_true(p_create_cond is Available(..))

    let listed = server.call(@app.list_products, ws_ref)
    guard listed is Available(report) else { fail("expected products report") }
    let mut existing_fp = ""
    for p in report.products {
      if p.bundle_label == "kb/existing" && p.document_path == "/product.md" {
        existing_fp = p.document_fingerprint.unwrap_or("")
      }
    }
    assert_false(existing_fp.is_empty())

    let edit_patch : @app.UpdateProductPatch = {
      bundle_label: "kb/existing",
      document_path: "/product.md",
      expected_fingerprint: existing_fp,
      title: Keep,
      description: Keep,
      owner: Set("new-owner"),
      version: Keep,
      versioning_strategy: Keep,
      lifecycle: Keep,
      component_kind: Keep,
      suite: Keep,
      member_products: Keep,
      parent_product: Keep,
      tags: Keep,
      repositories: Keep,
      charter: Keep,
      requirements: Keep,
      connections: Keep,
      depends_on: Keep,
      attributes_upsert: [],
      attributes_remove: [],
    }
    let edit_precond : @app.ProductPreviewPrecondition = {
      binding,
      destination: UpdateDestination(
        bundle_label="kb/existing",
        document_path="/product.md",
        expected_fingerprint=existing_fp,
      ),
    }
    let fresh_edit_preview = server.call(@app.preview_product_draft, {
      workspace: ws_ref,
      mode: Update(edit_patch),
      precondition: Some(edit_precond),
    })
    assert_true(fresh_edit_preview is Available(..))

    // Modify kb/existing/product.md externally -> stale precondition MUST bypass cache & fail closed!
    write_text(
      ws.root,
      "kb/existing/product.md",
      "---\ntitle: Existing Product\ntype: Product\ndescription: Changed externally.\n---\n# Existing Product\n\n## Charter\n\nExisting charter.\n",
    )
    let stale_preview = server.call(@app.preview_product_draft, {
      workspace: ws_ref,
      mode: Update(edit_patch),
      precondition: Some(edit_precond),
    })
    assert_true(stale_preview is Unavailable(_))
    assert_eq(fa_snapshot_dir(ws.mount_dir.to_string()), mount_before)
  })
}
