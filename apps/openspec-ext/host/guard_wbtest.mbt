///|
fn current_platform() -> @types.Platform {
  @async.platform
}

///|
fn path_in(root : String, rel : String) -> String {
  join_managed(current_platform(), root, fixed(rel))
}

///|
fn suffix_segment(segment : String) -> String {
  join_segment(current_platform(), "", segment)
}

///|
fn test_tool(version : String) -> @extension.Tool raise {
  @extension.Tool::Tool(
    "moonrockz/mission-control-tools",
    @contracts.Version::Version(version),
  )
}

///|
async fn error_text(run : async () -> Unit) -> String {
  try {
    run()
    ""
  } catch {
    error => "\{error}"
  }
}

///|
async fn file_link(target : String, link : String) -> Bool {
  @fs.symlink(link, target~, force_symlink=true) catch {
    @os_error.OSError(1314, ..) if @async.platform is Windows => {
      println(
        "skip: Windows refused the privilege of a symbolic link (error 1314); the link test of a file runs on Linux and macOS",
      )
      return false
    }
    error => raise error
  }
  true
}

///|
async test "a check refuses a linked managed file before it reads through the link" {
  let root = @fs.tmpdir(prefix="guard-check-file")
  defer @fs.rmdir(root, recursive=true)
  let outside = @fs.tmpdir(prefix="guard-outside")
  defer @fs.rmdir(outside, recursive=true)
  let repository = @extension.RepositoryPath(root)
  let _ = install_schema(repository, test_tool("0.3.0"), Some(MoonrockzDesign))
  let secret = join_segment(current_platform(), outside, "secret.txt")
  @fs.write_file(secret, "secret")
  let linked = path_in(root, "openspec/schemas/moonrockz-design/schema.yaml")
  @fs.remove(linked)
  if !file_link(secret, linked) {
    return
  }
  let message = error_text(() => {
    let _ = check_schema(repository, Snapshot)
  })
  assert_eq(
    message,
    "Refusing symlink destination: \{path_in(@fs.realpath(root), "openspec/schemas/moonrockz-design/schema.yaml")}",
  )
}

///|
async test "an install refuses a linked folder and writes nothing through it" {
  let root = @fs.tmpdir(prefix="guard-install-dir")
  defer @fs.rmdir(root, recursive=true)
  let outside = @fs.tmpdir(prefix="guard-outside-dir")
  defer @fs.rmdir(outside, recursive=true)
  @fs.mkdir(path_in(root, "openspec/schemas/moonrockz-design"), recursive=true)
  @fs.symlink(
    target=outside,
    path_in(root, "openspec/schemas/moonrockz-design/templates"),
  )
  let message = error_text(() => {
    let _ = install_schema(
      @extension.RepositoryPath(root),
      test_tool("0.3.0"),
      Some(MoonrockzDesign),
    )
  })
  assert_eq(
    message,
    "Refusing symlink destination: \{path_in(@fs.realpath(root), "openspec/schemas/moonrockz-design/templates")}",
  )
  assert_eq(@fs.readdir(outside).length(), 0)
  assert_false(@fs.exists(path_in(root, "openspec/extensions.lock.json")))
  assert_false(@fs.exists(path_in(root, "openspec/config.yaml")))
}

///|
/// A failure of the kind function that is not `ENOENT`.
suberror Denied

///|
impl Show for Denied with fn output(_, logger) {
  logger.write_string("permission denied")
}

///|
/// An inspection whose kind function fails for each path that ends with `suffix`, so the test runs
/// on each system and the fail-closed rule of `inspect_with` is the code under test.
fn failing_inspect(suffix : String) -> async (String) -> PathKind {
  async fn(path) {
    inspect_with(
      async fn(p) {
        if p.has_suffix(suffix) {
          raise Denied
        }
        @fs.kind(p, follow_symlink=false)
      },
      path,
    )
  }
}

///|
async test "a failed inspection that is not ENOENT stops an install and a check" {
  let root = @fs.tmpdir(prefix="guard-inspect")
  defer @fs.rmdir(root, recursive=true)
  let repository = @extension.RepositoryPath(root)
  let real = @fs.realpath(root)
  @fs.mkdir(
    path_in(root, "openspec/schemas/moonrockz-design/templates"),
    recursive=true,
  )
  let install_message = error_text(() => {
    let _ = install_schema_with(
      @async.platform,
      repository,
      test_tool("0.3.0"),
      Some(MoonrockzDesign),
      failing_inspect(suffix_segment("templates")),
    )
  })
  assert_eq(
    install_message,
    "Cannot inspect \{path_in(real, "openspec/schemas/moonrockz-design/templates")}: permission denied",
  )
  assert_false(@fs.exists(path_in(root, "openspec/extensions.lock.json")))
  assert_false(@fs.exists(path_in(root, "openspec/config.yaml")))
  assert_eq(
    @fs.readdir(path_in(root, "openspec/schemas/moonrockz-design/templates")).length(),
    0,
  )
  let _ = install_schema(repository, test_tool("0.3.0"), Some(MoonrockzDesign))
  let check_message = error_text(() => {
    let _ = check_schema_with(
      repository,
      Snapshot,
      failing_inspect(suffix_segment("NOTICE")),
    )
  })
  assert_eq(
    check_message,
    "Cannot inspect \{path_in(real, "openspec/schemas/moonrockz-design/NOTICE")}: permission denied",
  )
}

///|
async test "an install does not inspect a retired path that no lock records" {
  let root = @fs.tmpdir(prefix="guard-retired")
  defer @fs.rmdir(root, recursive=true)
  // Each inspection of the retired script fails, so the install shows that it never asks.
  install_with(
    @extension.RepositoryPath(root),
    test_tool("0.3.0"),
    failing_inspect(suffix_segment("scripts")),
  )
  assert_true(@fs.exists(path_in(root, "openspec/extensions.lock.json")))
}

///|
async test "an install of moonrockz-design writes the seven files, the config and the lock" {
  let root = @fs.tmpdir(prefix="guard-fresh")
  defer @fs.rmdir(root, recursive=true)
  let repository = @extension.RepositoryPath(root)
  let schema = install_schema(
    repository,
    test_tool("0.3.0"),
    Some(MoonrockzDesign),
  )
  let lock = @fs.read_file(path_in(root, "openspec/extensions.lock.json")).text()
  let config = @fs.read_file(path_in(root, "openspec/config.yaml")).text()
  let report = check_schema(repository, Bundle(test_tool("0.3.0")))
  assert_eq(schema, MoonrockzDesign)
  assert_true(lock.contains("\"extension\": \"moonrockz-design\""))
  assert_true(config.has_prefix("schema: moonrockz-design\n"))
  assert_eq(report.problems().length(), 0)
  assert_eq(report.schema(), MoonrockzDesign)
  // A second install writes nothing new and keeps the lock.
  let _ = install_schema(repository, test_tool("0.3.0"), None)
  assert_eq(
    @fs.read_file(path_in(root, "openspec/extensions.lock.json")).text(),
    lock,
  )
}

///|
test "platform-aware path joins handle POSIX, Windows, and extended-length Windows roots" {
  let path = fixed("openspec/schemas/moonrockz-design/schema.yaml")
  assert_eq(
    join_managed(Linux, "/tmp/repo", path),
    "/tmp/repo/openspec/schemas/moonrockz-design/schema.yaml",
  )
  assert_eq(
    join_managed(MacOS, "/tmp/repo/", path),
    "/tmp/repo/openspec/schemas/moonrockz-design/schema.yaml",
  )
  assert_eq(join_managed(Linux, "/", fixed("a/b")), "/a/b")
  assert_eq(
    join_managed(Windows, "C:\\repo", path),
    "C:\\repo\\openspec\\schemas\\moonrockz-design\\schema.yaml",
  )
  assert_eq(
    join_managed(Windows, "C:\\repo\\", path),
    "C:\\repo\\openspec\\schemas\\moonrockz-design\\schema.yaml",
  )
  assert_eq(
    join_managed(Windows, "\\\\?\\C:\\long\\repo", path),
    "\\\\?\\C:\\long\\repo\\openspec\\schemas\\moonrockz-design\\schema.yaml",
  )
  assert_eq(
    join_managed(Windows, "\\\\?\\C:\\long\\repo\\", path),
    "\\\\?\\C:\\long\\repo\\openspec\\schemas\\moonrockz-design\\schema.yaml",
  )
  // An extended-length root uses `\` even when checked under a non-Windows platform value.
  assert_eq(
    join_managed(Linux, "\\\\?\\C:\\long\\repo", path),
    "\\\\?\\C:\\long\\repo\\openspec\\schemas\\moonrockz-design\\schema.yaml",
  )
}

///|
fn factory_test_layout() -> @bundle.LockLayout {
  @bundle.factory_layout([@bundle.SelectionRule("agents", ["claude", "codex"])])
}

///|
fn factory_test_bundle(
  wrapper : Bool,
  body~ : String = "skill\n",
) -> @bundle.Bundle raise {
  let files = [
    @bundle.ManagedFile(
      fixed(".agents/skills/example/SKILL.md"),
      @utf8.encode(body),
    ),
  ]
  if wrapper {
    files.push(
      @bundle.ManagedFile(
        fixed(".claude/skills/example/SKILL.md"),
        @utf8.encode("wrapper\n"),
      ),
    )
  }
  @bundle.Bundle(Factory, files~, known=[
    fixed(".agents/skills/example/SKILL.md"),
    fixed(".claude/skills/example/SKILL.md"),
  ])
}

///|
async test "guard refuses a path mutated to a symlink between preflight and each operation" {
  let platform = current_platform()
  let outside = @fs.tmpdir(prefix="guard-race-outside")
  defer @fs.rmdir(outside, recursive=true)
  let secret = join_segment(platform, outside, "secret.txt")
  @fs.write_file(secret, "secret\n")
  let probe = join_segment(platform, outside, "probe.link")
  if !file_link(secret, probe) {
    return
  }
  @fs.remove(probe)
  let eng_tool = engine_tool(test_tool("0.3.0"))

  // 1. Mutate lock to symlink between preflight and read.
  {
    let root = @fs.tmpdir(prefix="guard-race-read")
    defer @fs.rmdir(root, recursive=true)
    @fs.mkdir(path_in(root, ".config"), recursive=true)
    let lock_full = path_in(root, ".config/factory.lock.json")
    let msg = error_text(() => {
      let _ = install_bundle_with(
        platform,
        @extension.RepositoryPath(root),
        factory_test_layout(),
        eng_tool,
        reads=[],
        dirs=[],
        choose=(_, _) => {
          Choice(
            factory_test_bundle(false),
            selection=@bundle.Selection::single("agents", ["codex"]),
          )
        },
        inspect_path,
        hooks={
          ..InstallHooks::none(),
          before_read: async fn(p) {
            if p.text() == ".config/factory.lock.json" {
              @fs.symlink(target=secret, lock_full)
            }
          },
        },
      )
    })
    assert_eq(
      msg,
      "Refusing symlink destination: \{path_in(@fs.realpath(root), ".config/factory.lock.json")}",
    )
  }

  // 2. Mutate parent directory to symlink between preflight and mkdir.
  {
    let root = @fs.tmpdir(prefix="guard-race-mkdir")
    defer @fs.rmdir(root, recursive=true)
    let target_dir = join_segment(platform, outside, "mkdir-target")
    @fs.mkdir(target_dir)
    let msg = error_text(() => {
      let _ = install_bundle_with(
        platform,
        @extension.RepositoryPath(root),
        factory_test_layout(),
        eng_tool,
        reads=[],
        dirs=[],
        choose=(_, _) => {
          Choice(
            factory_test_bundle(false),
            selection=@bundle.Selection::single("agents", ["codex"]),
          )
        },
        inspect_path,
        hooks={
          ..InstallHooks::none(),
          before_mkdir: async fn(p) {
            if p.text() == ".agents/skills/example" {
              @fs.mkdir(
                path_in(root, ".agents"),
                recursive=true,
                allow_exist=true,
              )
              @fs.symlink(target=target_dir, path_in(root, ".agents/skills"))
            }
          },
        },
      )
    })
    assert_eq(
      msg,
      "Refusing symlink destination: \{path_in(@fs.realpath(root), ".agents/skills")}",
    )
    assert_eq(@fs.readdir(target_dir).length(), 0)
  }

  // 3. Mutate destination leaf to symlink between preflight and atomic write/rename.
  {
    let root = @fs.tmpdir(prefix="guard-race-write")
    defer @fs.rmdir(root, recursive=true)
    let msg = error_text(() => {
      let _ = install_bundle_with(
        platform,
        @extension.RepositoryPath(root),
        factory_test_layout(),
        eng_tool,
        reads=[],
        dirs=[],
        choose=(_, _) => {
          Choice(
            factory_test_bundle(false),
            selection=@bundle.Selection::single("agents", ["codex"]),
          )
        },
        inspect_path,
        hooks={
          ..InstallHooks::none(),
          before_rename: async fn(dest, _) {
            if dest.text() == ".agents/skills/example/SKILL.md" {
              @fs.symlink(
                target=secret,
                path_in(root, ".agents/skills/example/SKILL.md"),
              )
            }
          },
        },
      )
    })
    assert_eq(
      msg,
      "Refusing symlink destination: \{path_in(@fs.realpath(root), ".agents/skills/example/SKILL.md")}",
    )
    assert_eq(@fs.read_file(secret).text(), "secret\n")
    // Temp file was cleaned up on refusal.
    assert_false(
      @fs.exists(path_in(root, ".agents/skills/example/.mc-tmp-0-SKILL.md")),
    )
  }

  // 4. Mutate retired file to symlink between preflight/read and delete.
  {
    let root = @fs.tmpdir(prefix="guard-race-delete")
    defer @fs.rmdir(root, recursive=true)
    let repo = @extension.RepositoryPath(root)
    let _ = install_bundle(repo, factory_test_layout(), eng_tool, choose=(_, _) => {
      Choice(
        factory_test_bundle(true),
        selection=@bundle.Selection::single("agents", ["claude"]),
      )
    })
    let retired_full = path_in(root, ".claude/skills/example/SKILL.md")
    let msg = error_text(() => {
      let _ = install_bundle_with(
        platform,
        repo,
        factory_test_layout(),
        eng_tool,
        reads=[],
        dirs=[],
        choose=(_, _) => {
          Choice(
            factory_test_bundle(false),
            selection=@bundle.Selection::single("agents", ["codex"]),
          )
        },
        inspect_path,
        hooks={
          ..InstallHooks::none(),
          before_delete: async fn(p) {
            if p.text() == ".claude/skills/example/SKILL.md" {
              @fs.remove(retired_full)
              @fs.symlink(target=secret, retired_full)
            }
          },
        },
      )
    })
    assert_eq(
      msg,
      "Refusing symlink destination: \{path_in(@fs.realpath(root), ".claude/skills/example/SKILL.md")}",
    )
    assert_eq(@fs.read_file(secret).text(), "secret\n")
  }

  // 5. Mutate lock path to symlink between preflight and lock commit.
  let root = @fs.tmpdir(prefix="guard-race-lock")
  defer @fs.rmdir(root, recursive=true)
  let msg = error_text(() => {
    let _ = install_bundle_with(
      platform,
      @extension.RepositoryPath(root),
      factory_test_layout(),
      eng_tool,
      reads=[],
      dirs=[],
      choose=(_, _) => {
        Choice(
          factory_test_bundle(false),
          selection=@bundle.Selection::single("agents", ["codex"]),
        )
      },
      inspect_path,
      hooks={
        ..InstallHooks::none(),
        before_lock_commit: async fn(p) {
          if p.text() == ".config/factory.lock.json" {
            @fs.symlink(
              target=secret,
              path_in(root, ".config/factory.lock.json"),
            )
          }
        },
      },
    )
  })
  assert_eq(
    msg,
    "Refusing symlink destination: \{path_in(@fs.realpath(root), ".config/factory.lock.json")}",
  )
  assert_eq(@fs.read_file(secret).text(), "secret\n")
  assert_false(@fs.exists(path_in(root, ".config/factory.lock.json.next")))
}

///|
async test "temp cleanup guards its path and never deletes through a parent swapped to a symlink" {
  let platform = current_platform()
  let root = @fs.tmpdir(prefix="guard-parent-swap")
  defer @fs.rmdir(root, recursive=true)
  let outside = @fs.tmpdir(prefix="guard-parent-swap-outside")
  defer @fs.rmdir(outside, recursive=true)
  let outside_match = join_segment(platform, outside, ".mc-tmp-0-SKILL.md")
  @fs.write_file(outside_match, "precious\n")
  let eng_tool = engine_tool(test_tool("0.3.0"))
  let parent_dir = path_in(root, ".agents/skills/example")
  let msg = error_text(() => {
    let _ = install_bundle_with(
      platform,
      @extension.RepositoryPath(root),
      factory_test_layout(),
      eng_tool,
      reads=[],
      dirs=[],
      choose=(_, _) => {
        Choice(
          factory_test_bundle(false),
          selection=@bundle.Selection::single("agents", ["codex"]),
        )
      },
      inspect_path,
      hooks={
        ..InstallHooks::none(),
        before_rename: async fn(dest, _) {
          if dest.text() == ".agents/skills/example/SKILL.md" {
            @fs.rmdir(parent_dir, recursive=true)
            @fs.symlink(target=outside, parent_dir)
          }
        },
      },
    )
  })
  assert_eq(
    msg,
    "Refusing symlink destination: \{path_in(@fs.realpath(root), ".agents/skills/example")}",
  )
  // Guarded cleanup refused to follow the symlinked parent, leaving the matching external file intact.
  assert_true(@fs.exists(outside_match))
  assert_eq(@fs.read_file(outside_match).text(), "precious\n")
}

///|
suberror InjectedWriteCrash

///|
impl Show for InjectedWriteCrash with fn output(_, logger) {
  logger.write_string("injected mid-write crash")
}

///|
async test "a mid-write failure before rename leaves the managed file intact so retry succeeds without LocalEdit" {
  let platform = current_platform()
  let root = @fs.tmpdir(prefix="guard-atomic-retry")
  defer @fs.rmdir(root, recursive=true)
  let repo = @extension.RepositoryPath(root)
  let v1 = engine_tool(test_tool("0.3.0"))
  let v2 = engine_tool(test_tool("0.4.0"))
  let _ = install_bundle(repo, factory_test_layout(), v1, choose=(_, _) => {
    Choice(
      factory_test_bundle(false, body="v1\n"),
      selection=@bundle.Selection::single("agents", ["codex"]),
    )
  })
  // Inject a crash during upgrade write before rename.
  let msg = error_text(() => {
    let _ = install_bundle_with(
      platform,
      repo,
      factory_test_layout(),
      v2,
      reads=[],
      dirs=[],
      choose=(_, _) => {
        Choice(
          factory_test_bundle(false, body="v2\n"),
          selection=@bundle.Selection::single("agents", ["codex"]),
        )
      },
      inspect_path,
      hooks={
        ..InstallHooks::none(),
        before_rename: (dest, _) => {
          if dest.text() == ".agents/skills/example/SKILL.md" {
            raise InjectedWriteCrash
          }
        },
      },
    )
  })
  assert_eq(msg, "injected mid-write crash")
  // Original file was never truncated in place, and temp file was cleaned up.
  let skill_full = path_in(root, ".agents/skills/example/SKILL.md")
  assert_eq(@fs.read_file(skill_full).text(), "v1\n")
  assert_false(
    @fs.exists(path_in(root, ".agents/skills/example/.mc-tmp-0-SKILL.md")),
  )
  // Retrying the exact same install succeeds cleanly without LocalEdit.
  let _ = install_bundle(repo, factory_test_layout(), v2, choose=(_, _) => {
    Choice(
      factory_test_bundle(false, body="v2\n"),
      selection=@bundle.Selection::single("agents", ["codex"]),
    )
  })
  assert_eq(@fs.read_file(skill_full).text(), "v2\n")
}

///|
async test "host refuses crafted lock keys before reading any managed file" {
  let platform = current_platform()
  let root = @fs.tmpdir(prefix="guard-crafted-keys")
  defer @fs.rmdir(root, recursive=true)
  @fs.mkdir(path_in(root, ".config"), recursive=true)
  let repo = @extension.RepositoryPath(root)
  let eng_tool = engine_tool(test_tool("0.3.0"))
  let digest = "0".repeat(64)
  for
    key in [
      "CON.txt", "COM\u{b9}.txt", "LPT\u{b2}", "LPT\u{b3}", "com\u{b3}.md", "a/file ",
      "a/file.", ".git/HEAD",
    ] {
    let lock_json = "{\"format\":1,\"bundle\":\"factory\",\"tool\":\"moonrockz/mission-control-tools\",\"version\":\"0.3.0\",\"selection\":{\"agents\":[\"codex\"]},\"files\":{\{key.escape()}:\{digest.escape()}}}"
    @fs.write_file(
      path_in(root, ".config/factory.lock.json"),
      lock_json,
      create_mode=CreateOrTruncate,
    )
    let inspected : Array[String] = []
    let recording_inspect = async fn(path : String) -> PathKind {
      inspected.push(path)
      inspect_path(path)
    }
    let report = check_bundle_with(
      platform,
      repo,
      factory_test_layout(),
      bundle=_ => try! factory_test_bundle(false),
      expected=Factory,
      level=SnapshotLevel,
      reads=[],
      recording_inspect,
    )
    assert_eq(
      report.problems().map(p => p.code()),
      ["unsupported-lock"],
      msg=key,
    )
    // Only the lock path segments (`.config`, `.config/factory.lock.json`) were inspected.
    let joined = inspected.join(", ")
    assert_true(
      inspected.iter().all(p => p.contains(".config")),
      msg="inspected outside .config for \{key}: \{joined}",
    )
    let install_inspected : Array[String] = []
    let install_msg = error_text(() => {
      let _ = install_bundle_with(
        platform,
        repo,
        factory_test_layout(),
        eng_tool,
        reads=[],
        dirs=[],
        choose=(_, _) => {
          Choice(
            factory_test_bundle(false),
            selection=@bundle.Selection::single("agents", ["codex"]),
          )
        },
        async fn(path) {
          install_inspected.push(path)
          inspect_path(path)
        },
      )
    })
    assert_true(
      install_msg.contains("is not a managed path"),
      msg="\{key}: \{install_msg}",
    )
    assert_true(
      install_inspected.iter().all(p => p.contains(".config")),
      msg="install inspected outside .config for \{key}",
    )
  }
}

///|
async test "install_bundle installs a valid bundle that has .github as a leaf file" {
  let root = @fs.tmpdir(prefix="guard-github-leaf")
  defer @fs.rmdir(root, recursive=true)
  let repo = @extension.RepositoryPath(root)
  let eng_tool = engine_tool(test_tool("0.3.0"))
  let leaf_path = fixed("nested/.github")
  let bundle = @bundle.Bundle(
    Factory,
    files=[@bundle.ManagedFile(leaf_path, @utf8.encode("leaf\n"))],
    known=[leaf_path],
  )
  let name = install_bundle(repo, factory_test_layout(), eng_tool, choose=(_, _) => {
    Choice(bundle, selection=@bundle.Selection::single("agents", ["codex"]))
  })
  assert_eq(name, Factory)
  assert_eq(@fs.read_file(path_in(root, "nested/.github")).text(), "leaf\n")
  let report = check_bundle(
    repo,
    factory_test_layout(),
    bundle=_ => bundle,
    expected=Factory,
    level=BundleLevel(eng_tool),
  )
  assert_eq(report.problems().length(), 0)
}

///|
async test "mkdir_guarded refuses an existing regular file where a directory is required" {
  let root = @fs.tmpdir(prefix="guard-file-as-dir")
  defer @fs.rmdir(root, recursive=true)
  @fs.mkdir(path_in(root, "openspec"), recursive=true)
  @fs.write_file(path_in(root, "openspec/specs"), "not a dir\n")
  let msg = error_text(() => {
    let _ = install_schema(
      @extension.RepositoryPath(root),
      test_tool("0.3.0"),
      Some(MoonrockzDesign),
    )
  })
  assert_eq(
    msg,
    "Cannot inspect \{path_in(@fs.realpath(root), "openspec/specs")}: not a directory",
  )
  assert_false(@fs.exists(path_in(root, "openspec/extensions.lock.json")))
  assert_false(@fs.exists(path_in(root, "openspec/config.yaml")))
}

///|
async test "updating an existing openspec/config.yaml preserves POSIX 0600 permissions" {
  // Windows ACLs do not map POSIX chmod 0600 bits or `ls -ld` mode strings.
  if current_platform() is Windows {
    return
  }
  let root = @fs.tmpdir(prefix="guard-posix-mode")
  defer @fs.rmdir(root, recursive=true)
  let repo = @extension.RepositoryPath(root)
  let config_full = path_in(root, "openspec/config.yaml")
  @fs.mkdir(path_in(root, "openspec"), recursive=true)
  @fs.write_file(
    config_full, "schema: spec-driven\ncontext: |\n  keep private\n",
  )
  @fs.chmod(config_full, 0o600)
  let (before_code, before_out, _) = @process.collect_output("ls", [
    "-ld", config_full,
  ])
  assert_eq(before_code, 0)
  assert_true(before_out.text().trim().has_prefix("-rw-------"))
  let _ = install_schema(repo, test_tool("0.3.0"), Some(MoonrockzDesign))
  let updated = @fs.read_file(config_full).text()
  assert_true(updated.has_prefix("schema: moonrockz-design\n"))
  assert_true(updated.contains("keep private"))
  let (after_code, after_out, _) = @process.collect_output("ls", [
    "-ld", config_full,
  ])
  assert_eq(after_code, 0)
  assert_true(
    after_out.text().trim().has_prefix("-rw-------"),
    msg="expected -rw------- after install, got: \{after_out.text()}",
  )
}

///|
async test "check_bundle reports unsupported-lock without reading an unreadable locked path" {
  let root = @fs.tmpdir(prefix="guard-mask-check")
  defer @fs.rmdir(root, recursive=true)
  let repo = @extension.RepositoryPath(root)
  let eng_tool = engine_tool(test_tool("0.3.0"))
  let _ = install_bundle(repo, factory_test_layout(), eng_tool, choose=(_, _) => {
    Choice(
      factory_test_bundle(false),
      selection=@bundle.Selection::single("agents", ["codex"]),
    )
  })
  // Turn the locked file into a directory (unreadable as a regular file).
  let skill_full = path_in(root, ".agents/skills/example/SKILL.md")
  @fs.remove(skill_full)
  @fs.mkdir(skill_full)
  let lock_full = path_in(root, ".config/factory.lock.json")
  let lock = @fs.read_file(lock_full).text()
  // Unknown selection key at the same tool version -> unsupported-lock without reading files.
  let with_profile = lock.replace(
    old="\"selection\": {",
    new="\"selection\": {\n    \"profile\": [\"rust\"],",
  )
  @fs.write_file(lock_full, with_profile, create_mode=CreateOrTruncate)
  let report_key = check_bundle(
    repo,
    factory_test_layout(),
    bundle=_ => try! factory_test_bundle(false),
    expected=Factory,
    level=BundleLevel(eng_tool),
  )
  assert_eq(report_key.problems().map(p => p.code()), ["unsupported-lock"])
  // Unknown agent id at the same tool version -> unsupported-lock without reading files.
  let with_zed = lock.replace(old="\"codex\"", new="\"zed\"")
  @fs.write_file(lock_full, with_zed, create_mode=CreateOrTruncate)
  let report_agent = check_bundle(
    repo,
    factory_test_layout(),
    bundle=_ => try! factory_test_bundle(false),
    expected=Factory,
    level=BundleLevel(eng_tool),
  )
  assert_eq(report_agent.problems().map(p => p.code()), ["unsupported-lock"])
}

///|
async test "install_schema reports lock refusals before malformed config YAML can mask them" {
  let root = @fs.tmpdir(prefix="guard-mask-schema")
  defer @fs.rmdir(root, recursive=true)
  let repo = @extension.RepositoryPath(root)
  let t = test_tool("0.3.0")
  let _ = install_schema(repo, t, Some(HtmlDesign))
  // Corrupt openspec/config.yaml with invalid YAML.
  @fs.write_file(
    path_in(root, "openspec/config.yaml"),
    ":::not: [valid: yaml",
    create_mode=CreateOrTruncate,
  )
  // 1. Schema change refusal must not be masked by malformed config.
  let schema_change_msg = error_text(() => {
    let _ = install_schema(repo, t, Some(MoonrockzDesign))
  })
  assert_true(
    schema_change_msg.has_prefix(
      "Lock records html-design; this install selects moonrockz-design.",
    ),
    msg=schema_change_msg,
  )
  // 2. Unknown locked path must not be masked by malformed config.
  let lock_full = path_in(root, "openspec/extensions.lock.json")
  let lock = @fs.read_file(lock_full).text()
  let extra_path = lock.replace(
    old="\"files\": {",
    new="\"files\": {\n    \"openspec/schemas/html-design/extra.md\": \"\{"0".repeat(64)}\",",
  )
  @fs.write_file(lock_full, extra_path, create_mode=CreateOrTruncate)
  let unknown_path_msg = error_text(() => {
    let _ = install_schema(repo, t, Some(HtmlDesign))
  })
  assert_true(
    unknown_path_msg.has_prefix(
      "Lock records openspec/schemas/html-design/extra.md,",
    ),
    msg=unknown_path_msg,
  )
  // 3. Unsupported lock must not be masked by malformed config.
  @fs.write_file(lock_full, "{}", create_mode=CreateOrTruncate)
  let unsupported_msg = error_text(() => {
    let _ = install_schema(repo, t, Some(HtmlDesign))
  })
  assert_true(
    unsupported_msg.has_prefix("Unsupported extension lock ("),
    msg=unsupported_msg,
  )
}

///|
async test "install_schema reports lock refusals before an unreadable openspec/config.yaml directory can mask them" {
  let root = @fs.tmpdir(prefix="guard-mask-unreadable-config")
  defer @fs.rmdir(root, recursive=true)
  let repo = @extension.RepositoryPath(root)
  let t = test_tool("0.3.0")
  let _ = install_schema(repo, t, Some(HtmlDesign))
  // Replace openspec/config.yaml with a directory so reading it would fail with an I/O error.
  let config_full = path_in(root, "openspec/config.yaml")
  @fs.remove(config_full)
  @fs.mkdir(config_full)
  // 1. Schema change refusal must not be masked by an unreadable config directory.
  let schema_change_msg = error_text(() => {
    let _ = install_schema(repo, t, Some(MoonrockzDesign))
  })
  assert_true(
    schema_change_msg.has_prefix(
      "Lock records html-design; this install selects moonrockz-design.",
    ),
    msg=schema_change_msg,
  )
  // 2. Unknown locked path must not be masked by an unreadable config directory (with or without --schema).
  let lock_full = path_in(root, "openspec/extensions.lock.json")
  let lock = @fs.read_file(lock_full).text()
  let extra_path = lock.replace(
    old="\"files\": {",
    new="\"files\": {\n    \"openspec/schemas/html-design/extra.md\": \"\{"0".repeat(64)}\",",
  )
  @fs.write_file(lock_full, extra_path, create_mode=CreateOrTruncate)
  let unknown_path_msg = error_text(() => {
    let _ = install_schema(repo, t, None)
  })
  assert_true(
    unknown_path_msg.has_prefix(
      "Lock records openspec/schemas/html-design/extra.md,",
    ),
    msg=unknown_path_msg,
  )
  // 3. Unsupported lock must not be masked by an unreadable config directory (with or without --schema).
  @fs.write_file(lock_full, "{}", create_mode=CreateOrTruncate)
  let unsupported_msg = error_text(() => {
    let _ = install_schema(repo, t, None)
  })
  assert_true(
    unsupported_msg.has_prefix("Unsupported extension lock ("),
    msg=unsupported_msg,
  )
}

///|
async test "html-design install escapes an unknown top-level lock key and keeps one line" {
  let root = @fs.tmpdir(prefix="openspec-ext-unknown-top-")
  defer @fs.rmdir(root, recursive=true)
  let repo = @extension.RepositoryPath(root)
  let t = test_tool("0.2.0")
  install(repo, t)
  let lock_full = path_in(root, "openspec/extensions.lock.json")
  let lock = @fs.read_file(lock_full).text()
  let crafted = lock.replace(
    old="\"files\": {",
    new="\"a\\nb\": 1,\n  \"files\": {",
  )
  @fs.write_file(lock_full, crafted, create_mode=CreateOrTruncate)
  let msg = error_text(() => install(repo, t))
  assert_false(msg.contains("\n"), msg~)
  assert_true(msg.contains("unsupported top-level field \"a\\nb\""), msg~)
}
