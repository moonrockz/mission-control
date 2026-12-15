// Scenarios of `tools/consumer-skill` that install or check the real embedded factory bundle
// in temporary directories. Kept separate from `factory_bundle_scenarios_wbtest.mbt`, whose
// test names track the merged `tools/factory-bundle` spec 1:1.

///|
let consumer_skill_path = ".agents/skills/mission-control/SKILL.md"

///|
let consumer_skills : ReadOnlyArray[String] = [
  "adversarial-review", "code-review", "delivery-manager", "domain-language", "mission-control",
  "performance-auditor", "performance-reviewer", "test-director", "ui-ux-auditor",
  "ui-ux-reviewer", "product-auditor", "product-reviewer", "continuous-improvement",
]

///|
async test "consumer-skill: Install with all agent tools" {
  let root = @async_fs.tmpdir(prefix="consumer-skill-all")
  defer @async_fs.rmdir(root, recursive=true)
  let installed = install_factory(
    @extension.RepositoryPath(root),
    Some(agents("all")),
    Some(Scala3SbtKyo),
  )
  assert_true(installed.exit_code is Success)
  assert_eq(installed.stdout, ["factory: OK (\{release(tools_version)})"])
  let files = files_of(root)
  assert_true(files.contains(".agents/factory/profile.md"))
  assert_true(files.contains(".agents/factory/SOFTWARE_FACTORY.template.md"))
  assert_true(files.contains(factory_lock))
  assert_true(files[".agents/factory/profile.md"].contains("scala3-sbt-kyo"))
  for skill in consumer_skills {
    assert_true(
      files.contains(".agents/skills/\{skill}/SKILL.md"),
      msg="missing canonical \{skill}",
    )
    for
      folder in [
        ".claude", ".cursor", ".gemini", ".github", ".grok", ".opencode",
      ] {
      assert_true(
        files.contains("\{folder}/skills/\{skill}/SKILL.md"),
        msg="missing wrapper \{folder}/skills/\{skill}/SKILL.md",
      )
    }
  }
  assert_true(
    files.contains(".agents/skills/delivery-manager/references/signals.md"),
  )
  assert_true(
    files.contains(
      ".agents/skills/performance-auditor/references/bottleneck-taxonomy.md",
    ),
  )
  assert_true(
    files.contains(
      ".agents/skills/performance-auditor/references/profiling-and-tuning.md",
    ),
  )
  assert_true(
    files.contains(
      ".agents/skills/performance-auditor/references/scoring-rubric.md",
    ),
  )
  assert_true(
    files.contains(
      ".agents/skills/performance-reviewer/references/tradeoff-evaluation.md",
    ),
  )
  assert_true(
    files.contains(".agents/skills/test-director/references/strict-mode.md"),
  )
  @expect.expect_all(e => {
    for discipline in ["ui-ux", "product"] {
      let root = ".agents/skills/\{discipline}"
      e
      .expect(files.contains(root + "-auditor/references/rubric.md"))
      .to_be_true()
      let audit = files[root + "-auditor/SKILL.md"]
      let review = files[root + "-reviewer/SKILL.md"]
      e.expect(audit.contains("](references/rubric.md)")).to_be_true()
      e
      .expect(
        review.contains("](../\{discipline}-auditor/references/rubric.md)"),
      )
      .to_be_true()
    }
  })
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
    Some(Scala3SbtKyo),
  )
  let checked = check_factory(@extension.RepositoryPath(root), Bundle, Text)
  assert_true(installed.exit_code is Success)
  assert_true(checked.exit_code is Success)
  let files = files_of(root)
  assert_true(files.contains(".agents/factory/profile.md"))
  assert_true(files.contains(".agents/factory/SOFTWARE_FACTORY.template.md"))
  for skill in consumer_skills {
    assert_true(files.contains(".agents/skills/\{skill}/SKILL.md"), msg=skill)
    assert_true(files.contains(".claude/skills/\{skill}/SKILL.md"), msg=skill)
    assert_false(files.contains(".cursor/skills/\{skill}/SKILL.md"), msg=skill)
  }
}

///|
async test "consumer-skill: Local edit" {
  let root = @async_fs.tmpdir(prefix="consumer-skill-drift")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = install_factory(
    @extension.RepositoryPath(root),
    Some(agents("claude,codex")),
    Some(Scala3SbtKyo),
  )
  @async_fs.write_file("\{root}/\{consumer_skill_path}", "Local edit\n")
  let outcome = check_factory(@extension.RepositoryPath(root), Bundle, Text)
  assert_true(outcome.exit_code is Failure)
  assert_eq(outcome.stderr, [
    "mission-control-tools factory: Drift: \{consumer_skill_path}",
  ])
}

///|
async test "consumer-skill: Switch to custom profile retires profile.md" {
  let root = @async_fs.tmpdir(prefix="consumer-skill-custom")
  defer @async_fs.rmdir(root, recursive=true)
  let installed = install_factory(
    @extension.RepositoryPath(root),
    Some(agents("claude,codex")),
    Some(Scala3SbtKyo),
  )
  assert_true(installed.exit_code is Success)
  assert_true(files_of(root).contains(".agents/factory/profile.md"))
  let switched = install_factory(
    @extension.RepositoryPath(root),
    None,
    Some(Custom),
  )
  assert_true(switched.exit_code is Success)
  let files = files_of(root)
  assert_false(files.contains(".agents/factory/profile.md"))
  assert_true(files.contains(".agents/factory/SOFTWARE_FACTORY.template.md"))
  assert_true(files.contains(".agents/skills/domain-language/SKILL.md"))
  let checked = check_factory(@extension.RepositoryPath(root), Bundle, Text)
  assert_true(checked.exit_code is Success)
  assert_eq(checked.stdout, ["factory snapshot: OK"])
}

///|
async test "consumer-skill: Version mismatch" {
  let root = @async_fs.tmpdir(prefix="consumer-skill-version")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = install_factory(
    @extension.RepositoryPath(root),
    Some(agents("claude,codex")),
    Some(Scala3SbtKyo),
  )
  let other_version = if tools_version == "0.3.0" { "0.4.0" } else { "0.3.0" }
  edit_lock(root, fields => fields["version"] = Json(other_version))
  let outcome = check_factory(@extension.RepositoryPath(root), Bundle, Text)
  assert_true(outcome.exit_code is Failure)
  assert_eq(outcome.stderr, [tool_version_line(other_version)])
}
