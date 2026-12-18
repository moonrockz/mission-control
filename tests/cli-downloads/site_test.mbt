///|
/// The text of a list with this version.
fn list_text(version : String) -> String {
  let sha256 = "0".repeat(64)
  "{\"format\":1,\"version\":\"\{version}\",\"platforms\":{\"linux-x64\":{\"app\":{\"file\":\"app.tar.gz\",\"size\":5,\"sha256\":\"\{sha256}\"},\"engine\":{\"id\":\"cef-1\",\"file\":\"engine.tar.gz\",\"size\":5,\"sha256\":\"\{sha256}\"}}}}"
}

///|
/// A mirror with these files.
async fn with_mirror(
  files : Map[String, String],
  run : async (@downloads.SiteSource, Array[Seen]) -> Unit,
) -> Unit {
  with_server(
    (request, connection) => {
      match files.get(request.path) {
        Some(text) => send(connection, 200, text)
        None => send(connection, 404, "")
      }
    },
    (port, seen) => {
      let site = @desktop.SourceAddress::parse("http://127.0.0.1:\{port}/m/")
      run(@downloads.SiteSource(Mirror(site), direct()), seen)
    },
  )
}

///|
/// The reason why there is no release.
async fn release_error(
  source : @downloads.SiteSource,
  choice : @desktop.VersionChoice,
) -> @desktop.SourceError? {
  (source.release(choice) |> ignore) catch {
    @desktop.NoRelease(_, ..) | @desktop.BadRelease(_, ..) as error =>
      return Some(error)
    error => raise error
  }
  None
}

///|
fn version_of(text : String) -> @contracts.Version raise {
  @contracts.Version::Version(text)
}

///|
async test "a mirror gives the newest release and one version" {
  let files = {
    "/m/latest/desktop.json": list_text("0.7.0"),
    "/m/v0.6.0/desktop.json": list_text("0.6.0"),
    // A wrong copy.
    "/m/v0.5.0/desktop.json": list_text("0.4.0"),
  }
  with_mirror(files, (source, seen) => {
    let newest = source.release(Newest)
    @expect.expect(newest.version()).to_equal(version_of("0.7.0"))
    let old = source.release(Exact(version_of("0.6.0")))
    @expect.expect(old.version()).to_equal(version_of("0.6.0"))
    for text in ["0.5.0", "0.1.0"] {
      let choice = @desktop.Exact(version_of(text))
      guard release_error(source, choice) is Some(NoRelease(found, source~)) else {
        fail("a release")
      }
      @expect.expect(found).to_equal(choice)
      @expect.expect(source.has_suffix("/m")).to_equal(true)
    }
    @expect.expect(seen.map(s => s.path)).to_equal([
      "/m/latest/desktop.json", "/m/v0.6.0/desktop.json", "/m/v0.5.0/desktop.json",
      "/m/v0.1.0/desktop.json",
    ])
  })
}

///|
async test "a list that is wrong or too long is no release" {
  for text in ["<html>", "x".repeat(1_000_001)] {
    with_mirror({ "/m/latest/desktop.json": text }, (source, _) => {
      let result = release_error(source, Newest)
      @expect.expect(result is Some(BadRelease(WrongList(_), ..))).to_equal(
        true,
      )
    })
  }
}

///|
async test "an archive comes from the folder of its version or of the newest one" {
  let files = {
    "/m/latest/desktop.json": list_text("0.7.0"),
    "/m/latest/app.tar.gz": "new",
    "/m/v0.7.0/engine.tar.gz": "engine",
  }
  with_mirror(files, (source, _) => {
    let version = version_of("0.7.0")
    let list = source.release(Newest)
    guard list.files(LinuxX64) is Some(archives) else { fail("no archives") }
    for item in [(archives.app, "new"), (archives.engine, "engine")] {
      let parts = []
      source.fetch(VersionFolder(version), item.0, write=bytes => {
        parts.push(@utf8.decode(bytes))
      })
      @expect.expect(parts.join("")).to_equal(item.1)
    }
    files.remove("/m/latest/app.tar.gz")
    let text = try
      source.fetch(VersionFolder(version), archives.app, write=_ => ())
    catch {
      @desktop.NotReceived(text) => text
      error => raise error
    } noraise {
      _ => fail("an archive")
    }
    @expect.expect(text.has_suffix("/m/latest/app.tar.gz is not there.")).to_equal(
      true,
    )
  })
}
