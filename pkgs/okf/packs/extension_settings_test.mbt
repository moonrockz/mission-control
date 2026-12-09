///|
/// The `kb` section with one table `kb.extensions.<name>`.
fn es_section(name : String, fields : Map[String, Json]) -> Json {
  let tables : Map[String, Json] = Map::from_array([
    (name, Json::object(fields)),
  ])
  Json::object({ "extensions": Json::object(tables) })
}

///|
/// The decoded section, with the configuration file as the origin of each key.
fn es_decode(json : Json) -> (@packs.KbSettings, Array[@packs.SettingProblem]) {
  @packs.KbSettings::of_json(json, origin=_ => Some("mission-control.toml"))
}

///|
fn es_keys(problems : Array[@packs.SettingProblem]) -> Array[String] {
  problems.map(problem => problem.key)
}

///|
test "Extension declarations: declaration with limits" {
  let (settings, problems) = es_decode(
    es_section("team-notes", {
      "file": Json::string("extensions/team-notes.wasm"),
      "memory_mib": Json::number(128.0),
      "deadline_ms": Json::number(5000.0),
    }),
  )
  @expect.expect_all(s => {
    s.expect(problems).to_equal([])
    s.expect(settings.extensions.length()).to_equal(1)
    let declaration = settings.extensions[0]
    s.expect(declaration.name.as_str()).to_equal("team-notes")
    s.expect(declaration.file.as_str()).to_equal("extensions/team-notes.wasm")
    s.expect(declaration.digest).to_equal(None)
    s.expect(declaration.limits.memory().mebibytes()).to_equal(128)
    s
    .expect(declaration.limits.instructions().instructions())
    .to_equal(500000000L)
    s.expect(declaration.limits.deadline().milliseconds()).to_equal(5000)
    s.expect(declaration.limits.total().milliseconds()).to_equal(120000)
    s
    .expect(settings.origin_of("kb.extensions.team-notes.file"))
    .to_equal(
      Some(
        Setting(
          file="mission-control.toml",
          key="kb.extensions.team-notes.file",
        ),
      ),
    )
    s
    .expect(settings.origin_of("kb.extensions.team-notes.memory_mib"))
    .to_equal(
      Some(
        Setting(
          file="mission-control.toml",
          key="kb.extensions.team-notes.memory_mib",
        ),
      ),
    )
    s
    .expect(settings.origin_of("kb.extensions.team-notes.sha256"))
    .to_equal(None)
  })
}

///|
test "Extension declarations: each key of a declaration" {
  let digest = "9f2c".repeat(16)
  let (settings, problems) = es_decode(
    es_section("team-notes", {
      "file": Json::string("/opt/ext/team-notes.wasm"),
      "sha256": Json::string(digest),
      "memory_mib": Json::string("1"),
      "instructions": Json::number(20000000000.0),
      "deadline_ms": Json::number(100.0),
      "total_ms": Json::number(3600000.0),
    }),
  )
  @expect.expect_all(s => {
    s.expect(problems).to_equal([])
    let declaration = settings.extensions[0]
    s.expect(declaration.digest.map(d => d.as_str())).to_equal(Some(digest))
    s.expect(declaration.limits.memory().mebibytes()).to_equal(1)
    s
    .expect(declaration.limits.instructions().instructions())
    .to_equal(20000000000L)
    s.expect(declaration.limits.deadline().milliseconds()).to_equal(100)
    s.expect(declaration.limits.total().milliseconds()).to_equal(3600000)
  })
}

///|
test "Extension declarations: name that is not an extension name" {
  let (settings, problems) = es_decode(
    es_section("Team_Notes", { "file": Json::string("notes.wasm") }),
  )
  @expect.expect_all(s => {
    s.expect(settings.extensions.length()).to_equal(0)
    s.expect(es_keys(problems)).to_equal(["kb.extensions.Team_Notes"])
    s.expect(problems[0].origin).to_equal(Some("mission-control.toml"))
  })
}

///|
test "Extension declarations: digest that is not a digest" {
  let (settings, problems) = es_decode(
    es_section("team-notes", {
      "file": Json::string("notes.wasm"),
      "sha256": Json::string("abc"),
    }),
  )
  @expect.expect_all(s => {
    s.expect(settings.extensions.length()).to_equal(0)
    s.expect(es_keys(problems)).to_equal(["kb.extensions.team-notes.sha256"])
  })
}

///|
test "Extension declarations: limit outside its range" {
  let (settings, problems) = es_decode(
    es_section("team-notes", {
      "file": Json::string("notes.wasm"),
      "memory_mib": Json::number(4096.0),
    }),
  )
  @expect.expect_all(s => {
    s.expect(settings.extensions.length()).to_equal(0)
    s
    .expect(es_keys(problems))
    .to_equal(["kb.extensions.team-notes.memory_mib"])
    s
    .expect(problems[0].message)
    .to_equal(
      "`kb.extensions.team-notes.memory_mib` must be a whole number from 1 to 1024",
    )
  })
}

///|
test "Extension declarations: each limit refuses a number outside its range" {
  let cases : Array[(String, Json)] = [
    ("memory_mib", Json::number(0.0)),
    ("instructions", Json::number(999999.0)),
    ("instructions", Json::number(20000000001.0)),
    ("deadline_ms", Json::number(99.0)),
    ("deadline_ms", Json::number(300001.0)),
    ("total_ms", Json::number(999.0)),
    ("total_ms", Json::number(3600001.0)),
    ("memory_mib", Json::number(1.5)),
    ("memory_mib", Json::string("many")),
    ("deadline_ms", Json::number(-1.0)),
    ("instructions", Json::number(99999999999999999999.0)),
  ]
  @expect.expect_all(s => {
    for pair in cases {
      let (key, value) = pair
      let fields : Map[String, Json] = Map::from_array([
        ("file", Json::string("notes.wasm")),
        (key, value),
      ])
      let (settings, problems) = es_decode(es_section("team-notes", fields))
      s.expect(settings.extensions.length()).to_equal(0)
      s.expect(es_keys(problems)).to_equal(["kb.extensions.team-notes.\{key}"])
    }
  })
}

///|
test "Extension declarations: unknown key in a declaration" {
  let (settings, problems) = es_decode(
    es_section("team-notes", {
      "file": Json::string("notes.wasm"),
      "network": Json::string("allow"),
    }),
  )
  @expect.expect_all(s => {
    s.expect(settings.extensions.length()).to_equal(0)
    s.expect(es_keys(problems)).to_equal(["kb.extensions.team-notes.network"])
  })
}

///|
test "Extension declarations: declaration without a file" {
  let (settings, problems) = es_decode(
    es_section("team-notes", { "memory_mib": Json::number(128.0) }),
  )
  let (empty, empty_problems) = es_decode(
    es_section("team-notes", { "file": Json::string("") }),
  )
  let (wrong, wrong_problems) = es_decode(
    Json::object({
      "extensions": Json::object({ "team-notes": Json::string("notes.wasm") }),
    }),
  )
  @expect.expect_all(s => {
    s.expect(settings.extensions.length()).to_equal(0)
    s.expect(es_keys(problems)).to_equal(["kb.extensions.team-notes.file"])
    s.expect(empty.extensions.length()).to_equal(0)
    s
    .expect(es_keys(empty_problems))
    .to_equal(["kb.extensions.team-notes.file"])
    s.expect(wrong.extensions.length()).to_equal(0)
    s.expect(es_keys(wrong_problems)).to_equal(["kb.extensions.team-notes"])
  })
}

///|
test "Extension declarations: a wrong declaration does not remove a valid one" {
  let (settings, problems) = es_decode(
    Json::object({
      "use": Json::array([Json::string("openspec")]),
      "extensions": Json::object({
        "team-score": Json::object({ "file": Json::string("score.wasm") }),
        "team-notes": Json::object({
          "file": Json::string("notes.wasm"),
          "sha256": Json::string("abc"),
        }),
        "team-facts": Json::object({ "file": Json::string("facts.wasm") }),
      }),
    }),
  )
  @expect.expect_all(s => {
    s
    .expect(settings.extensions.map(d => d.name.as_str()))
    .to_equal(["team-facts", "team-score"])
    s.expect(es_keys(problems)).to_equal(["kb.extensions.team-notes.sha256"])
    s.expect(settings.uses.length()).to_equal(1)
    s.expect(settings.is_empty()).to_equal(false)
  })
}

///|
test "Knowledge settings: extensions key is a known key" {
  let (_, problems) = es_decode(
    es_section("team-notes", {
      "file": Json::string("extensions/team-notes.wasm"),
    }),
  )
  assert_eq(problems, [])
}

///|
test "Places that cannot declare an extension: key in a bundle" {
  let knowledge = @okf.discover(
    @okf.DocumentSet::of_texts([
      (
        "team-x/index.md", "---\nokf_version: \"0.3\"\nx-mission-control:\n  extensions:\n    team-notes:\n      file: notes.wasm\n---\n",
      ),
    ]),
  )
  let bundle = knowledge.bundles()[0]
  let (settings, problems) = @packs.KbSettings::of_bundle(bundle)
  @expect.expect_all(s => {
    s.expect(settings.extensions.length()).to_equal(0)
    s.expect(es_keys(problems)).to_equal(["x-mission-control.extensions"])
    s.expect(settings.is_empty()).to_equal(true)
  })
}

///|
test "Extension declarations: file with the separator of Windows" {
  // A file that writes `\` names the same module in each program and on each system.
  @expect.expect(@packs.ExtensionFile("ext\\team\\a.wasm").as_str()).to_equal(
    "ext/team/a.wasm",
  )
  @expect.expect(@packs.ExtensionFile("ext\\a.wasm")).to_equal(
    @packs.ExtensionFile("ext/a.wasm"),
  )
  @expect.expect(@packs.ExtensionFile("ext\\a.wasm").is_absolute()).to_equal(
    false,
  )
  @expect.expect(
    @packs.ExtensionFile("\\\\server\\share\\a.wasm").is_absolute(),
  ).to_equal(true)
  @expect.expect(@packs.ExtensionFile("c:\\ext\\a.wasm").is_absolute()).to_equal(
    true,
  )
}
