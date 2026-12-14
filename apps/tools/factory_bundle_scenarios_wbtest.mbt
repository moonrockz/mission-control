// One test for each scenario of the merged `tools/factory-bundle` spec, with the name of the
// scenario. `tests/okf-openspec-acceptance` compares the names with the merged spec. The tests
// use a test factory bundle with the skill `example`, built-in profiles, and template so that
// they do not depend on the content of the release.

///|
let example_skill : String =
  #|---
  #|name: example
  #|description: Use the example skill in the tests of the factory bundle.
  #|---
  #|
  #|# Example
  #|

///|
let skill_path = ".agents/skills/example/SKILL.md"

///|
let notes_path = ".agents/skills/example/references/notes.md"

///|
let profile_path = ".agents/factory/profile.md"

///|
let template_path = ".agents/factory/SOFTWARE_FACTORY.template.md"

///|
let claude_wrapper = ".claude/skills/example/SKILL.md"

///|
let factory_lock = ".config/factory.lock.json"

///|
fn example_sources(grown~ : Bool = false) -> Array[(String, String)] {
  let sources = [
    ("skills/example/SKILL.md", example_skill),
    ("skills/example/references/notes.md", "Notes.\n"),
    ("profiles/moonbit.md", "# Factory language profile: moonbit\n"),
    (
      "profiles/scala3-sbt-kyo.md", "# Factory language profile: scala3-sbt-kyo\n",
    ),
    ("templates/SOFTWARE_FACTORY.template.md", "# Software factory\n"),
  ]
  if grown {
    sources.push(
      (
        "skills/extra/SKILL.md",
        example_skill.replace(old="name: example", new="name: extra"),
      ),
    )
  }
  sources
}

///|
/// The test factory bundle, or the bundle of a later release with one more skill.
fn example(grown~ : Bool = false) -> (@bundle.Selection) -> @bundle.Bundle {
  selection => {
    @factory_bundle.bundle_of(example_sources(grown~), selection) catch {
      error => abort(error.message())
    }
  }
}

///|
fn agents(value : String) -> ReadOnlyArray[@factory_bundle.Agent] {
  let parsed = @factory_bundle.parse_agents(value) catch {
    error => abort(error.message())
  }
  ReadOnlyArray::from_array(parsed)
}

///|
async fn install_example(
  root : String,
  value : String?,
  profile~ : @factory_bundle.Profile? = Some(Scala3SbtKyo),
  grown~ : Bool = false,
) -> Outcome {
  install_factory(
    @extension.RepositoryPath(root),
    value.map(agents),
    profile,
    bundle=example(grown~),
  )
}

///|
async fn check_example(
  root : String,
  scope : CheckScope,
  format~ : Format = Text,
  grown~ : Bool = false,
) -> Outcome {
  check_factory(
    @extension.RepositoryPath(root),
    scope,
    format,
    bundle=example(grown~),
  )
}

///|
/// Each file under `root` with its text, by relative path.
async fn files_of(root : String) -> Map[String, String] {
  let files : Map[String, String] = Map([])
  async fn visit(relative : String) -> Unit {
    let folder = if relative == "" { root } else { "\{root}/\{relative}" }
    for name in @async_fs.readdir(folder, include_hidden=true, sort=true) {
      let path = if relative == "" { name } else { "\{relative}/\{name}" }
      if @async_fs.kind("\{root}/\{path}", follow_symlink=false) is Directory {
        visit(path)
      } else {
        files[path] = @async_fs.read_file("\{root}/\{path}").text()
      }
    }
  }

  visit("")
  files
}

///|
/// Change the lock of the factory bundle in place.
async fn edit_lock(root : String, edit : (Map[String, Json]) -> Unit) -> Unit {
  let text = @async_fs.read_file("\{root}/\{factory_lock}").text()
  let fields = lock_json(text)
  edit(fields)
  @async_fs.write_file(
    "\{root}/\{factory_lock}",
    Json::object(fields).stringify(indent=2) + "\n",
  )
}

///|
fn lock_json(text : String) -> Map[String, Json] {
  let json = @json.parse(text) catch { _ => abort("the lock is not JSON") }
  guard json is Object(fields) else { abort("the lock is not a JSON object") }
  fields
}

///|
fn selection_json(fields : Map[String, Json]) -> Json? {
  fields.get("selection")
}

///|
fn set_selection(
  fields : Map[String, Json],
  key : String,
  values : Array[String],
) -> Unit {
  guard fields.get("selection") is Some(Object(selection)) else {
    abort("no selection")
  }
  selection[key] = Json(values)
}

///|
fn remove_selection(fields : Map[String, Json], key : String) -> Unit {
  guard fields.get("selection") is Some(Object(selection)) else {
    abort("no selection")
  }
  selection.remove(key)
}

///|
fn release(version : String) -> String {
  "mission-control-tools \{version}"
}

///|
fn tool_version_line(recorded : String) -> String {
  "mission-control-tools factory: Factory lock records \{release(recorded)}; this is \{release(tools_version)}. Run mission-control-tools factory install."
}

///|
async test "Fresh consumer repository" {
  let root = @async_fs.tmpdir(prefix="factory-fresh")
  defer @async_fs.rmdir(root, recursive=true)
  let outcome = install_example(
    root,
    Some("claude,codex"),
    profile=Some(Scala3SbtKyo),
  )
  let files = files_of(root).keys().collect()
  files.sort_by((a, b) => a.lexical_compare(b))
  assert_true(outcome.exit_code is Success)
  assert_eq(outcome.stdout, ["factory: OK (\{release(tools_version)})"])
  assert_eq(files, [
    template_path, profile_path, skill_path, notes_path, claude_wrapper, factory_lock,
  ])
}

///|
async test "No MoonBit toolchain" {
  // The bundle is in the binary and the host reads and writes files only; it starts no process.
  // The release smoke check runs the real binary with no `moon` command on the path.
  let root = @async_fs.tmpdir(prefix="factory-no-moon")
  defer @async_fs.rmdir(root, recursive=true)
  let installed = install_example(root, Some("codex"))
  let checked = check_example(root, Bundle)
  assert_true(installed.exit_code is Success)
  assert_eq(checked.stdout, ["factory snapshot: OK"])
}

///|
async test "All agent tools" {
  let root = @async_fs.tmpdir(prefix="factory-all")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = install_example(root, Some("all"), profile=Some(Scala3SbtKyo))
  let files = files_of(root)
  let lock = lock_json(files[factory_lock])
  assert_eq(
    selection_json(lock),
    Some({
      "agents": Json(@factory_bundle.Agent::all().map(agent => agent.id())),
      "profile": ["scala3-sbt-kyo"],
    }),
  )
  let wrappers = files
    .keys()
    .filter(path => {
      path.has_suffix("/skills/example/SKILL.md") && path != skill_path
    })
    .collect()
  wrappers.sort_by((a, b) => a.lexical_compare(b))
  assert_eq(wrappers, [
    ".claude/skills/example/SKILL.md", ".cursor/skills/example/SKILL.md", ".gemini/skills/example/SKILL.md",
    ".github/skills/example/SKILL.md", ".grok/skills/example/SKILL.md", ".opencode/skills/example/SKILL.md",
  ])
}

///|
async test "Unknown agent id" {
  let outcome = run_line([
    "factory", "install", "--agents", "claude,vim", "--profile", "scala3-sbt-kyo",
  ])
  assert_true(outcome.exit_code is Usage)
  assert_eq(outcome.stderr[0], "mission-control-tools: unknown agent 'vim'")
  assert_eq(outcome.stderr[1], usage())
}

///|
async test "Order of the list" {
  let root = @async_fs.tmpdir(prefix="factory-order")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = install_example(
    root,
    Some("codex,claude"),
    profile=Some(Scala3SbtKyo),
  )
  let lock = lock_json(files_of(root)[factory_lock])
  assert_eq(
    selection_json(lock),
    Some({ "agents": ["claude", "codex"], "profile": ["scala3-sbt-kyo"] }),
  )
}

///|
async test "Malformed lists" {
  for value in ["", "claude,", "claude,claude", "all,claude"] {
    let outcome = run_line(["factory", "install", "--agents", value])
    assert_true(outcome.exit_code is Usage, msg=value)
    assert_eq(
      outcome.stderr[0],
      "mission-control-tools: invalid agent list '\{value}'",
    )
  }
}

///|
async test "Update keeps the selection" {
  let root = @async_fs.tmpdir(prefix="factory-update")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = install_example(
    root,
    Some("claude,cursor"),
    profile=Some(Scala3SbtKyo),
  )
  // The lock of an earlier tool version.
  edit_lock(root, fields => fields["version"] = "0.1.0")
  let outcome = install_example(root, None, profile=None)
  let files = files_of(root)
  let lock = lock_json(files[factory_lock])
  assert_true(outcome.exit_code is Success)
  assert_eq(lock.get("version"), Some(Json(tools_version)))
  assert_eq(
    selection_json(lock),
    Some({ "agents": ["claude", "cursor"], "profile": ["scala3-sbt-kyo"] }),
  )
  assert_true(files.contains(".cursor/skills/example/SKILL.md"))
  assert_true(files.contains(claude_wrapper))
  assert_true(files.contains(profile_path))
  assert_true(files.contains(template_path))
}

///|
async test "First install without a selection" {
  let root = @async_fs.tmpdir(prefix="factory-first")
  defer @async_fs.rmdir(root, recursive=true)
  let outcome = install_example(root, None, profile=None)
  assert_true(outcome.exit_code is Failure)
  assert_eq(outcome.stderr, [
    "mission-control-tools factory: The first factory install needs --agents, for example --agents claude,codex or --agents all.",
  ])
  assert_eq(files_of(root).length(), 0)
}

///|
async test "Remove an agent tool" {
  let root = @async_fs.tmpdir(prefix="factory-remove")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = install_example(
    root,
    Some("claude,cursor"),
    profile=Some(Scala3SbtKyo),
  )
  let outcome = install_example(root, Some("claude"), profile=None)
  let files = files_of(root)
  assert_true(outcome.exit_code is Success)
  assert_false(files.contains(".cursor/skills/example/SKILL.md"))
  assert_true(files.contains(claude_wrapper))
  assert_eq(
    selection_json(lock_json(files[factory_lock])),
    Some({ "agents": ["claude"], "profile": ["scala3-sbt-kyo"] }),
  )
}

///|
async test "Lock content" {
  let root = @async_fs.tmpdir(prefix="factory-lock")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = install_example(root, Some("claude"), profile=Some(Scala3SbtKyo))
  let files = files_of(root)
  let lock = lock_json(files[factory_lock])
  let digests : Map[String, Json] = Map([])
  for
    path in [
      template_path, profile_path, skill_path, notes_path, claude_wrapper,
    ] {
    digests[path] = Json(@bundle.Digest::of(@utf8.encode(files[path])).text())
  }
  assert_eq(Json::object(lock), {
    "format": 1,
    "bundle": "factory",
    "tool": "moonrockz/mission-control-tools",
    "version": Json(tools_version),
    "selection": { "agents": ["claude"], "profile": ["scala3-sbt-kyo"] },
    "files": Json::object(digests),
  })
}

///|
async test "Lock of a later release with a profile" {
  let root = @async_fs.tmpdir(prefix="factory-unknown-key")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = install_example(root, Some("claude"))
  edit_lock(root, fields => set_selection(fields, "tier", ["enterprise"]))
  let before = files_of(root)
  for value in [None, Some("claude")] {
    for prof in [None, Some(@factory_bundle.Profile::Scala3SbtKyo)] {
      let outcome = install_example(root, value, profile=prof)
      assert_true(outcome.exit_code is Failure)
      assert_eq(outcome.stderr, [
        "mission-control-tools factory: Factory lock selects tier, which \{release(tools_version)} does not know. Use the tool version that the lock records.",
      ])
    }
  }
  assert_eq(files_of(root), before)
}

///|
async test "Agent tool of a later release" {
  let root = @async_fs.tmpdir(prefix="factory-zed")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = install_example(root, Some("claude"))
  edit_lock(root, fields => set_selection(fields, "agents", ["claude", "zed"]))
  let before = files_of(root)
  for value in [None, Some("claude")] {
    let outcome = install_example(root, value)
    assert_true(outcome.exit_code is Failure)
    assert_eq(outcome.stderr, [
      "mission-control-tools factory: Factory lock selects agent zed, which \{release(tools_version)} does not know. Use the tool version that the lock records.",
    ])
  }
  assert_eq(files_of(root), before)
}

///|
async test "Valid snapshot" {
  let root = @async_fs.tmpdir(prefix="factory-valid")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = install_example(root, Some("claude"))
  let outcome = check_example(root, Snapshot)
  assert_true(outcome.exit_code is Success)
  assert_eq(outcome.stdout, ["factory snapshot: OK"])
}

///|
async test "Snapshot of an older tool version" {
  let root = @async_fs.tmpdir(prefix="factory-older")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = install_example(root, Some("claude"))
  edit_lock(root, fields => fields["version"] = "0.1.0")
  let outcome = check_example(root, Snapshot, grown=true)
  assert_true(outcome.exit_code is Success)
  assert_eq(outcome.stdout, ["factory snapshot: OK"])
}

///|
async test "Snapshot of a newer lock" {
  let root = @async_fs.tmpdir(prefix="factory-newer")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = install_example(root, Some("claude"))
  let later = ".agents/skills/later/SKILL.md"
  @async_fs.mkdir("\{root}/.agents/skills/later")
  @async_fs.write_file("\{root}/\{later}", "Later.\n")
  edit_lock(root, fields => {
    fields["version"] = "9.0.0"
    set_selection(fields, "tier", ["enterprise"])
    set_selection(fields, "profile", ["rust"])
    set_selection(fields, "agents", ["claude", "zed"])
    guard fields.get("files") is Some(Object(files)) else { abort("no files") }
    files[later] = Json(@bundle.Digest::of(@utf8.encode("Later.\n")).text())
  })
  let outcome = check_example(root, Snapshot)
  assert_true(outcome.exit_code is Success)
  assert_eq(outcome.stdout, ["factory snapshot: OK"])
}

///|
async test "Same version, nothing edited" {
  let root = @async_fs.tmpdir(prefix="factory-same")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = install_example(root, Some("all"))
  let outcome = check_example(root, Bundle)
  assert_true(outcome.exit_code is Success)
  assert_eq(outcome.stdout, ["factory snapshot: OK"])
}

///|
async test "Pin moved without install" {
  let root = @async_fs.tmpdir(prefix="factory-pin")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = install_example(root, Some("claude"))
  edit_lock(root, fields => fields["version"] = "0.1.0")
  let outcome = check_example(root, Bundle)
  assert_true(outcome.exit_code is Failure)
  assert_eq(outcome.stderr, [tool_version_line("0.1.0")])
}

///|
async test "Grown bundle" {
  let root = @async_fs.tmpdir(prefix="factory-grown")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = install_example(root, Some("claude"))
  edit_lock(root, fields => fields["version"] = "0.1.0")
  let outcome = check_example(root, Bundle, grown=true)
  assert_true(outcome.exit_code is Failure)
  assert_eq(outcome.stderr, [tool_version_line("0.1.0")])
}

///|
async test "Older tool on a newer lock" {
  let root = @async_fs.tmpdir(prefix="factory-newer-bundle")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = install_example(root, Some("claude"))
  edit_lock(root, fields => {
    fields["version"] = "9.0.0"
    set_selection(fields, "tier", ["enterprise"])
    set_selection(fields, "profile", ["rust"])
  })
  let outcome = check_example(root, Bundle)
  assert_true(outcome.exit_code is Failure)
  assert_eq(outcome.stderr, [tool_version_line("9.0.0")])
}

///|
async test "Local drift after a moved pin" {
  let root = @async_fs.tmpdir(prefix="factory-pin-drift")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = install_example(root, Some("claude"))
  edit_lock(root, fields => fields["version"] = "0.1.0")
  @async_fs.write_file("\{root}/\{skill_path}", "Local edit\n")
  let outcome = check_example(root, Bundle)
  assert_true(outcome.exit_code is Failure)
  assert_eq(outcome.stderr, [
    tool_version_line("0.1.0"),
    "mission-control-tools factory: Drift: \{skill_path}",
  ])
}

///|
async test "Edited selection" {
  let root = @async_fs.tmpdir(prefix="factory-edited-selection")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = install_example(root, Some("claude"))
  edit_lock(root, fields => set_selection(fields, "tier", ["enterprise"]))
  let outcome = check_example(root, Bundle)
  assert_true(outcome.exit_code is Failure)
  assert_eq(outcome.stderr, [
    "mission-control-tools factory: Unsupported factory lock",
  ])
}

///|
async test "Same-version lock without a profile or with two profiles" {
  let cases : Array[(String, (Map[String, Json]) -> Unit)] = [
    ("omitted profile", fields => remove_selection(fields, "profile")),
    ("empty profile", fields => set_selection(fields, "profile", [])),
    (
      "two profiles",
      fields => set_selection(fields, "profile", ["moonbit", "custom"]),
    ),
  ]
  for case in cases {
    let (label, mutate) = case
    let root = @async_fs.tmpdir(prefix="factory-bad-profile")
    defer @async_fs.rmdir(root, recursive=true)
    let _ = install_example(root, Some("claude"))
    // Remove a managed file so that any file read would produce MissingFile if the check did not
    // stop at the unsupported lock decision.
    @async_fs.remove("\{root}/\{skill_path}")
    edit_lock(root, mutate)
    let outcome = check_example(root, Bundle)
    assert_true(outcome.exit_code is Failure, msg=label)
    assert_eq(
      outcome.stderr,
      ["mission-control-tools factory: Unsupported factory lock"],
      msg=label,
    )
  }
}

///|
async test "Relocked file" {
  let root = @async_fs.tmpdir(prefix="factory-relocked")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = install_example(root, Some("claude"))
  @async_fs.write_file("\{root}/\{skill_path}", "Local edit\n")
  edit_lock(root, fields => {
    guard fields.get("files") is Some(Object(files)) else { abort("no files") }
    files[skill_path] = Json(
      @bundle.Digest::of(@utf8.encode("Local edit\n")).text(),
    )
  })
  let outcome = check_example(root, Bundle)
  assert_true(outcome.exit_code is Failure)
  assert_eq(outcome.stderr, [
    "mission-control-tools factory: Bundle drift: \{skill_path} differs from \{release(tools_version)}",
  ])
}

///|
async test "Edited skill" {
  let root = @async_fs.tmpdir(prefix="factory-edited")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = install_example(root, Some("claude"))
  @async_fs.write_file("\{root}/\{skill_path}", "Local edit\n")
  let outcome = check_example(root, Snapshot)
  assert_true(outcome.exit_code is Failure)
  assert_eq(outcome.stderr, [
    "mission-control-tools factory: Drift: \{skill_path}",
  ])
}

///|
async test "Deleted wrapper" {
  let root = @async_fs.tmpdir(prefix="factory-deleted")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = install_example(root, Some("claude"))
  @async_fs.remove("\{root}/\{claude_wrapper}")
  let outcome = check_example(root, Snapshot)
  assert_true(outcome.exit_code is Failure)
  assert_eq(outcome.stderr, [
    "mission-control-tools factory: Missing file: \{claude_wrapper}",
  ])
}

///|
async test "Missing lock" {
  let root = @async_fs.tmpdir(prefix="factory-no-lock")
  defer @async_fs.rmdir(root, recursive=true)
  let outcome = check_example(root, Snapshot)
  assert_true(outcome.exit_code is Failure)
  assert_eq(outcome.stderr, [
    "mission-control-tools factory: Missing file: \{factory_lock}",
  ])
}

///|
async test "Two problems" {
  let root = @async_fs.tmpdir(prefix="factory-two")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = install_example(root, Some("claude"))
  @async_fs.remove("\{root}/\{claude_wrapper}")
  @async_fs.write_file("\{root}/\{notes_path}", "Local notes\n")
  let outcome = check_example(root, Snapshot)
  assert_true(outcome.exit_code is Failure)
  assert_eq(outcome.stderr, [
    "mission-control-tools factory: Drift: \{notes_path}",
    "mission-control-tools factory: Missing file: \{claude_wrapper}",
  ])
}

///|
async test "Drift as JSON" {
  let root = @async_fs.tmpdir(prefix="factory-json")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = install_example(root, Some("claude"))
  @async_fs.write_file("\{root}/\{skill_path}", "Local edit\n")
  let outcome = check_example(root, Snapshot, format=JsonReport)
  assert_true(outcome.exit_code is Failure)
  guard @json.parse(outcome.stdout[0]) is Object(report) else {
    fail("no JSON object")
  }
  assert_eq(report.get("command"), Some(Json("factory check")))
  assert_eq(report.get("ok"), Some(Json(false)))
  assert_eq(
    report.get("problems"),
    Some([
      {
        "code": "drift",
        "message": Json("Drift: \{skill_path}"),
        "path": Json(skill_path),
      },
    ]),
  )
}

///|
async test "Unreadable repository as JSON" {
  let outcome = run_line([
    "factory", "check", "--json", "--repo", "/no/such/repo",
  ])
  assert_true(outcome.exit_code is Failure)
  guard @json.parse(outcome.stdout[0]) is Object(report) else {
    fail("no JSON object")
  }
  assert_eq(report.get("ok"), Some(Json(false)))
  guard report.get("problems") is Some(Array([Object(problem)])) else {
    fail("not one problem")
  }
  assert_eq(problem.get("code"), Some(Json("error")))
}

///|
async test "Positional argument" {
  let outcome = run_line(["factory", "check", "../consumer"])
  assert_true(outcome.exit_code is Usage)
  assert_eq(
    outcome.stderr[0],
    "mission-control-tools: unexpected argument '../consumer'",
  )
}

///|
async test "Unknown profile id" {
  let outcome = run_line([
    "factory", "install", "--agents", "claude", "--profile", "rust",
  ])
  assert_true(outcome.exit_code is Usage)
  assert_eq(outcome.stderr[0], "mission-control-tools: unknown profile 'rust'")
  assert_eq(outcome.stderr[1], usage())
}

///|
async test "Profile option on check" {
  let outcome = run_line(["factory", "check", "--profile", "moonbit"])
  assert_true(outcome.exit_code is Usage)
  assert_eq(
    outcome.stderr[0],
    "mission-control-tools: unknown option '--profile'",
  )
  assert_eq(outcome.stderr[1], usage())
}

///|
async test "First install without a profile" {
  let root = @async_fs.tmpdir(prefix="factory-no-profile")
  defer @async_fs.rmdir(root, recursive=true)
  let outcome = install_example(root, Some("claude"), profile=None)
  assert_true(outcome.exit_code is Failure)
  assert_eq(outcome.stderr, [
    "mission-control-tools factory: Factory install needs --profile, for example --profile moonbit, --profile scala3-sbt-kyo or --profile custom.",
  ])
  assert_eq(files_of(root).length(), 0)
}

///|
async test "Upgrade from a lock without a profile" {
  let root = @async_fs.tmpdir(prefix="factory-upgrade-030")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = install_example(root, Some("claude,codex"), profile=Some(Custom))
  // Simulate a 0.3.0 lock with agents ["claude", "codex"] and no "profile" key.
  edit_lock(root, fields => {
    fields["version"] = "0.3.0"
    remove_selection(fields, "profile")
  })
  let before = files_of(root)
  let refused = install_example(root, None, profile=None)
  assert_true(refused.exit_code is Failure)
  assert_eq(refused.stderr, [
    "mission-control-tools factory: Factory install needs --profile, for example --profile moonbit, --profile scala3-sbt-kyo or --profile custom.",
  ])
  assert_eq(files_of(root), before)
  // Passing --profile upgrades cleanly while keeping recorded agents.
  let upgraded = install_example(root, None, profile=Some(Scala3SbtKyo))
  assert_true(upgraded.exit_code is Success)
  let files = files_of(root)
  let lock = lock_json(files[factory_lock])
  assert_eq(
    selection_json(lock),
    Some({ "agents": ["claude", "codex"], "profile": ["scala3-sbt-kyo"] }),
  )
  assert_true(files.contains(profile_path))
  assert_true(files.contains(template_path))
}

///|
async test "Fresh install with custom profile" {
  let root = @async_fs.tmpdir(prefix="factory-custom-fresh")
  defer @async_fs.rmdir(root, recursive=true)
  @async_fs.mkdir("\{root}/.agents/factory", recursive=true)
  @async_fs.write_file("\{root}/\{profile_path}", "# Custom consumer profile\n")
  let outcome = install_example(root, Some("codex"), profile=Some(Custom))
  assert_true(outcome.exit_code is Success)
  let files = files_of(root)
  assert_eq(files[profile_path], "# Custom consumer profile\n")
  let lock = lock_json(files[factory_lock])
  assert_eq(
    selection_json(lock),
    Some({ "agents": ["codex"], "profile": ["custom"] }),
  )
  guard lock.get("files") is Some(Object(locked_files)) else {
    fail("no files object in lock")
  }
  assert_false(locked_files.contains(profile_path))
  assert_true(locked_files.contains(template_path))
}

///|
async test "Switch from named profile to custom" {
  let root = @async_fs.tmpdir(prefix="factory-switch-custom")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = install_example(root, Some("claude"), profile=Some(Scala3SbtKyo))
  assert_true(files_of(root).contains(profile_path))
  // Edited profile.md blocks switching to custom before writing anything.
  @async_fs.write_file("\{root}/\{profile_path}", "# Local edit\n")
  let before = files_of(root)
  let refused = install_example(root, None, profile=Some(Custom))
  assert_true(refused.exit_code is Failure)
  assert_true(
    refused.stderr[0].has_prefix(
      "mission-control-tools factory: Edited retired file: .agents/factory/profile.md",
    ),
    msg=refused.stderr[0],
  )
  assert_eq(files_of(root), before)
  // Restoring unedited profile.md lets switching to custom retire and delete it.
  @async_fs.write_file(
    "\{root}/\{profile_path}",
    "# Factory language profile: scala3-sbt-kyo\n",
  )
  let switched = install_example(root, None, profile=Some(Custom))
  assert_true(switched.exit_code is Success)
  let after = files_of(root)
  assert_false(after.contains(profile_path))
  let lock = lock_json(after[factory_lock])
  assert_eq(
    selection_json(lock),
    Some({ "agents": ["claude"], "profile": ["custom"] }),
  )
  guard lock.get("files") is Some(Object(locked_files)) else {
    fail("no files object in lock")
  }
  assert_false(locked_files.contains(profile_path))
}

///|
async test "Profile of a later release" {
  let root = @async_fs.tmpdir(prefix="factory-unknown-profile")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = install_example(root, Some("claude"))
  edit_lock(root, fields => set_selection(fields, "profile", ["rust-cargo"]))
  let before = files_of(root)
  for prof in [None, Some(@factory_bundle.Profile::Scala3SbtKyo)] {
    let outcome = install_example(root, None, profile=prof)
    assert_true(outcome.exit_code is Failure)
    assert_eq(outcome.stderr, [
      "mission-control-tools factory: Factory lock selects profile rust-cargo, which \{release(tools_version)} does not know. Use the tool version that the lock records.",
    ])
  }
  assert_eq(files_of(root), before)
}
