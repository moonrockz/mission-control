///|
async fn App::setup_refused(
  self : App,
  request : @app.SetupAssistRequest,
  action : @app.SetupAssistAction,
) -> Bool noraise {
  ignore(self.setup_assist({ ..request, action, })) catch {
    Refusal(_) => return true
  }
  false
}

///|
async test "Assist setup binds guided review to the saved preference even across a switch back or clear" {
  with_workspace_app("setup-choice", setup_assist_workspace, async fn(
    app,
    ws,
    _,
  ) {
    let app = app.with_claude_fixture_host()
    let request : @app.SetupAssistRequest = {
      project: Some(ws.project),
      workspace: Some(ws.workspace),
      action: Inspect,
    }
    let initial = app.claude_preferences(ReadPreferences)
    let saved = app.claude_preferences(
      SaveMethod(Subscription, initial.revision),
    )
    let offer = app.setup_assist(request)
    let selection = { ..offer.initial_selection(), provider: "claude", }
    let current = app.setup_assist({ ..request, action: Recheck(offer.stamp), })
    let packet = @app.setup_handoff(current, selection, "draft")
    let refused = app.setup_refused(request, Suggest(selection))
    let pending = app.setup_assist(request)
    let other = app.claude_preferences(SaveMethod(ApiKey, saved.revision))
    let changed = app.setup_refused(request, Recheck(offer.stamp))
    let back = app.claude_preferences(SaveMethod(Subscription, other.revision))
    let switched = app.setup_refused(request, Recheck(pending.stamp))
    let fresh = app.setup_assist(request)
    let cleared = app.claude_preferences(ClearMethod(back.revision))
    let stale = app.setup_refused(request, Recheck(fresh.stamp))
    let manual = app.setup_assist(request)
    @expect.expect_all(s => {
      s.expect(offer.usage).to_equal(Some(Subscription))
      s.expect(offer.guided).to_be_true()
      s.expect(offer.providers.is_empty()).to_be_true()
      s.expect(offer.notice).to_equal(None)
      s.expect(current).to_equal(offer)
      s.expect(packet.contains("product-0")).to_be_true()
      s.expect(packet.contains(saved.revision)).to_be_false()
      s.expect(refused).to_be_true()
      s.expect(changed).to_be_true()
      s.expect(switched).to_be_true()
      s.expect(fresh.usage).to_equal(offer.usage)
      s.expect(stale).to_be_true()
      s.expect(cleared.usage).to_equal(None)
      s.expect(manual.usage).to_equal(None)
      s.expect(manual.providers.is_empty()).to_be_true()
      s.expect(manual.report.catalog).to_equal(offer.report.catalog)
    })
  })
}

///|
async test "Assist setup rechecks trusted access and source revisions even when the visible catalog stays the same" {
  with_workspace_app(
    "setup-access",
    setup_assist_workspace,
    async fn(app, ws, root) {
      let app = app.with_claude_fixture_host()
      let request : @app.SetupAssistRequest = {
        project: Some(ws.project),
        workspace: Some(ws.workspace),
        action: Inspect,
      }
      let initial = app.claude_preferences(ReadPreferences)
      ignore(app.claude_preferences(SaveMethod(Subscription, initial.revision)))
      let first = app.setup_assist(request)
      write_workspace_file(
        root, "README.md", "[Charter](./kb/products/moonbase/product.md#what)\n\nEdited text.",
      )
      let readme = app.setup_refused(request, Recheck(first.stamp))
      let second = app.setup_assist(request)
      write_workspace_file(
        root,
        "kb/products/moonbase/product.md",
        setup_assist_charter + "New body.\n",
      )
      let product = app.setup_refused(request, Recheck(second.stamp))
      let third = app.setup_assist(request)
      let user = app.host_env.user_config_dir.unwrap()
      let config = user.child("mission-control.toml").to_string()
      @fs.write_file(config, "[agents.providers.claude]\nenabled = false\n")
      let revoked = app.setup_refused(request, Recheck(third.stamp))
      let blocked = app.setup_assist(request)
      @fs.remove(config)
      let restored = app.setup_refused(request, Recheck(third.stamp))
      let preview = app.setup_assist(request)
      app.workspace_access_policy.val = @core.WorkspaceAccessPolicy(denied_reads=[
        ws.workspace.to_string(),
      ])
      let hidden = app.setup_refused(request, Recheck(preview.stamp))
      let denied = app.setup_refused(request, Inspect)
      app.workspace_access_policy.val = @core.WorkspaceAccessPolicy::allow_all()
      let expired = app.setup_refused(request, Recheck(preview.stamp))
      @expect.expect_all(s => {
        s.expect(first.notice).to_equal(None)
        s.expect(first.readme).to_equal(second.readme)
        s
        .expect(first.report.associations == third.report.associations)
        .to_be_false()
        s
        .expect({ ..first.report, associations: third.report.associations, })
        .to_equal(third.report)
        s.expect(readme).to_be_true()
        s.expect(product).to_be_true()
        s.expect(revoked).to_be_true()
        s.expect(blocked.providers.is_empty()).to_be_true()
        s.expect(blocked.notice is Some(_)).to_be_true()
        s.expect(restored).to_be_true()
        s.expect(hidden).to_be_true()
        s.expect(denied).to_be_true()
        s.expect(expired).to_be_true()
      })
    },
    user_config_dir="setup-user",
  )
}

///|
async test "Assist setup never substitutes a method for an unavailable existing connection" {
  with_case(async fn(case) {
    let app = { ..case.app, host_env: @core.HostEnv::empty(test_platform()), }
    let app = app.with_claude_fixture_host()
    let request : @app.SetupAssistRequest = {
      project: None,
      workspace: None,
      action: Inspect,
    }
    let external = {
      ..app,
      host_env: {
        ..app.host_env,
        env_vars: [
          ("CLAUDE_CODE_USE_BEDROCK", "1"),
          ("AWS_REGION", "us-east-1"),
          ("ANTHROPIC_MODEL", "example.model"),
          ("AWS_PROFILE", "offline-only"),
        ],
      },
    }
    let external = external.with_claude_fixture_host()
    let initial = external.claude_preferences(ReadPreferences)
    let discovered = external.setup_assist(request)
    ignore(
      external.claude_preferences(
        SaveMethod(ExistingConnection, initial.revision),
      ),
    )
    let guided = external.setup_assist(request)
    let offer = app.setup_assist(request)
    let forged = {
      ..offer.initial_selection(),
      provider: "claude",
      work: "I design software",
    }
    let denied = app.setup_refused(request, Suggest(forged))
    let guided_denied = external.setup_refused(
      request,
      Suggest({ ..forged, stamp: guided.stamp, }),
    )
    let changed = app.setup_refused(request, Recheck(guided.stamp))
    @expect.expect_all(s => {
      s.expect(discovered.usage).to_equal(None)
      s.expect(discovered.providers.is_empty()).to_be_true()
      s.expect(discovered.notice is Some(_)).to_be_true()
      s.expect(offer.usage).to_equal(Some(ExistingConnection))
      s.expect(offer.providers.is_empty()).to_be_true()
      s.expect(offer.notice is Some(_)).to_be_true()
      s.expect(denied).to_be_true()
      s.expect(guided.usage).to_equal(Some(ExistingConnection))
      s.expect(guided.guided).to_be_true()
      s.expect(guided.notice).to_equal(None)
      s.expect(guided.providers.is_empty()).to_be_true()
      s.expect(guided_denied).to_be_true()
      s.expect(changed).to_be_true()
    })
  })
}

///|
async test "Assist setup leaves local choices readable if the saved preference is unreadable" {
  with_workspace_app("setup-storage", setup_assist_workspace, async fn(
    app,
    ws,
    _,
  ) {
    let app = app.with_claude_fixture_host()
    let request : @app.SetupAssistRequest = {
      project: Some(ws.project),
      workspace: Some(ws.workspace),
      action: Inspect,
    }
    let initial = app.claude_preferences(ReadPreferences)
    let saved = app.claude_preferences(
      SaveMethod(Subscription, initial.revision),
    )
    let approved = app.setup_assist(request)
    let setup = read_stored_setup(app.folder.file("setup.json"))
    let scope = ClaudePreferenceScope(
      setup,
      ClaudePreferenceHost(saved.host, app.host_env),
      app.folder,
    )
    let path = app.folder.file(scope.filename())
    write_private(path, "private-canary")
    let expired = app.setup_refused(request, Recheck(approved.stamp))
    let manual = app.setup_assist(request)
    let contents = @fs.read_file(path).text()
    @expect.expect_all(s => {
      s.expect(expired).to_be_true()
      s.expect(manual.report).to_equal(approved.report)
      s.expect(manual.readme).to_equal(approved.readme)
      s.expect(manual.usage).to_equal(None)
      s.expect(manual.providers.is_empty()).to_be_true()
      s.expect(manual.notice is Some(_)).to_be_true()
      s
      .expect(ToJson::to_json(manual).stringify().contains("private-canary"))
      .to_be_false()
      s.expect(contents).to_equal("private-canary")
    })
  })
}
