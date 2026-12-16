///|
/// Only the compiled fixture is on PATH. Seed decoys that even the ordinary
/// Claude launcher can inherit, then check the actual restricted child.
async fn App::journey_provider(
  self : App,
  bin : String,
  choice : @app.ClaudeMethod,
) -> App {
  let base = [
    ("PATH", bin),
    ("HOME", "private-home"),
    ("AWS_OTHER", "private-aws"),
    ("MISSION_CONTROL_HOME", "private-instance"),
    ("OPENAI_API_KEY", "other-provider"),
    ("HTTPS_PROXY", "private-proxy"),
  ]
  let host_env = match choice {
    ApiKey =>
      {
        ..@core.HostEnv::empty(test_platform()),
        env_vars: ReadOnlyArray::from_array(
          [..base, ("ANTHROPIC_API_KEY", "synthetic-for-offline-test")],
        ),
      }
    ExistingConnection =>
      bedrock_fixture(
        [
          ..base,
          ("AWS_ACCESS_KEY_ID", "fixture-id"),
          ("AWS_SECRET_ACCESS_KEY", "fixture-secret"),
          ("AWS_SESSION_TOKEN", "fixture-session"),
        ],
      )
    Subscription => fail("Expected a native connection")
  }
  self.prepare_assist_fixture_scratch()
  let app = {
    ..self,
    host_env: claude_fixture_host(host_env, self.folder.path()),
  }
  let current = app.claude_preferences(ReadPreferences)
  let saved = app.claude_preferences(SaveMethod(choice, current.revision))
  @expect.expect(saved.available && !saved.guided).to_be_true()
  app
}

///|
async fn journey_unstarted(exe : String) -> Unit {
  for suffix in [".probe", ".turn", ".stdin"] {
    @expect.expect(@fs.exists(exe + suffix)).to_be_false()
  }
}

///|
async fn journey_keys(
  exe : String,
  phase : String,
  keys : Array[String],
) -> Unit {
  let actual : Array[String] = @json.from_json(
    @json.parse(@fs.read_file(exe + "." + phase + "-keys").text()),
  )
  actual.sort()
  keys.sort()
  @expect.expect(actual).to_equal(keys)
}

///|
async fn App::check_journey_packet(
  self : App,
  exe : String,
  choice : @app.ClaudeMethod,
  packet : RestrictedAssistInput,
  forbidden : Array[String],
) -> Unit {
  let common = ["PATH", "HOME", "TMPDIR", "TMP", "TEMP", "CLAUDE_CONFIG_DIR"]
  if test_platform() is Windows {
    for
      key in ["SYSTEMROOT", "WINDIR", "APPDATA", "LOCALAPPDATA", "USERPROFILE"] {
      common.push(key)
    }
  }
  for phase in ["version", "help"] {
    journey_keys(exe, phase, common)
  }
  let keys = if choice is ExistingConnection {
    [
      ..common, "CLAUDE_CODE_USE_BEDROCK", "AWS_REGION", "AWS_ACCESS_KEY_ID", "AWS_SECRET_ACCESS_KEY",
      "AWS_SESSION_TOKEN", "AWS_EC2_METADATA_DISABLED", "ANTHROPIC_MODEL",
    ]
  } else {
    [..common, "ANTHROPIC_API_KEY"]
  }
  journey_keys(exe, "turn", keys)
  let flags = [
    "-p",
    "--output-format",
    "stream-json",
    "--verbose",
    "--include-partial-messages",
    "--restricted",
    "--strict-mcp-config",
    "--disable-slash-commands",
    "--tools",
    "",
    "--bare",
    "--no-session-persistence",
    "--system-prompt",
    packet.system_context,
  ]
  if choice is ExistingConnection {
    flags.push("--model")
    flags.push("us.anthropic.claude-sonnet-4-6")
  }
  let args = @fs.read_file(exe + ".args").text()
  let stdin = @fs.read_file(exe + ".stdin").text()
  let cwd = @fs.read_file(exe + ".cwd").text()
  let env = @fs.read_file(exe + ".env").text()
  let all = stdin + args + cwd + env
  let scratch = @fs.exists(cwd)
  let session = @fs.exists(self.folder.file("agent-run.nonce"))
  @expect.expect_all(s => {
    s
    .expect(args)
    .to_equal(
      [..flags, "--json-schema", packet.schema.stringify(), ""].join("\n"),
    )
    s.expect(stdin.trim().to_owned()).to_equal(packet.prompt.stringify())
    s.expect(cwd.contains("assist-scratch")).to_be_true()
    s.expect(env.contains("HOME=" + cwd)).to_be_true()
    s.expect(scratch || session).to_be_false()
    s.expect(self.agents.store.val is None).to_be_true()
    s.expect(self.agents.active_turns.is_empty()).to_be_true()
    for
      text in [
        ..forbidden, "fixture-id", "fixture-secret", "fixture-session", "synthetic-for-offline-test",
        "private-home", "private-aws", "private-instance", "other-provider", "private-proxy",
        "agent-run.nonce",
      ] {
      s.expect(all.contains(text)).to_be_false()
    }
  })
}

///|
async fn ImportCase::issue_wire(
  self : ImportCase,
  action : @app.IssuePlanAction,
) -> @app.IssuePlanReply {
  let request : @app.IssuePlanRequest = { target: self.record.target, action, }
  @json.from_json(
    self.app.call(@app.issue_plan.name(), ToJson::to_json(request)),
  )
}

///|
async fn ImportCase::issue_wire_refused(
  self : ImportCase,
  action : @app.IssuePlanAction,
) -> Bool {
  ignore(self.issue_wire(action)) catch {
    Refusal(message) => {
      @expect.expect(message.contains("Private provider diagnostic")).to_be_false()
      return true
    }
    err => raise err
  }
  false
}

///|
async fn issue_provider_case(choice : @app.ClaudeMethod) -> Unit {
  with_folder("issue-provider-", async fn(bin) {
    let exe = offline_assist_provider(bin)
    with_issue_import_case(async fn(original) {
      let app = original.app.journey_provider(bin, choice)
      let c = { ..original, app, }
      let id = c.record.id
      let linked = c.confirmed(Link("calendar-reminders"))
      let context : @app.IssueContext = {
        decision: Draft,
        candidate: "calendar-reminders",
        excerpt: "Keep reminders local.",
      }
      let offer = c.issue_wire(Sources(id, context))
      let rechecked = c.issue_wire(Recheck(id, context, offer.stamp))
      let sources : ReadOnlyArray[@app.IssueExcerpt] = [
        { reference: "s1", text: "Reminders", },
        { reference: "s2", text: context.excerpt, },
      ]
      @expect.expect_all(s => {
        s.expect(offer.usage).to_equal(Some(choice))
        s.expect(offer.guided).to_be_false()
        s.expect(offer.sources).to_equal(sources)
        s.expect(rechecked).to_equal(offer)
      })
      let changed = { ..context, excerpt: "unreviewed", }
      @expect.expect(c.issue_wire_refused(Suggest(id, changed, offer.stamp))).to_be_true()
      @expect.expect(c.issue_wire_refused(Recheck(id, context, offer.stamp))).to_be_true()
      journey_unstarted(exe)
      let offer = c.issue_wire(Sources(id, context))
      let submit : @app.IssuePlanAction = Suggest(id, context, offer.stamp)
      let reply = c.issue_wire(submit)
      @expect.expect(reply.suggestions).to_equal([
        { field: "why", text: "People miss reminders.", evidence: "s1", },
      ])
      @expect.expect(c.issue_wire(Recheck(id, context, offer.stamp))).to_equal(
        offer,
      )
      @expect.expect(c.issue_wire_refused(submit)).to_be_true()
      let packet = issue_input(Draft, sources)
      let expected : Json = {
        "type": "object",
        "additionalProperties": false,
        "required": ["suggestions"],
        "properties": {
          "suggestions": {
            "type": "array",
            "items": {
              "type": "object",
              "additionalProperties": false,
              "required": ["field", "text", "evidence"],
              "properties": {
                "field": {
                  "type": "string",
                  "enum": ["why", "changes", "examples", "questions"],
                },
                "text": { "type": "string" },
                "evidence": { "type": "string" },
              },
            },
          },
        },
      }
      @expect.expect(packet.schema).to_equal(expected)
      @expect.expect(packet.prompt).to_equal({
        "decision": ToJson::to_json(context.decision),
        "sources": ToJson::to_json(sources),
      })
      app.check_journey_packet(exe, choice, packet, [
        c.dir,
        id.to_string(),
        c.record.source.url(),
        "I_PRIVATE_42",
        "calendar-reminders",
        "Missed alerts.",
        "Email reminders.",
        "Test alerts.",
        "unreviewed",
        offer.stamp,
      ])
      for
        (suffix, content) in [
          (".foreign", ""),
          (".tool", "Read"),
          (".failure", "authentication_error"),
        ] {
        @fs.write_file(exe + suffix, content)
        let fresh = c.issue_wire(Sources(id, context))
        @expect.expect(c.issue_wire_refused(Suggest(id, context, fresh.stamp))).to_be_true()
        @fs.remove(exe + suffix)
      }
      let offer = c.issue_wire(Sources(id, context))
      let submit : @app.IssuePlanAction = Suggest(id, context, offer.stamp)
      @fs.write_file(exe + ".wait", "")
      @async.with_task_group(group => {
        let pending = group.spawn(() => c.issue_wire_refused(submit))
        @async.with_timeout(60000, () => {
          while !@fs.exists(exe + ".started") {
            @async.sleep(10)
          }
        })
        ignore(c.issue_wire(Cancel(offer.stamp)))
        @expect.expect(@async.with_timeout(15000, () => pending.wait())).to_be_true()
      })
      let cancelled_dir = @fs.read_file(exe + ".cwd").text()
      @expect.expect(@fs.exists(cancelled_dir)).to_be_false()
      @expect.expect(app.agents.active_turns.is_empty()).to_be_true()
      @expect.expect(c.issue_wire_refused(Recheck(id, context, offer.stamp))).to_be_true()
      @expect.expect(c.issue_wire(Open(id)).rows[0]).to_equal(linked)
    })
  })
}

///|
async test "Assist native journey sends only confirmed issue evidence with the saved API key and discards unsafe or cancelled replies" {
  issue_provider_case(ApiKey)
}

///|
async test "Assist native journey sends only confirmed issue evidence to Bedrock and discards unsafe or cancelled replies" {
  issue_provider_case(ExistingConnection)
}

///|
async test "Assist native journey sends only reviewed setup candidates to Bedrock and rejects unexpected tools" {
  with_folder("bedrock-setup-", async fn(bin) {
    let exe = offline_assist_provider(bin)
    with_workspace_app("private-checkout", setup_assist_workspace, async fn(
      original,
      ws,
      root,
    ) {
      let app = original.journey_provider(bin, ExistingConnection)
      let request : @app.SetupAssistRequest = {
        project: Some(ws.project),
        workspace: Some(ws.workspace),
        action: Inspect,
      }
      let offer : @app.SetupAssistOffer = @json.from_json(
        app.call(@app.setup_assist.name(), ToJson::to_json(request)),
      )
      let selected = offer.initial_selection().toggle("readme")
      let disclosure = selected.disclosure(offer)
      let send = { ..request, action: Suggest(selected), }
      journey_unstarted(exe)
      let result : @app.SetupAssistOffer = @json.from_json(
        app.call(@app.setup_assist.name(), ToJson::to_json(send)),
      )
      @expect.expect(result.picks).to_equal(["product-0", "owner-0"])
      app.check_journey_packet(
        exe,
        ExistingConnection,
        setup_input(disclosure.candidates, selected),
        [
          root,
          "README.md",
          "Other private text",
          "Moonbase",
          "moonrockz",
          offer.stamp,
        ],
      )
      @fs.write_file(exe + ".tool", "Read")
      @expect.expect(app.setup_refused(request, send.action)).to_be_true()
      let fresh = app.setup_assist(request)
      @expect.expect(
        app.setup_refused(request, Suggest({ ..selected, stamp: fresh.stamp, })),
      ).to_be_true()
    })
  })
}
