///|
fn dry_steps(world : LaunchWorld, setup : @moonspec.Setup) -> Unit {
  setup.when2("the operator runs the DRY trial with {string} and {string}", (
    provider : String,
    permission : String,
  ) => {
    world.step(place => {
      let input : Json = {
        "format": 1,
        "provider": provider,
        "files": [
          {
            "side": "candidate",
            "repo": "demo",
            "revision": "b",
            "path": "b.mbt",
            "id": "urn:mc:res:01jf2m00000000000000000000",
            "language": "moonbit",
            "package_name": "demo",
            "targets": ["js"],
            "text": "fn a() {}",
          },
        ],
      }
      let snapshot = input.stringify()
      let program = @fs.read_file(place.programs.dry_provider).binary()
      @fs.mkdir(place.path("/checkout"))
      @fs.write_file(
        place.path("/checkout/checkout.cfg"),
        b"deny",
        create_mode=CreateNew,
      )
      let installed = if permission == "enclosing" {
        @fs.mkdir(place.path("/checkout/.git"))
        @fs.mkdir(place.path("/checkout/subdir"))
        "/checkout/provider.exe"
      } else {
        "/provider.exe"
      }
      @fs.write_file(
        place.path(installed),
        program,
        create_mode=CreateNew,
        permission=0o700,
      )
      place.variables["MC_DRY_CHECKOUT"] = "hidden"
      place.variables["MISSION_CONTROL_SOURCE_FORMAT"] = "from-checkout"
      let pin = @managed.Digest::of(
        if permission == "wrong" {
          b""
        } else {
          program
        },
      )
      let scope = @managed.Digest::of(
        @utf8.encode(
          if permission == "stale" {
            snapshot + " "
          } else {
            snapshot
          },
        ),
      )
      let args = if permission == "absent" {
        ""
      } else {
        " --permit-native \{installed} \{pin} \{scope}"
      }
      let run = place.run(
        "mission-control dry --format jsonl" + args,
        folder=if permission == "enclosing" {
          "/checkout/subdir"
        } else {
          "/checkout"
        },
        stdin_text=Some(snapshot),
      )
      @expect.expect(run.exit).to_equal(0)
      if permission == "exact" && !command_is_wasm() {
        let started = place.path("/provider.started")
        guard @fs.exists(started) else {
          fail(
            "the native provider did not confirm its environment and request",
          )
        }
        @expect.expect(@fs.read_file(started).text()).to_equal(provider)
      }
    })
  })
  setup.then1("the DRY diagnostic is {string} and the definition survives", (
    expected : String,
  ) => {
    world.step(place => {
      guard @json.parse(place.runs[place.runs.length() - 1].stdout)
        is { "v": "0.1.0", "dry.report": { "assessment": result, .. }, .. } else {
        fail("no DRY report")
      }
      guard result
        is {
          "symbols": [
            { "definition": { "name": "a", .. }, "caller_count": count, .. },
          ],
          "diagnostic": diagnostic,
          ..
        } else {
        fail("lost independent definition")
      }
      if expected == "none" {
        @expect.expect(diagnostic).to_equal(Json::null())
        @expect.expect(count).to_equal(Json::number(0.0))
      } else {
        @expect.expect(diagnostic).to_equal(Json::string(expected))
        @expect.expect(count).to_equal(Json::null())
      }
    })
  })
}
