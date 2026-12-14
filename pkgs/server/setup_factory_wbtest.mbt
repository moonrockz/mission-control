///|
async test "guided setup inspects, previews, enforces workspace and digest guards, and applies repo factory setup" {
  with_workspace_app("setup-factory", fn(_root) { () }, async fn(
    app,
    ws,
    root,
  ) {
    let request : @app.SetupRequest = {
      project: Some(ws.project),
      workspace: Some(ws.workspace),
      action: Status,
    }
    let initial = app.guided_setup(request)
    guard initial.repo_setup is Some(status) else {
      fail("expected repo_setup status")
    }
    assert_eq(status.factory, NotInstalled)
    assert_eq(status.openspec, NotInstalled)
    assert_eq(status.gitattributes, NotInstalled)

    // Skip factory step, then verify apply clears the skip.
    let skipped = app.guided_setup({
      ..request,
      action: Skip({ project: Some(ws.project), step: "factory", }),
    })
    assert_true(skipped.data.skipped.iter().any(s => s.step == "factory"))

    let selection : @app.RepoFactorySelection = {
      agents: [Claude, Codex],
      profile: Moonbit,
      openspec_schema: Some(MoonrockzDesign),
      update_gitattributes: true,
      run_openspec_init: false,
    }

    // Missing explicit workspace must be refused before any write.
    let missing_ws_refused = try {
      let _ = app.guided_setup({
        project: Some(ws.project),
        workspace: None,
        action: PreviewFactorySetup(selection),
      })
      false
    } catch {
      Refusal(_) => true
    }
    assert_true(missing_ws_refused)

    // Preview returns changes and deterministic digest without writing.
    let previewed = app.guided_setup({
      ..request,
      action: PreviewFactorySetup(selection),
    })
    guard previewed.factory_preview is Some(preview) else {
      fail("expected factory_preview")
    }
    assert_eq(preview.refusals, [])
    assert_true(!preview.digest.is_empty())
    assert_true(
      preview.changes.iter().any(c => c.path == ".config/factory.lock.json"),
    )
    assert_true(
      preview.changes.iter().any(c => c.path == "openspec/extensions.lock.json"),
    )
    assert_true(preview.changes.iter().any(c => c.path == ".gitattributes"))

    // Stale digest (TOCTOU) must refuse with zero writes.
    let stale_refused = try {
      let _ = app.guided_setup({
        ..request,
        action: ApplyFactorySetup({
          target: ws,
          selection,
          preview_digest: "0000",
        }),
      })
      false
    } catch {
      Refusal(msg) => msg.contains("changed after preview")
    }
    assert_true(stale_refused)
    assert_false(
      @fs.exists(
        @core.FolderPath(root, machine_platform())
        .child(".config")
        .child("factory.lock.json")
        .to_string(),
      ),
    )

    // Valid reviewed apply succeeds, clears skip, and reports Healthy status.
    let applied = app.guided_setup({
      ..request,
      action: ApplyFactorySetup({
        target: ws,
        selection,
        preview_digest: preview.digest,
      }),
    })
    assert_false(applied.data.skipped.iter().any(s => s.step == "factory"))
    guard applied.repo_setup is Some(after) else {
      fail("expected updated repo_setup")
    }
    assert_true(after.factory is Healthy(_))
    assert_eq(after.agents, [Claude, Codex])
    assert_eq(after.profile, Some(Moonbit))
    assert_true(after.openspec is Healthy(_))
    assert_eq(after.openspec_schema, Some(MoonrockzDesign))
    assert_true(after.gitattributes is Healthy(_))

    // Mismatched workspace target on ApplyFactorySetup must be refused.
    let other_ws : @app.WorkspaceRef = {
      project: ws.project,
      workspace: @app.WorkspaceId::WorkspaceId("urn:mc:ws:other-12345678"),
    }
    let mismatch_refused = try {
      let _ = app.guided_setup({
        ..request,
        action: ApplyFactorySetup({
          target: other_ws,
          selection,
          preview_digest: preview.digest,
        }),
      })
      false
    } catch {
      Refusal(msg) => msg.contains("repository changed")
    }
    assert_true(mismatch_refused)
  })
}

///|
async test "guided setup cross-bundle preflight refusal prevents partial writes" {
  with_workspace_app("setup-factory-preflight", fn(_root) { () }, async fn(
    app,
    ws,
    root,
  ) {
    let os_dir = @core.FolderPath(root, machine_platform()).child("openspec")
    @fs.mkdir(os_dir.to_string(), recursive=true, allow_exist=true)
    @fs.write_file(
      os_dir.child("specs").to_string(),
      @utf8.encode("blocking file\n"),
      create_mode=CreateOrTruncate,
    )
    let selection : @app.RepoFactorySelection = {
      agents: [Claude],
      profile: Moonbit,
      openspec_schema: Some(MoonrockzDesign),
      update_gitattributes: true,
      run_openspec_init: false,
    }
    let previewed = app.guided_setup({
      project: Some(ws.project),
      workspace: Some(ws.workspace),
      action: PreviewFactorySetup(selection),
    })
    guard previewed.factory_preview is Some(preview) else {
      fail("expected factory_preview")
    }
    assert_true(!preview.refusals.is_empty())
    assert_eq(preview.digest, "")
    let refused = try {
      let _ = app.guided_setup({
        project: Some(ws.project),
        workspace: Some(ws.workspace),
        action: ApplyFactorySetup({
          target: ws,
          selection,
          preview_digest: "deadbeef",
        }),
      })
      false
    } catch {
      Refusal(_) => true
    }
    assert_true(refused)
    assert_false(
      @fs.exists(
        @core.FolderPath(root, machine_platform())
        .child(".config")
        .child("factory.lock.json")
        .to_string(),
      ),
    )
  })
}
