// Scenarios of `tools/consumer-skill` that install or check the real embedded factory bundle
// in temporary directories. Kept separate from `factory_bundle_scenarios_wbtest.mbt`, whose
// test names track the `tools/factory-bundle` delta 1:1.

///|
let consumer_skill_path = ".agents/skills/mission-control/SKILL.md"

///|
async test "consumer-skill: Install with all agent tools" {
  let root = @async_fs.tmpdir(prefix="consumer-skill-all")
  defer @async_fs.rmdir(root, recursive=true)
  let installed = install_factory(
    @extension.RepositoryPath(root),
    Some(agents("all")),
  )
  assert_true(installed.exit_code is Success)
  assert_eq(installed.stdout, ["factory: OK (\{release(tools_version)})"])
  let files = files_of(root).keys().collect()
  files.sort_by((a, b) => a.lexical_compare(b))
  assert_eq(files, [
    ".agents/skills/mission-control/SKILL.md", ".claude/skills/mission-control/SKILL.md",
    ".config/factory.lock.json", ".cursor/skills/mission-control/SKILL.md", ".gemini/skills/mission-control/SKILL.md",
    ".github/skills/mission-control/SKILL.md", ".grok/skills/mission-control/SKILL.md",
    ".opencode/skills/mission-control/SKILL.md",
  ])
  let checked = check_factory(@extension.RepositoryPath(root), Bundle, Text)
  assert_true(checked.exit_code is Success)
  assert_eq(checked.stdout, ["factory snapshot: OK"])
}

///|
async test "consumer-skill: Install in a Scala repository with no MoonBit" {
  let root = @async_fs.tmpdir(prefix="consumer-skill-scala")
  defer @async_fs.rmdir(root, recursive=true)
  let installed = install_factory(
    @extension.RepositoryPath(root),
    Some(agents("claude,codex")),
  )
  let checked = check_factory(@extension.RepositoryPath(root), Bundle, Text)
  assert_true(installed.exit_code is Success)
  assert_true(checked.exit_code is Success)
  let files = files_of(root).keys().collect()
  files.sort_by((a, b) => a.lexical_compare(b))
  assert_eq(files, [
    ".agents/skills/mission-control/SKILL.md", ".claude/skills/mission-control/SKILL.md",
    ".config/factory.lock.json",
  ])
}

///|
async test "consumer-skill: Local edit" {
  let root = @async_fs.tmpdir(prefix="consumer-skill-drift")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = install_factory(
    @extension.RepositoryPath(root),
    Some(agents("claude,codex")),
  )
  @async_fs.write_file("\{root}/\{consumer_skill_path}", "Local edit\n")
  let outcome = check_factory(@extension.RepositoryPath(root), Bundle, Text)
  assert_true(outcome.exit_code is Failure)
  assert_eq(outcome.stderr, [
    "mission-control-tools factory: Drift: \{consumer_skill_path}",
  ])
}

///|
async test "consumer-skill: Version mismatch" {
  let root = @async_fs.tmpdir(prefix="consumer-skill-version")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = install_factory(
    @extension.RepositoryPath(root),
    Some(agents("claude,codex")),
  )
  let other_version = if tools_version == "0.3.0" { "0.4.0" } else { "0.3.0" }
  edit_lock(root, fields => fields["version"] = Json(other_version))
  let outcome = check_factory(@extension.RepositoryPath(root), Bundle, Text)
  assert_true(outcome.exit_code is Failure)
  assert_eq(outcome.stderr, [tool_version_line(other_version)])
}
