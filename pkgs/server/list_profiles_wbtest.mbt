// Tests of the handler of `list_profiles`: the sources, the default and the
// cache of 5 minutes.

///|
async test "list_profiles gives the profiles of the sources and keeps them for 5 minutes" {
  let calls = Ref(0)
  let machine = FakeMachine::FakeMachine(on_run=call => {
    calls.val += 1
    if call.program == @core.ToolName::gh() {
      return Exited(
        code=0,
        stdout="{\"hosts\":{\"github.com\":[{\"active\":true,\"login\":\"octocat\",\"state\":\"success\",\"token\":\"gho_secret\"}]}}",
        stderr="",
      )
    }
    match call.args.iter().collect() {
      ["config", "--global", "--get", "user.name"] =>
        Exited(code=0, stdout="Mona Lisa\n", stderr="")
      ["config", "--global", "--get", "user.email"] =>
        Exited(code=0, stdout="mona@example.com\n", stderr="")
      _ => Exited(code=1, stdout="", stderr="")
    }
  })
  let clock = Ref(1796840000000L)
  with_profiles_app(machine, clock, async fn(app) {
    let reply = app.call(@app.list_profiles.name(), Json::object({}))
    let text = reply.stringify()
    let profiles : @app.Profiles = @json.from_json(reply)
    assert_eq(profiles.profiles.iter().map(p => p.id.to_string()).collect(), [
      "github:octocat", "git:mona@example.com", "local:mona",
    ])
    assert_eq(
      profiles.default.map(id => id.to_string()),
      Some("github:octocat"),
    )
    assert_false(text.contains("gho_secret"))
    let first_calls = calls.val
    assert_eq(first_calls, 3)
    // Within 5 minutes the server gives the kept reply.
    clock.val += 4L * 60_000L
    ignore(app.call(@app.list_profiles.name(), Json::object({})))
    assert_eq(calls.val, first_calls)
    // After 5 minutes it reads the sources again.
    clock.val += 60_000L
    ignore(app.call(@app.list_profiles.name(), Json::object({})))
    assert_eq(calls.val, 2 * first_calls)
  })
}

///|
async test "list_profiles with no gh and no Git identity gives the Local profile" {
  let clock = Ref(1796840000000L)
  let machine = FakeMachine::FakeMachine(on_run=call => {
    if call.program == @core.ToolName::gh() {
      NotInstalled
    } else {
      Exited(code=1, stdout="", stderr="")
    }
  })
  with_profiles_app(machine, clock, async fn(app) {
    let profiles : @app.Profiles = @json.from_json(
      app.call(@app.list_profiles.name(), Json::object({})),
    )
    assert_eq(profiles.profiles.iter().map(p => p.id.to_string()).collect(), [
      "local:mona",
    ])
    assert_eq(profiles.default.map(id => id.to_string()), Some("local:mona"))
  })
}

///|
/// Runs a test with an app on `machine` whose environment has the user `mona`.
async fn with_profiles_app(
  machine : FakeMachine,
  clock : Ref[Int64],
  run : async (App) -> Unit,
) -> Unit {
  with_limited_folder("mc-profiles-", async fn(folder) {
    let platform = test_platform()
    let home = { "MISSION_CONTROL_HOME": below(folder, "home") }
    let instance = @core.BaseFolder::of_env(platform, home).instance(
      @app.InstanceName::dev(),
    )
    make_private_folder(instance.path())
    let user = match platform {
      Windows => "USERNAME"
      Linux | MacOs => "USER"
    }
    @async.with_task_group(async fn(group) {
      let app = App(
        instance,
        @contracts.Version::Version("1.2.3"),
        @core.ProjectList::empty(),
        states=FolderStates(group, check=_ => Present, limit=Duration(60_000)),
        machine~,
        host_env={
          platform,
          system_config_dir: None,
          user_config_dir: None,
          env_vars: [(user, "mona")],
        },
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
        now=() => {
          @app.UnixMillis::UnixMillis(clock.val) catch {
            _ => abort("not a time")
          }
        },
      )
      run(app)
    })
  })
}
