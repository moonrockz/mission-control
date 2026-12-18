///|
/// A SHA-256 of one digit.
fn digest(digit : String) -> @desktop.Sha256 raise {
  @desktop.Sha256(digit.repeat(64))
}

///|
/// The archives of a platform.
fn files(
  platform : @desktop.AppPlatform,
  engine~ : String = "cef-1",
) -> @desktop.ReleaseFiles raise {
  {
    app: @desktop.ArchiveFile(
      @desktop.FileName("mission-control-desktop-\{platform.name()}.tar.gz"),
      3100000,
      digest("a"),
    ),
    engine_id: @desktop.EngineId(engine),
    engine: @desktop.ArchiveFile(
      @desktop.FileName(
        "mission-control-desktop-engine-\{platform.name()}.tar.gz",
      ),
      198000000,
      digest("b"),
    ),
  }
}

///|
/// The error of a wrong list.
fn list_error(text : String) -> @desktop.ReleaseError? {
  ignore(@desktop.ReleaseList::parse(text)) catch {
    error => return Some(error)
  }
  None
}

///|
test "the list of a release has the archives of each platform" {
  let list = @desktop.ReleaseList(
    @contracts.Version::Version("0.6.0"),
    Map([
      (WindowsX64, files(WindowsX64)),
      (DarwinArm64, files(DarwinArm64)),
      (LinuxX64, files(LinuxX64)),
    ]),
  )
  let text = list.to_json().stringify()
  assert_eq(@desktop.ReleaseList::parse(text), list)
  let windows = @desktop.ReleaseList(
    @contracts.Version::Version("0.6.0"),
    Map([(WindowsX64, files(WindowsX64))]),
  )
  json_inspect(windows, content={
    "format": 1,
    "version": "0.6.0",
    "platforms": {
      "windows-x64": {
        "app": {
          "file": "mission-control-desktop-windows-x64.tar.gz",
          "size": 3100000,
          "sha256": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
        },
        "engine": {
          "id": "cef-1",
          "file": "mission-control-desktop-engine-windows-x64.tar.gz",
          "size": 198000000,
          "sha256": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
        },
      },
    },
  })
  assert_eq(windows.files(WindowsX64), Some(files(WindowsX64)))
  assert_eq(windows.files(LinuxX64), None)
}

///|
test "a list of a later version has keys and platforms that are not known" {
  let list = @desktop.ReleaseList::parse(
    "{\"format\":1,\"version\":\"0.7.0\",\"new\":1,\"platforms\":{\"linux-arm64\":{\"other\":1}}}",
  )
  assert_eq(list.version(), @contracts.Version::Version("0.7.0"))
  for platform in @desktop.app_platforms {
    assert_eq(list.files(platform), None)
  }
}

///|
test "a newer format needs a newer command" {
  // The other keys can have another form in that format.
  assert_eq(list_error("{\"format\":2}"), Some(NewerFormat(2)))
  assert_eq(
    @desktop.ReleaseError::NewerFormat(2).message(),
    "Its list has the format 2, and this command knows the formats up to 1.",
  )
}

///|
test "a list with a missing part is an error that names the part" {
  let cases = [
    ("", "It is not JSON."),
    ("[]", "It has no format."),
    ("{\"format\":\"1\"}", "It has no format."),
    ("{\"format\":1.5}", "It has no format."),
    ("{\"format\":0}", "Its format is 0."),
    ("{\"format\":1}", "It has no version."),
    ("{\"format\":1,\"version\":\"v1\"}", "'v1' is not a version."),
    ("{\"format\":1,\"version\":\"1.0.0\"}", "It has no platforms."),
    (
      "{\"format\":1,\"version\":\"1.0.0\",\"platforms\":{\"linux-x64\":{}}}", "The entry linux-x64 does not have an app and an engine.",
    ),
    (
      "{\"format\":1,\"version\":\"1.0.0\",\"platforms\":{\"linux-x64\":{\"app\":{},\"engine\":{\"id\":\"cef-1\"}}}}",
      "An archive of linux-x64 does not have a file, a size and a SHA-256.",
    ),
  ]
  for case in cases {
    assert_eq(list_error(case.0), Some(WrongList(case.1)))
  }
}

///|
/// True when the function raises an error.
fn[T] fails(make : () -> T raise) -> Bool {
  ignore(make()) catch {
    _ => return true
  }
  false
}

///|
test "the name of a file selects no folder" {
  for text in ["a", "A-1_b.tar.gz", "0", "a".repeat(120)] {
    assert_eq(@desktop.FileName(text).to_string(), text)
  }
  for
    text in [
      "",
      ".",
      "..",
      ".a",
      "-a",
      "a/b",
      "../a",
      "a\\b",
      "C:a",
      "a b",
      "a\n",
      "a%2fb",
      "a".repeat(121),
    ] {
    assert_true(fails(() => @desktop.FileName(text)), msg=text)
  }
}

///|
test "a digest has 64 lower-case digits" {
  let text = "0123456789abcdef".repeat(4)
  assert_eq(@desktop.Sha256(text).to_string(), text)
  for
    text in ["", "a".repeat(63), "a".repeat(65), "A".repeat(64), "g".repeat(64)] {
    assert_true(fails(() => @desktop.Sha256(text)), msg=text)
  }
}

///|
test "the ID of an engine can be a part of the name of a folder" {
  for text in ["c", "cef-150.0.19-5f0c", "c".repeat(80)] {
    assert_eq(@desktop.EngineId(text).to_string(), text)
  }
  for text in ["", "1", "-a", ".a", "a/b", "a_b", "A", "a b", "c".repeat(81)] {
    assert_true(fails(() => @desktop.EngineId(text)), msg=text)
  }
}

///|
test "the size of an archive is a whole number up to 4 GB" {
  let archive = (size : Double) => {
    @desktop.ArchiveFile(@desktop.FileName("a"), size, digest("a"))
  }
  for size in [1.0, 4294967296.0] {
    assert_eq(archive(size).size().to_double(), size)
  }
  for
    size in [
      0.0, -1.0, 1.5, 4294967297.0, @double.not_a_number, @double.infinity,
    ] {
    assert_true(fails(() => archive(size)), msg="\{size}")
  }
}

///|
test "a received part never has more bytes than its archive" {
  let archive = @desktop.ArchiveFile(@desktop.FileName("a"), 3.0, digest("a"))
  let start = @desktop.ReceivedPart(archive)
  guard start.add(b"12") is Some(part) else { fail("2 of 3 bytes") }
  guard part.add(b"3") is Some(all) else { fail("3 of 3 bytes") }
  assert_eq(part.archive(), archive)
  assert_eq([start, part, all].map(p => p.bytes()), [0L, 2L, 3L])
  assert_eq([start, part, all].map(p => p.is_complete()), [false, false, true])
  assert_eq(part.add(b"34"), None)
  assert_eq(all.add(b""), Some(all))
  assert_eq(all.add(b"4"), None)
}

///|
test "fast-track channel index parses latest status and per-platform builds" {
  let sha41 = "1".repeat(40)
  let sha42 = "2".repeat(40)
  let sum = "a".repeat(64)
  let text =
    $|{"format":1,"channel":"insiders","version":"0.19.0",
    $|"latest":{"tag":"insiders-42","number":42,"version":"0.19.0","commit":"\{sha42}","status":"failed","failed_checks":["Smoke tests (Windows)"],"not_checked":[]},
    $|"platforms":{"linux-x64":{"tag":"insiders-41","number":41,"version":"0.19.0","commit":"\{sha41}","not_checked":["macOS arm64"],
    $|"app":{"file":"app.tar.gz","size":10,"sha256":"\{sum}"},
    $|"engine":{"id":"cef-1","file":"eng.tar.gz","size":20,"sha256":"\{sum}"}}}}
  let parsed = @desktop.ReleaseList::parse(text)
  assert_eq(parsed.channel(), Some(Insiders))
  guard parsed.latest() is Some(latest) else { fail("expected latest") }
  assert_eq(latest.build.tag(), "insiders-42")
  assert_true(latest.failed)
  assert_eq(latest.failed_checks.iter().collect(), ["Smoke tests (Windows)"])
  guard parsed.platform_build(LinuxX64) is Some(pb) else {
    fail("expected linux-x64 build")
  }
  assert_eq(pb.build.tag(), "insiders-41")
  assert_eq(pb.not_checked.iter().collect(), ["macOS arm64"])
  // Round-trip preserves channel, latest (including status), and per-platform build metadata.
  assert_eq(@desktop.ReleaseList::parse(parsed.to_json().stringify()), parsed)
  // status:"failed" with empty failed_checks stays failed.
  let empty_fail =
    $|{"format":1,"channel":"insiders","version":"0.19.0",
    $|"latest":{"tag":"insiders-42","number":42,"version":"0.19.0","commit":"\{sha42}","status":"failed","failed_checks":[],"not_checked":[]},
    $|"platforms":{}}
  let parsed_empty_fail = @desktop.ReleaseList::parse(empty_fail)
  assert_true(parsed_empty_fail.latest().unwrap().failed)
  assert_eq(
    @desktop.ReleaseList::parse(parsed_empty_fail.to_json().stringify()),
    parsed_empty_fail,
  )
  // Malformed non-null latest raises WrongList instead of being silently dropped.
  let bad_latest =
    $|{"format":1,"channel":"insiders","version":"0.19.0",
    $|"latest":{"tag":"insiders-42","number":42},
    $|"platforms":{}}
  assert_true(
    (Ok(@desktop.ReleaseList::parse(bad_latest)) catch { e => Err(e) })
    is Err(WrongList(_)),
  )
}
