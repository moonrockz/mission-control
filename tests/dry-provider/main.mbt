// Native DRY source-provider fixture for `tests/launch-acceptance/features/dry.feature`.

///|
/// How long the fixture runs before self-terminating so a broken test cannot leak a process.
let longest_run : Int32 = 60_000

///|
async fn main {
  @async.with_task_group(group => {
    group.spawn_bg(no_wait=true, () => {
      @async.sleep(longest_run)
      @env.exit(9)
    })
    dry_fixture()
  })
}

///|
/// A native provider fixture. A file in the checkout or an inherited
/// environment variable makes the good reply impossible.
async fn dry_fixture() -> Unit {
  guard !@fs.exists("checkout.cfg") &&
    @env.get_env_var("MC_DRY_CHECKOUT") is None else {
    fail("checkout settings reached the provider")
  }
  guard @env.get_env_var("MISSION_CONTROL_SOURCE_FORMAT") is Some("1") else {
    fail("expected the host's fixed collection format")
  }
  let request = @json.parse(@stdio.stdin.read_all().text())
  guard request is { "provider": String(provider), "scope": String(scope), .. } else {
    fail("missing collection")
  }
  // The size limits and a failed launch share a diagnostic. Let the test
  // distinguish them without relying on timing or the child's stderr.
  @fs.write_file("provider.started", provider, create_mode=CreateNew)
  match provider {
    "wait@1" => @async.sleep(15000)
    "oversize@1" | "diagnostics@1" => {
      if provider == "oversize@1" {
        @stdio.stdout.write("x".repeat(530000))
      } else {
        @stdio.stderr.write("x".repeat(65537))
      }
      // Hold both pipes open. The host must stop the child as soon as
      // either limit is exceeded, before the deadline or a natural EOF.
      @async.sleep(15000)
    }
    "probe@1" => {
      let reply : Json = {
        "format": 1,
        "provider": provider,
        "scope": scope,
        "definitions": [
          {
            "file": 0,
            "name": "a",
            "start": 3,
            "body": 7,
            "end": 9,
            "complete": true,
            "visible": false,
            "uses": [],
          },
        ],
      }
      @stdio.stdout.write(reply.stringify())
    }
    _ => fail("unknown fixture")
  }
}
