///|
fn path(text : String) -> ManagedPath raise {
  ManagedPath(text)
}

///|
fn test_tool(version : String) -> Tool raise {
  Tool("moonrockz/mission-control-tools", @contracts.Version::Version(version))
}

///|
fn bytes(text : String) -> Bytes {
  @utf8.encode(text)
}

///|
/// A small factory-like bundle with the skill `example` and an optional wrapper.
fn example_bundle(wrapper : Bool) -> Bundle raise {
  let files = [
    ManagedFile(path(".agents/skills/example/SKILL.md"), bytes("skill\n")),
  ]
  if wrapper {
    files.push(
      ManagedFile(path(".claude/skills/example/SKILL.md"), bytes("wrapper\n")),
    )
  }
  Bundle::Bundle(Factory, files~, known=[
    path(".agents/skills/example/SKILL.md"),
    path(".claude/skills/example/SKILL.md"),
  ])
}

///|
fn example_layout() -> LockLayout {
  factory_layout([SelectionRule("agents", ["claude", "codex"])])
}

///|
fn agents(ids : Array[String]) -> Selection {
  Selection::single("agents", ids)
}

///|
fn example_target(wrapper : Bool, ids : Array[String]) -> LockTarget raise {
  LockTarget(example_layout(), example_bundle(wrapper), agents(ids))
}

///|
test "a managed path refuses each forbidden form" {
  for
    text in [
      "", "a/", "/x", "a//b", "./a", "../x", "a/../b", "a\\b", "C:foo", "a:b", "a\u{0}b",
      "a\rb", "a\nb", "a\tb", "a\u{1f}b", "a\u{7f}b", ".", "..", "a/.", "a<b", "a>b",
      "a\"b", "a|b", "a?b", "a*b", "dir /file", "dir/file ", "dir./file", "dir/file.",
      "CON", "con", "Prn.txt", "a/AUX/b", "a/nul.md", "COM1", "com9.json", "COM\u{b9}",
      "COM\u{b9}.txt", "com\u{b2}.md", "COM\u{b3}", "LPT1", "lpt9.a.b", "LPT\u{b9}",
      "LPT\u{b2}", "lpt\u{b2}.txt", "LPT\u{b3}", "com\u{b3}.md", ".git", ".GIT",
      ".git/HEAD", "a/.git/config", ".gitattributes", ".gitignore", ".gitmodules",
      ".gitkeep", ".GITIGNORE", "GIT~1", "git~2.txt", "GiT~10", "a/GIT~1/config",
      "a/git~2.a.b", "a\u{80}b", "a\u{85}b", "a\u{9f}b", "a\u{061c}b", "a\u{200e}b",
      "a\u{200f}b", "a\u{2028}b", "a\u{2029}b", "a\u{202a}b", "a\u{202b}b", "a\u{202c}b",
      "a\u{202d}b", "a\u{202e}b", "a\u{2066}b", "a\u{2067}b", "a\u{2068}b", "a\u{2069}b",
    ] {
    let refused = try {
      let _ = ManagedPath(text)
      false
    } catch {
      _ => true
    }
    assert_true(refused, msg="accepted \{text.escape()}")
  }
  assert_eq(
    ManagedPath("openspec/schemas/moonrockz-design/LICENSE").text(),
    "openspec/schemas/moonrockz-design/LICENSE",
  )
  assert_eq(
    ManagedPath(".github/skills/mission-control/SKILL.md").text(),
    ".github/skills/mission-control/SKILL.md",
  )
  // Names that merely contain or extend a reserved stem are allowed.
  assert_eq(ManagedPath("a/console.md").text(), "a/console.md")
  assert_eq(ManagedPath("a/com10.txt").text(), "a/com10.txt")
  assert_eq(ManagedPath("a/git~.txt").text(), "a/git~.txt")
  assert_eq(ManagedPath("a/git~a.md").text(), "a/git~a.md")
  assert_eq(ManagedPath("a/mygit~1.md").text(), "a/mygit~1.md")
  assert_eq(ManagedPath(".agents/skills/x/SKILL.md").segments(), [
    ".agents", "skills", "x", "SKILL.md",
  ])
  assert_eq(
    ManagedPath(".config/factory.lock.json").next().text(),
    ".config/factory.lock.json.next",
  )
  assert_eq(ManagedPath(".github").next().text(), ".mc-next-.github")
  assert_eq(ManagedPath("a/.github").next().text(), "a/.mc-next-.github")
}

///|
test "a managed path error names its rule" {
  let messages = []
  for text in ["", "a//b", "../x", "C:x", "a/b ", "a/CON.txt", ".git/HEAD"] {
    let message = try {
      let _ = ManagedPath(text)
      ""
    } catch {
      error => error.message()
    }
    messages.push(message)
  }
  assert_eq(messages, [
    "a managed path is not empty", "the managed path \"a//b\" has an empty segment",
    "the managed path \"../x\" has a segment . or ..", "the managed path \"C:x\" has a forbidden character",
    "the managed path \"a/b \" has a segment ending with a space or a dot", "the managed path \"a/CON.txt\" has a Windows reserved device name",
    "the managed path \".git/HEAD\" has a Git metadata segment",
  ])
}

///|
test "a digest needs 64 lower-case hexadecimal characters" {
  for
    text in ["", "0".repeat(63), "0".repeat(65), "A".repeat(64), "g".repeat(64)] {
    let refused = try {
      let _ = Digest(text)
      false
    } catch {
      _ => true
    }
    assert_true(refused)
  }
  assert_eq(
    Digest::of(b"").text(),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
}

///|
test "a bundle refuses a path two times and knows its files first" {
  let refused = try {
    let _ = Bundle::Bundle(
      Factory,
      files=[ManagedFile(path("a"), b"1"), ManagedFile(path("a"), b"2")],
      known=[],
    )
    false
  } catch {
    _ => true
  }
  assert_true(refused)
  let bundle = Bundle::Bundle(
    HtmlDesign,
    files=[ManagedFile(path("b"), b"1")],
    known=[path("c"), path("b")],
  )
  assert_eq(bundle.known().map(p => p.text()), ["b", "c"])
}

///|
test "the LF form replaces only CRLF pairs" {
  assert_eq(lf_form(b"a\r\nb\rc\r\n"), b"a\nb\rc\n")
  assert_true(only_line_endings(b"a\r\nb\r\n", b"a\nb\n"))
  assert_false(only_line_endings(b"a\nb\n", b"a\nb\n"))
  assert_false(only_line_endings(b"a\r\nc\r\n", b"a\nb\n"))
}

///|
test "a factory lock round-trips with its selection" {
  let layout = example_layout()
  let text = lock_text(example_target(true, ["claude"]), test_tool("0.3.0"))
  let lock = parse_lock(layout, text)
  assert_eq(lock.name(), Factory)
  assert_true(lock.writer() == WrittenBy(test_tool("0.3.0")))
  assert_eq(lock.selection().get("agents"), Some(["claude"]))
  assert_eq(lock.unknown().length(), 0)
  assert_eq(lock.files().map(e => e.0.text()), [
    ".agents/skills/example/SKILL.md", ".claude/skills/example/SKILL.md",
  ])
  assert_true(
    text.has_prefix("{\n  \"format\": 1,\n  \"bundle\": \"factory\",\n"),
  )
}

///|
test "a selection refuses duplicate keys and a lock target enforces layout agreement" {
  let dup = try {
    let _ = Selection([("agents", ["claude"]), ("agents", ["codex"])])
    false
  } catch {
    DuplicateKey("agents") => true
    _ => false
  }
  assert_true(dup)
  let wrong_bundle = try {
    let _ = LockTarget(
      openspec_layout(),
      example_bundle(false),
      Selection::empty(),
    )
    false
  } catch {
    WrongBundle(Factory) => true
    _ => false
  }
  assert_true(wrong_bundle)
  let wrong_factory_bundle = try {
    let html = Bundle::Bundle(HtmlDesign, files=[], known=[])
    let _ = LockTarget(example_layout(), html, agents(["claude"]))
    false
  } catch {
    WrongBundle(HtmlDesign) => true
    _ => false
  }
  assert_true(wrong_factory_bundle)
  let unexpected_selection = try {
    let html = Bundle::Bundle(HtmlDesign, files=[], known=[])
    let _ = LockTarget(openspec_layout(), html, agents(["claude"]))
    false
  } catch {
    UnexpectedSelection => true
    _ => false
  }
  assert_true(unexpected_selection)
  for
    bad_selection in [
      Selection::empty(),
      agents([]),
      agents([""]),
      agents(["claude", "claude"]),
    ] {
    let rejected = try {
      let _ = LockTarget(example_layout(), example_bundle(false), bad_selection)
      false
    } catch {
      InvalidTargetSelection => true
      _ => false
    }
    assert_true(rejected)
  }
  let unknown_key = try {
    let _ = LockTarget(
      example_layout(),
      example_bundle(false),
      Selection([("agents", ["claude"]), ("profile", ["scala"])]),
    )
    false
  } catch {
    UnknownTargetChoice(Key("profile")) => true
    _ => false
  }
  assert_true(unknown_key)
  let unknown_value = try {
    let _ = LockTarget(example_layout(), example_bundle(false), agents(["zed"]))
    false
  } catch {
    UnknownTargetChoice(Value(key="agents", value="zed")) => true
    _ => false
  }
  assert_true(unknown_value)
}

///|
test "an OpenSpec lock reads format 1 for html-design only and format 2 for both schemas" {
  let layout = openspec_layout()
  let legacy = parse_lock(
    layout, "{\"format\": 1, \"extension\": \"html-design\", \"module\": \"moonrockz/openspec-ext\", \"version\": \"0.1.0\", \"files\": {}}",
  )
  assert_true(legacy.writer() == Script)
  let refused = try {
    let _ = parse_lock(
      layout, "{\"format\": 1, \"extension\": \"moonrockz-design\", \"module\": \"moonrockz/openspec-ext\", \"version\": \"0.1.0\", \"files\": {}}",
    )
    ""
  } catch {
    error => error.message()
  }
  assert_eq(
    refused, "the lock names moonrockz-design, which is not a bundle of the lock",
  )
  let current = parse_lock(
    layout, "{\"format\": 2, \"extension\": \"moonrockz-design\", \"tool\": \"moonrockz/mission-control-tools\", \"version\": \"0.3.0\", \"files\": {}}",
  )
  assert_eq(current.name(), MoonrockzDesign)
}

///|
test "a lock with a key that is not a managed path is unsupported" {
  let layout = example_layout()
  let digest = "0".repeat(64)
  for key in ["../x", "C:x", "a\nb", "/etc/passwd", "a\\b"] {
    let files = Json::object(Map::from_array([(key, Json::string(digest))]))
    let lock : Json = {
      "format": 1,
      "bundle": "factory",
      "tool": "moonrockz/mission-control-tools",
      "version": "0.3.0",
      "selection": { "agents": ["claude"] },
      "files": files,
    }
    let refused = try {
      let _ = parse_lock(layout, lock.stringify())
      None
    } catch {
      error => Some(error)
    }
    assert_true(refused is Some(InvalidPath(_)), msg="accepted \{key.escape()}")
  }
}

///|
test "a snapshot read keeps an unknown selection key and an unknown agent id" {
  let lock = parse_lock(
    example_layout(),
    "{\"format\": 1, \"bundle\": \"factory\", \"tool\": \"moonrockz/mission-control-tools\", \"version\": \"0.4.0\", \"selection\": {\"agents\": [\"claude\", \"zed\"], \"profile\": [\"scala\"]}, \"files\": {}}",
  )
  assert_true(
    lock.unknown() == [Value(key="agents", value="zed"), Key("profile")],
  )
  assert_eq(lock.selection().get("profile"), Some(["scala"]))
}

///|
test "lock errors name their rule" {
  let layout = example_layout()
  let cases = [
    ("x", "the lock is not JSON"),
    ("[]", "the lock has no valid field `format`"),
    ("{\"format\": 2}", "the lock format 2 is not supported"),
    (
      "{\"format\": 1, \"bundle\": \"other\"}", "the lock names other, which is not a bundle of the lock",
    ),
    (
      "{\"format\": 1, \"bundle\": \"factory\", \"version\": \"x\", \"tool\": \"a/b\"}",
      "the lock version x is not X.Y.Z",
    ),
    (
      "{\"format\": 1, \"bundle\": \"factory\", \"version\": \"0.1.0\", \"tool\": \"A\"}",
      "the lock tool A is not owner/name",
    ),
    (
      "{\"format\": 1, \"bundle\": \"factory\", \"version\": \"0.1.0\", \"tool\": \"a/b\", \"selection\": {\"agents\": [1]}, \"files\": {}}",
      "the lock selection is missing a required key or has an invalid list of strings",
    ),
    (
      "{\"format\": 1, \"bundle\": \"factory\", \"version\": \"0.1.0\", \"tool\": \"a/b\", \"selection\": {}, \"files\": {}}",
      "the lock selection is missing a required key or has an invalid list of strings",
    ),
    (
      "{\"format\": 1, \"bundle\": \"factory\", \"version\": \"0.1.0\", \"tool\": \"a/b\", \"selection\": {\"agents\": []}, \"files\": {}}",
      "the lock selection is missing a required key or has an invalid list of strings",
    ),
    (
      "{\"format\": 1, \"bundle\": \"factory\", \"version\": \"0.1.0\", \"tool\": \"a/b\", \"selection\": {\"agents\": [\"claude\", \"claude\"]}, \"files\": {}}",
      "the lock selection is missing a required key or has an invalid list of strings",
    ),
    (
      "{\"format\": 1, \"bundle\": \"factory\", \"version\": \"0.1.0\", \"tool\": \"a/b\", \"selection\": {\"agents\": [\"\"]}, \"files\": {}}",
      "the lock selection is missing a required key or has an invalid list of strings",
    ),
    (
      "{\"format\": 1, \"bundle\": \"factory\", \"version\": \"0.1.0\", \"tool\": \"a/b\", \"selection\": {\"agents\": [\"claude\"]}, \"files\": {\"a\": \"x\"}}",
      "the lock digest of \"a\" is not a SHA-256",
    ),
    (
      "{\"format\": 1, \"bundle\": \"factory\", \"version\": \"0.1.0\", \"tool\": \"a/b\", \"selection\": {\"agents\": [\"claude\"]}, \"files\": {}, \"profile\": 1}",
      "the lock has an unsupported top-level field \"profile\"",
    ),
  ]
  for case in cases {
    let message = try {
      let _ = parse_lock(layout, case.0)
      ""
    } catch {
      error => error.message()
    }
    assert_eq(message, case.1)
  }
}

///|
test "an absent retired file is a no-op" {
  let layout = example_layout()
  let previous = read_lock(
    layout,
    Some(lock_text(example_target(true, ["claude"]), test_tool("0.3.0"))),
  )
  let disk : Map[String, Bytes] = {
    ".agents/skills/example/SKILL.md": b"skill\n",
  }
  let plan = plan_install(
    target=example_target(false, ["codex"]),
    tool=test_tool("0.3.0"),
    previous~,
    current=p => disk.get(p.text()),
  )
  assert_eq(plan.writes().length(), 0)
  assert_eq(plan.deletes().length(), 0)
  assert_false(plan.lock().contains(".claude"))
}

///|
test "an unchanged retired file is deleted and an edited one refuses the install" {
  let layout = example_layout()
  let previous = read_lock(
    layout,
    Some(lock_text(example_target(true, ["claude"]), test_tool("0.3.0"))),
  )
  let disk : Map[String, Bytes] = {
    ".agents/skills/example/SKILL.md": b"skill\n",
    ".claude/skills/example/SKILL.md": b"wrapper\n",
  }
  let plan = plan_install(
    target=example_target(false, ["codex"]),
    tool=test_tool("0.3.0"),
    previous~,
    current=p => disk.get(p.text()),
  )
  assert_eq(plan.deletes().map(p => p.text()), [
    ".claude/skills/example/SKILL.md",
  ])
  disk.set(".claude/skills/example/SKILL.md", b"edited\n")
  let refused = try {
    let _ = plan_install(
      target=example_target(false, ["codex"]),
      tool=test_tool("0.3.0"),
      previous~,
      current=p => disk.get(p.text()),
    )
    None
  } catch {
    error => Some(error)
  }
  assert_true(
    refused is Some(EditedRetired(p)) &&
    p.text() == ".claude/skills/example/SKILL.md",
  )
}

///|
test "a CRLF copy with no lock refuses with line endings" {
  let disk : Map[String, Bytes] = {
    ".agents/skills/example/SKILL.md": b"skill\r\n",
  }
  let refused = try {
    let _ = plan_install(
      target=example_target(false, ["codex"]),
      tool=test_tool("0.3.0"),
      previous=NoLock,
      current=p => disk.get(p.text()),
    )
    None
  } catch {
    error => Some(error)
  }
  assert_true(refused is Some(LineEndings(_)))
  disk.set(".agents/skills/example/SKILL.md", b"other\n")
  let refused = try {
    let _ = plan_install(
      target=example_target(false, ["codex"]),
      tool=test_tool("0.3.0"),
      previous=NoLock,
      current=p => disk.get(p.text()),
    )
    None
  } catch {
    error => Some(error)
  }
  assert_true(refused is Some(LocalEdit(_)))
}

///|
test "lock refusals come before file refusals and read no file" {
  let layout = example_layout()
  let tool = test_tool("0.3.0")
  let target = example_target(false, ["codex"])
  let reads = []
  let current = (p : ManagedPath) => {
    reads.push(p.text())
    Some(b"edited")
  }
  let cases : Array[(String, (Refusal) -> Bool)] = [
    ("{}", r => r is UnsupportedLock(_)),
    (
      "{\"format\": 1, \"bundle\": \"factory\", \"tool\": \"moonrockz/mission-control-tools\", \"version\": \"0.4.0\", \"selection\": {\"profile\": []}, \"files\": {}}",
      r => r is UnsupportedLock(InvalidSelection),
    ),
    (
      "{\"format\": 1, \"bundle\": \"factory\", \"tool\": \"moonrockz/mission-control-tools\", \"version\": \"0.4.0\", \"selection\": {\"agents\": [\"claude\"], \"profile\": []}, \"files\": {}}",
      r => r is UnknownSelection(Key("profile")),
    ),
    (
      "{\"format\": 1, \"bundle\": \"factory\", \"tool\": \"moonrockz/mission-control-tools\", \"version\": \"0.4.0\", \"selection\": {\"agents\": [\"zed\"]}, \"files\": {}}",
      r => r is UnknownSelection(Value(key="agents", value="zed")),
    ),
    (
      "{\"format\": 1, \"bundle\": \"factory\", \"tool\": \"moonrockz/mission-control-tools\", \"version\": \"0.4.0\", \"selection\": {\"agents\": [\"claude\"]}, \"files\": {\"new/file\": \"\{"0".repeat(64)}\"}}",
      r => r is UnknownLockedPath(p) && p.text() == "new/file",
    ),
  ]
  for case in cases {
    let previous = read_lock(layout, Some(case.0))
    assert_eq(install_reads(example_bundle(false), previous).length(), 0)
    let refused = try {
      let _ = plan_install(target~, tool~, previous~, current~)
      None
    } catch {
      error => Some(error)
    }
    assert_true(refused is Some(r) && (case.1)(r), msg=case.0)
  }
  assert_eq(reads.length(), 0)
}

///|
test "a lock of the other schema refuses a schema change" {
  let layout = openspec_layout()
  let previous = read_lock(
    layout,
    Some(
      "{\"format\": 2, \"extension\": \"html-design\", \"tool\": \"moonrockz/mission-control-tools\", \"version\": \"0.2.0\", \"files\": {}}",
    ),
  )
  let bundle = Bundle::Bundle(MoonrockzDesign, files=[], known=[])
  let target = LockTarget(layout, bundle, Selection::empty())
  let tool = test_tool("0.3.0")
  let refused = try {
    let _ = plan_install(target~, tool~, previous~, current=_ => None)
    None
  } catch {
    error => Some(error)
  }
  assert_true(
    refused is Some(SchemaChange(locked=HtmlDesign, selected=MoonrockzDesign)),
  )
}

///|
fn check_example(
  lock : String?,
  disk : Map[String, Bytes],
  level : CheckLevel,
) -> Array[String] {
  check(
    layout=example_layout(),
    bundle=s => {
      let wrapper = s.get("agents").unwrap_or([]).contains("claude")
      try! example_bundle(wrapper)
    },
    expected=Factory,
    lock~,
    file=p => disk.get(p.text()),
    level~,
  ).map(p => {
    let where_ = p.file_path().map(p => " " + p.text()).unwrap_or("")
    p.code() + where_
  })
}

///|
test "a factory check reports lock problems and then the locked files in path order" {
  let lock = lock_text(example_target(true, ["claude"]), test_tool("0.3.0"))
  let disk : Map[String, Bytes] = {
    ".agents/skills/example/SKILL.md": b"skill\n",
    ".claude/skills/example/SKILL.md": b"wrapper\n",
  }
  assert_eq(check_example(Some(lock), disk, SnapshotLevel), [])
  assert_eq(check_example(Some(lock), disk, BundleLevel(test_tool("0.3.0"))), [])
  assert_eq(check_example(None, disk, SnapshotLevel), [
    "missing-file .config/factory.lock.json",
  ])
  disk.remove(".claude/skills/example/SKILL.md")
  disk.set(".agents/skills/example/SKILL.md", b"skill\r\n")
  assert_eq(check_example(Some(lock), disk, BundleLevel(test_tool("0.4.0"))), [
    "tool-version", "line-endings .agents/skills/example/SKILL.md", "missing-file .claude/skills/example/SKILL.md",
  ])
  disk.set(".agents/skills/example/SKILL.md", b"edit\n")
  assert_eq(check_example(Some(lock), disk, SnapshotLevel), [
    "drift .agents/skills/example/SKILL.md", "missing-file .claude/skills/example/SKILL.md",
  ])
}

///|
test "a factory bundle check of the same version reports the file set, bundle drift and an unknown choice" {
  let layout = example_layout()
  let tool = test_tool("0.3.0")
  let lock = lock_text(example_target(false, ["claude"]), tool)
  let disk : Map[String, Bytes] = {
    ".agents/skills/example/SKILL.md": b"skill\n",
  }
  assert_eq(check_example(Some(lock), disk, SnapshotLevel), [])
  assert_eq(check_example(Some(lock), disk, BundleLevel(tool)), ["file-set"])
  let relocked = lock.replace(
    old=Digest::of(b"skill\n").text(),
    new=Digest::of(b"local\n").text(),
  )
  disk.set(".agents/skills/example/SKILL.md", b"local\n")
  let narrow = relocked.replace(old="\"claude\"", new="\"codex\"")
  assert_eq(check_example(Some(narrow), disk, BundleLevel(tool)), [
    "bundle-drift .agents/skills/example/SKILL.md",
  ])
  let unknown = narrow.replace(old="\"codex\"", new="\"zed\"")
  assert_eq(check_example(Some(unknown), disk, SnapshotLevel), [])
  assert_eq(check_example(Some(unknown), disk, BundleLevel(tool)), [
    "unsupported-lock",
  ])
  // `check_reads` uses the same lock decision, so an unknown agent at the same version reads no
  // locked file.
  let reads = check_reads(
    layout~,
    bundle=_ => try! example_bundle(false),
    expected=Factory,
    lock=Some(unknown),
    level=BundleLevel(tool),
  )
  assert_eq(reads.length(), 0)
}

///|
test "a lock with an unknown top-level field is unsupported across all layouts while selection remains open" {
  let factory = example_layout()
  let openspec = openspec_layout()
  for
    case in [
      (
        factory, "{\"format\": 1, \"bundle\": \"factory\", \"tool\": \"moonrockz/mission-control-tools\", \"version\": \"0.3.0\", \"selection\": {\"agents\": [\"claude\"]}, \"files\": {}, \"profile\": 1}",
        "profile",
      ),
      (
        openspec, "{\"format\": 2, \"extension\": \"moonrockz-design\", \"tool\": \"moonrockz/mission-control-tools\", \"version\": \"0.3.0\", \"files\": {}, \"selection\": {\"agents\": [\"claude\"]}}",
        "selection",
      ),
      (
        openspec, "{\"format\": 1, \"extension\": \"html-design\", \"module\": \"moonrockz/openspec-ext\", \"version\": \"0.1.0\", \"files\": {}, \"extra\": true}",
        "extra",
      ),
    ] {
    let (layout, text, field) = case
    assert_true(
      read_lock(layout, Some(text)) is Unsupported(UnknownTopLevelField(name)) &&
      name == field,
      msg=field,
    )
  }
}

///|
fn profile_layout(required_at_same_version~ : Bool = true) -> LockLayout {
  factory_layout([
    SelectionRule("agents", ["claude", "codex"]),
    SelectionRule::single(
      "profile",
      ["moonbit", "scala3-sbt-kyo", "custom"],
      required_at_same_version~,
    ),
  ])
}

///|
test "single-valued selection rules enforce LockTarget cardinality and same-version presence" {
  let layout = profile_layout()
  let bundle = example_bundle(false)
  // Valid single profile passes.
  let valid = Selection([("agents", ["claude"]), ("profile", ["moonbit"])])
  let _ = LockTarget(layout, bundle, valid)
  // Missing, empty, or multi-valued profile is rejected.
  for
    bad in [
      agents(["claude"]),
      Selection([("agents", ["claude"]), ("profile", [])]),
      Selection([("agents", ["claude"]), ("profile", ["moonbit", "custom"])]),
    ] {
    let rejected = try {
      let _ = LockTarget(layout, bundle, bad)
      false
    } catch {
      InvalidTargetSelection => true
      _ => false
    }
    assert_true(rejected)
  }
  // Unknown single value reports UnknownTargetChoice.
  let unknown = try {
    let _ = LockTarget(
      layout,
      bundle,
      Selection([("agents", ["claude"]), ("profile", ["rust-cargo"])]),
    )
    false
  } catch {
    UnknownTargetChoice(Value(key="profile", value="rust-cargo")) => true
    _ => false
  }
  assert_true(unknown)
  // Optional single rule allows omission, but still rejects empty or two values when present.
  let optional = profile_layout(required_at_same_version=false)
  let _ = LockTarget(optional, bundle, agents(["claude"]))
  for
    bad in [
      Selection([("agents", ["claude"]), ("profile", [])]),
      Selection([("agents", ["claude"]), ("profile", ["moonbit", "custom"])]),
    ] {
    let rejected = try {
      let _ = LockTarget(optional, bundle, bad)
      false
    } catch {
      InvalidTargetSelection => true
      _ => false
    }
    assert_true(rejected)
  }
}

///|
test "a single-valued rule keeps 0.3.0 locks backward-compatible and rejects malformed same-version locks with zero reads" {
  let layout_030 = example_layout()
  let layout_040 = profile_layout()
  let tool_030 = test_tool("0.3.0")
  let tool_040 = test_tool("0.4.0")
  let disk : Map[String, Bytes] = {
    ".agents/skills/example/SKILL.md": b"skill\n",
  }
  // 0.3.0 lock without profile: snapshot passes, cross-version bundle reports only ToolVersion.
  let lock_030 = lock_text(example_target(false, ["codex"]), tool_030)
  let snap_problems = check(
    layout=layout_040,
    bundle=_ => try! example_bundle(false),
    expected=Factory,
    lock=Some(lock_030),
    file=p => disk.get(p.text()),
    level=SnapshotLevel,
  )
  assert_eq(snap_problems.length(), 0)
  let cross_problems = check(
    layout=layout_040,
    bundle=_ => try! example_bundle(false),
    expected=Factory,
    lock=Some(lock_030),
    file=p => disk.get(p.text()),
    level=BundleLevel(tool_040),
  )
  assert_eq(cross_problems.map(p => p.code()), ["tool-version"])
  // Same-version 0.4.0 locks that omit profile, set [], or set two profiles report
  // UnsupportedLock and perform zero file reads.
  let same_ver_no_profile = lock_text(
    LockTarget(layout_030, example_bundle(false), agents(["codex"])),
    tool_040,
  )
  let valid_040 = lock_text(
    LockTarget(
      layout_040,
      example_bundle(false),
      Selection([("agents", ["codex"]), ("profile", ["moonbit"])]),
    ),
    tool_040,
  )
  let empty_profile = valid_040.replace(old="\"moonbit\"", new="")
  let two_profiles = valid_040.replace(
    old="\"moonbit\"",
    new="\"moonbit\", \"custom\"",
  )
  for bad_lock in [same_ver_no_profile, empty_profile, two_profiles] {
    let reads = []
    let problems = check(
      layout=layout_040,
      bundle=_ => try! example_bundle(false),
      expected=Factory,
      lock=Some(bad_lock),
      file=p => {
        reads.push(p.text())
        disk.get(p.text())
      },
      level=BundleLevel(tool_040),
    )
    assert_eq(problems.map(p => p.code()), ["unsupported-lock"], msg=bad_lock)
    assert_eq(reads.length(), 0, msg=bad_lock)
    let planned_reads = check_reads(
      layout=layout_040,
      bundle=_ => try! example_bundle(false),
      expected=Factory,
      lock=Some(bad_lock),
      level=BundleLevel(tool_040),
    )
    assert_eq(planned_reads.length(), 0, msg=bad_lock)
  }
}
