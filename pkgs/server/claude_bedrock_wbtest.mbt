///|
fn bedrock_fixture(
  extras : Array[(String, String)],
  region~ : String = "us-east-1",
  model~ : String = "us.anthropic.claude-sonnet-4-6",
) -> @core.HostEnv {
  {
    ..@core.HostEnv::empty(test_platform()),
    env_vars: ReadOnlyArray::from_array(
      [
        ("CLAUDE_CODE_USE_BEDROCK", "1"),
        ("AWS_REGION", region),
        ("ANTHROPIC_MODEL", model),
        ..extras,
      ],
    ),
  }
}

///|
test "Bedrock discovery refuses missing, duplicate and conflicting routes including endpoint overrides" {
  let profile = ("AWS_PROFILE", "fixture")
  for
    env in [
      @core.HostEnv::empty(test_platform()),
      bedrock_fixture([]),
      bedrock_fixture([("AWS_ACCESS_KEY_ID", "fixture")]),
      bedrock_fixture([("AWS_SECRET_ACCESS_KEY", "fixture")]),
      bedrock_fixture([profile], region="us-east-1/invalid"),
      bedrock_fixture([profile], region="us-1"),
      bedrock_fixture([profile], region=""),
      bedrock_fixture([profile], model=""),
      bedrock_fixture([profile], model="--bad"),
    ] {
    @expect.expect(claude_bedrock(env, None) is Err(_)).to_be_true()
  }
  for
    key in [
      "AWS_REGION", "AWS_DEFAULT_PROFILE", "AWS_ENDPOINT_URL", "AWS_ENDPOINT_URL_BEDROCK_RUNTIME",
      "AWS_SESSION_TOKEN", "AWS_ACCESS_KEY_ID", "AWS_SECRET_ACCESS_KEY", "AWS_CONFIG_FILE",
      "AWS_BEARER_TOKEN_BEDROCK", "CLAUDE_CODE_USE_BEDROCK", "CLAUDE_CODE_USE_VERTEX",
      "CLAUDE_CODE_USE_MANTLE", "CLAUDE_CODE_USE_UNKNOWN", "CLAUDE_CODE_SKIP_BEDROCK_AUTH",
      "ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN", "ANTHROPIC_BASE_URL", "ANTHROPIC_BEDROCK_BASE_URL",
      "anthropic_base_url",
    ] {
    let env = bedrock_fixture([profile, (key, "1")])
    @expect.expect(claude_bedrock(env, None) is Err(_)).to_be_true()
  }
  @expect.expect(
    claude_bedrock(bedrock_fixture([profile]), Some("different")) is Err(_),
  ).to_be_true()
}

///|
test "Bedrock native turns allow only the selected model, region and AWS credential variables" {
  let credentials = [
    ("AWS_ACCESS_KEY_ID", "fixture-id"),
    ("AWS_SECRET_ACCESS_KEY", "fixture-secret"),
  ]
  for session in [false, true] {
    let inputs = [
      ..credentials,
      ("UNRELATED", "omit"),
      ("HOME", "omit"),
      ("AWS_OTHER", "omit"),
    ]
    if session {
      inputs.push(("AWS_SESSION_TOKEN", "fixture-session"))
    }
    let host = bedrock_fixture(inputs)
    guard claude_bedrock(host, None) is Ok(route) else {
      fail("Expected Bedrock")
    }
    let env = { "HOME": "private" }
    route.apply(host, env)
    @expect.expect_all(s => {
      s.expect(route.guided).to_be_false()
      s.expect(env.get("HOME")).to_equal(Some("private"))
      s.expect(env.contains("ANTHROPIC_API_KEY")).to_be_false()
      s.expect(env.contains("UNRELATED")).to_be_false()
      s.expect(env.contains("AWS_OTHER")).to_be_false()
      s.expect(env.get("AWS_REGION")).to_equal(Some("us-east-1"))
      s.expect(env.get("ANTHROPIC_MODEL")).to_equal(Some(route.model))
      s.expect(env.get("AWS_EC2_METADATA_DISABLED")).to_equal(Some("true"))
      s.expect(env.contains("AWS_ACCESS_KEY_ID")).to_be_true()
      s.expect(env.contains("AWS_SECRET_ACCESS_KEY")).to_be_true()
      s.expect(env.contains("AWS_SESSION_TOKEN")).to_equal(session)
    })
  }
}

///|
async test "Bedrock profiles support only a guided handoff and fail closed when configuration changes" {
  with_case(async fn(case) {
    let profile = [("AWS_PROFILE", "private-fixture")]
    let app = {
      ..case.app,
      host_env: claude_fixture_host(bedrock_fixture(profile), case.folder),
    }
    guard claude_bedrock(app.host_env, None) is Ok(route) else {
      fail("Expected profile route")
    }
    let env = Map([])
    let refused = try {
      route.apply(app.host_env, env)
      false
    } catch {
      _ => true
    }
    let initial = app.claude_preferences(ReadPreferences)
    let candidate = app.claude_preferences(CheckMethod(ExistingConnection))
    let direct = app.claude_preferences(CheckMethod(ApiKey))
    let saved = app.claude_preferences(
      SaveMethod(ExistingConnection, candidate.revision),
    )
    let checked = app.claude_preferences(CheckMethod(ExistingConnection))
    let setup = read_stored_setup(app.folder.file("setup.json"))
    let scope = ClaudePreferenceScope(
      setup,
      ClaudePreferenceHost(saved.host, app.host_env),
      app.folder,
    )
    let raw = @fs.read_file(app.folder.file(scope.filename())).text()
    @expect.expect_all(s => {
      s.expect(refused && env.is_empty()).to_be_true()
      s.expect(initial.account_default).to_equal(None)
      s.expect(initial.usage).to_equal(None)
      s.expect(candidate.guided && candidate.available).to_be_true()
      s.expect(candidate.usage).to_equal(None)
      s.expect(direct.available || direct.guided).to_be_false()
      s.expect(checked.guided && checked.available).to_be_true()
      s.expect(checked.notice.contains("us-east-1")).to_be_true()
      s.expect(checked.notice.contains("SSO")).to_be_true()
      s.expect(checked.notice.contains("private-fixture")).to_be_false()
      s.expect(saved.available && saved.guided).to_be_true()
      s.expect(raw.contains("private-fixture")).to_be_false()
      s.expect(raw.contains("us-east-1")).to_be_false()
      s.expect(raw.contains(route.model)).to_be_false()
    })
    for
      host_env in [
        bedrock_fixture(profile, region="eu-west-1"),
        bedrock_fixture(profile, model="another-model"),
        bedrock_fixture([("AWS_PROFILE", "other")]),
        bedrock_fixture([
          ("AWS_ACCESS_KEY_ID", "fixture-id"),
          ("AWS_SECRET_ACCESS_KEY", "fixture-secret"),
        ]),
        bedrock_fixture([..profile, ("ANTHROPIC_API_KEY", "conflict")]),
        @core.HostEnv::empty(test_platform()),
      ] {
      let changed = {
        ..app,
        host_env: claude_fixture_host(host_env, case.folder),
      }
      let read = changed.claude_preferences(ReadPreferences)
      ignore(changed.claude_preference_refusal(ResetDefault(saved.revision)))
      @expect.expect_all(s => {
        s.expect(read.usage).to_equal(Some(ExistingConnection))
        s.expect(read.available).to_be_false()
        s.expect(read.guided).to_be_false()
        s.expect(read.revision != saved.revision).to_be_true()
      })
    }
  })
}

///|
async test "Claude preserves the launcher when the account default is unknown to Assist" {
  with_case(async fn(case) {
    let app = case.app.with_claude_fixture_host()
    let initial = app.claude_preferences(ReadPreferences)
    let saved = app.claude_preferences(
      SaveDefault(ExistingConnection, initial.revision),
    )
    let ordinary = app.claude_account_profile()
    let external = {
      ..app,
      host_env: bedrock_fixture([("AWS_PROFILE", "private-fixture")]),
    }
    let external = external.with_claude_fixture_host()
    let external_now = external.claude_preferences(ReadPreferences)
    let pinned = external.claude_preferences(
      SaveMethod(ExistingConnection, external_now.revision),
    )
    let checked = external.claude_preferences(CheckAccount)
    let separate = external.claude_preferences(CheckMethod(ExistingConnection))
    let effective = external.claude_preferences(ReadPreferences)
    @expect.expect_all(s => {
      s
      .expect(ordinary)
      .to_equal((Some(ExistingConnection), saved.account_profile_id))
      s.expect(saved.usage).to_equal(Some(ExistingConnection))
      s.expect(saved.available || saved.guided).to_be_false()
      s.expect(external_now.available || external_now.guided).to_be_false()
      s.expect(pinned.guided && pinned.available).to_be_true()
      s.expect(separate.guided && separate.available).to_be_true()
      s.expect(checked.available || checked.guided).to_be_false()
      s.expect(effective).to_equal(pinned)
    })
  })
}

///|
async test "Inherited Bedrock needs the same region, model and credential route in the trusted launcher" {
  with_case(async fn(case) {
    let dir = @core.FolderPath(case.make("trusted"), test_platform())
    let host_env = {
      ..bedrock_fixture([
        ("AWS_ACCESS_KEY_ID", "fixture-id"),
        ("AWS_SECRET_ACCESS_KEY", "fixture-secret"),
        ("AWS_SESSION_TOKEN", "fixture-token"),
      ]),
      user_config_dir: Some(dir),
    }
    let host_env = claude_fixture_host(host_env, case.folder)
    let app = { ..case.app, host_env, }
    let missing = app.claude_preferences(ReadPreferences)
    let path = dir.child("mission-control.toml").to_string()
    let trusted =
      #|[agents.providers.claude]
      #|env_passthrough = ["CLAUDE_CODE_USE_BEDROCK", "AWS_REGION", "AWS_ACCESS_KEY_ID", "AWS_SECRET_ACCESS_KEY", "AWS_SESSION_TOKEN", "ANTHROPIC_MODEL"]
    @fs.write_file(path, trusted)
    let inherited = app.claude_preferences(ReadPreferences)
    let saved = app.claude_preferences(
      SaveDefault(ExistingConnection, inherited.revision),
    )
    let pinned = app.claude_preferences(
      SaveMethod(Subscription, saved.revision),
    )
    @expect.expect(app.claude_account_profile()).to_equal(
      (Some(ExistingConnection), saved.account_profile_id),
    )
    let changed = {
      ..app,
      host_env: {
        ..host_env,
        env_vars: host_env.env_vars.map(pair => {
          if pair.0 == "AWS_REGION" {
            ("AWS_REGION", "eu-west-1")
          } else {
            pair
          }
        }),
      },
    }
    let blocked = try {
      ignore(changed.claude_account_profile())
      false
    } catch {
      Refusal(reason) => reason.contains("saved Bedrock route changed")
    }
    @expect.expect(blocked).to_be_true()
    ignore(app.claude_preferences(ClearMethod(pinned.revision)))
    @fs.write_file(path, trusted.replace(old="\"AWS_SESSION_TOKEN\", ", new=""))
    let partial = app.claude_preferences(ReadPreferences)
    @expect.expect_all(s => {
      s.expect(missing.available).to_be_false()
      s.expect(inherited.account_default).to_equal(None)
      s.expect(inherited.usage).to_equal(Some(ExistingConnection))
      s.expect(inherited.available).to_be_true()
      s.expect(inherited.guided).to_be_false()
      s.expect(saved.available).to_be_true()
      s.expect(partial.available || partial.guided).to_be_false()
      s.expect(partial.revision != saved.revision).to_be_true()
    })
  })
}
