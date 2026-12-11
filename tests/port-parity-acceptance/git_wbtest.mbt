// Real-Git and filesystem acceptance tests for `mission-control-tools port`
// (`apps/tools/port/git`). Temporary repositories use `@core.isolated_git_settings()`
// and are cleaned up with `@server.remove_tree` so Windows read-only `.git/objects/`
// files delete reliably.

///|
priv struct PortFixtures {
  folder : @core.FolderPath
  source : @core.FolderPath
  target : @core.FolderPath
  env : Map[String, String]
  platform : @core.Platform
}

///|
fn set_env(
  env : Map[String, String],
  name : String,
  value : String,
  platform : @core.Platform,
) -> Unit {
  if platform is Windows {
    let same = env
      .keys()
      .filter(k => k != name && k.to_upper() == name.to_upper())
      .collect()
    for k in same {
      env.remove(k)
    }
  }
  env[name] = value
}

///|
async fn isolated_fixture_env(
  folder : @core.FolderPath,
  platform : @core.Platform,
) -> Map[String, String] {
  let inherited = @env.get_env_vars()
  let (code, out, err) = @process.collect_output(
    "git",
    ["rev-parse", "--local-env-vars"],
    inherit_env=false,
    extra_env=inherited,
    no_console_window=true,
  )
  guard code == 0 else {
    fail("git rev-parse --local-env-vars exited with \{code}: \{err.text()}")
  }
  let local_names = out
    .text()
    .split("\n")
    .map(name => name.trim().to_owned())
    .filter(name => !name.is_empty())
    .map(name => if platform is Windows { name.to_upper() } else { name })
    .collect()
  let env : Map[String, String] = Map([])
  for name, value in inherited {
    let probe = if platform is Windows { name.to_upper() } else { name }
    if !local_names.contains(probe) {
      env[name] = value
    }
  }
  let config = folder.join_tree(@app.TreePath("gitconfig"))
  @fs.write_file(config.to_string(), "", create_mode=CreateOrTruncate)
  set_env(env, "GIT_CONFIG_NOSYSTEM", "1", platform)
  set_env(env, "GIT_ATTR_NOSYSTEM", "1", platform)
  set_env(env, "GIT_CONFIG_GLOBAL", config.to_string(), platform)
  set_env(env, "GIT_CEILING_DIRECTORIES", folder.to_string(), platform)
  env
}

///|
async fn run_git_in(
  root : @core.FolderPath,
  env : Map[String, String],
  args : Array[String],
) -> String {
  let (code, out, err) = @process.collect_output(
    "git",
    args,
    inherit_env=false,
    extra_env=env,
    cwd=root.to_string(),
    no_console_window=true,
  )
  guard code == 0 else {
    fail("git \{args.join(" ")} exited with \{code}: \{err.text()}")
  }
  out.text()
}

///|
async fn init_git_repo(
  root : @core.FolderPath,
  env : Map[String, String],
) -> Unit {
  @fs.mkdir(root.to_string(), recursive=true, allow_exist=true)
  ignore(
    run_git_in(root, env, [
      "init", "--quiet", "--initial-branch=main", "--template=",
    ]),
  )
  for setting in @core.isolated_git_settings() {
    ignore(run_git_in(root, env, ["config", setting.name, setting.value]))
  }
}

///|
async fn write_repo_file(
  root : @core.FolderPath,
  rel_path : String,
  content : String,
) -> Unit {
  let file = root.join_tree(@app.TreePath(rel_path))
  guard file.parent() is Some(parent) else { fail("no parent for \{rel_path}") }
  @fs.mkdir(parent.to_string(), recursive=true, allow_exist=true)
  @fs.write_file(
    file.to_string(),
    @utf8.encode(content),
    create_mode=CreateOrTruncate,
  )
}

///|
async fn PortFixtures::source_git(
  self : PortFixtures,
  args : Array[String],
) -> String {
  run_git_in(self.source, self.env, args)
}

///|
async fn PortFixtures::commit_source(
  self : PortFixtures,
  files : Array[(String, String)],
  message : String,
) -> String {
  for pair in files {
    write_repo_file(self.source, pair.0, pair.1)
    ignore(self.source_git(["add", "--", pair.0]))
  }
  ignore(self.source_git(["commit", "--quiet", "--message", message]))
  self.source_git(["rev-parse", "HEAD"]).trim().to_owned()
}

///|
async fn PortFixtures::write_target_manifest(
  self : PortFixtures,
  yaml : String,
) -> Unit {
  write_repo_file(self.target, "openspec/port.yaml", yaml)
}

///|
async fn PortFixtures::write_target_spec(
  self : PortFixtures,
  cap : String,
) -> Unit {
  write_repo_file(self.target, "openspec/specs/\{cap}/spec.md", "# \{cap}\n")
}

///|
fn PortFixtures::reader(
  self : PortFixtures,
  extra_env~ : Map[String, String]? = None,
) -> @port_git.PortReader {
  let env = match extra_env {
    Some(custom) => custom
    None => self.env
  }
  @port_git.PortReader(environment=Exactly(env))
}

///|
async fn with_port_fixtures(run : async (PortFixtures) -> Unit) -> Unit {
  let platform = @server.machine_platform()
  let folder = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-port-acc-")),
    platform,
  )
  defer @server.remove_tree(folder)
  let source = folder.join_tree(@app.TreePath("source"))
  let target = folder.join_tree(@app.TreePath("target"))
  let env = isolated_fixture_env(folder, platform)
  init_git_repo(source, env)
  init_git_repo(target, env)
  run({ folder, source, target, env, platform, })
}

///|
fn manifest_yaml(pin : String, entries : String) -> String {
  "format: 1\nsource:\n  repository: https://github.com/example/source\n  tag: v0.5.0\n  commit: \{pin}\ncapabilities:\n\{entries}"
}

///|
async test "port check passes at pinned commit with flat and nested capabilities and renders JSON" {
  with_port_fixtures(fx => {
    let pin = fx.commit_source(
      [
        ("openspec/specs/.gitkeep", ""),
        ("openspec/specs/event-primitives/spec.md", "# Event Primitives\n"),
        ("openspec/specs/storage/jsonl/spec.md", "# JSONL Storage\n"),
      ],
      "initial specs",
    )
    fx.write_target_manifest(
      manifest_yaml(
        pin,
        (
          #|  - source: event-primitives
          #|    target: event-primitives
          #|    status: ported
          #|    wave: A
          #|    modules:
          #|      - core
          #|  - source: storage/jsonl
          #|    target: storage/jsonl
          #|    status: partial
          #|    note: Pending compaction.
          #|
        ),
      ),
    )
    fx.write_target_spec("event-primitives")
    fx.write_target_spec("storage/jsonl")

    let opts = @port.PortCheckOptions::parse(
      ["--source", fx.source.to_string(), "--repo", fx.target.to_string()][:],
    )
    let report = fx.reader().read_check(opts)
    let json_line = @port.render_json(report, scenario_tool()).stringify()
    @expect.expect_all(s => {
      s.expect(report.ok(), label=@port.render_text(report)).to_equal(true)
      s.expect(report.counts().total()).to_equal(2)
      s.expect(report.counts().ported()).to_equal(1)
      s.expect(report.counts().partial()).to_equal(1)
      s.expect(report.drift().length()).to_equal(0)
      s.expect(report.problems().length()).to_equal(0)
      s
      .expect(json_line.contains("\"ok\":true"), label=json_line)
      .to_equal(true)
      s
      .expect(json_line.contains("\"drift\":[]"), label=json_line)
      .to_equal(true)
      s
      .expect(json_line.contains("\"problems\":[]"), label=json_line)
      .to_equal(true)
    })
  })
}

///|
async test "port check detects unmapped source capability, unknown mapped capability, and missing target spec" {
  with_port_fixtures(fx => {
    let pin = fx.commit_source(
      [
        ("openspec/specs/event-primitives/spec.md", "# Event Primitives\n"),
        ("openspec/specs/testing-kits/spec.md", "# Testing Kits\n"),
      ],
      "specs",
    )
    fx.write_target_manifest(
      manifest_yaml(
        pin,
        (
          #|  - source: event-primitives
          #|    target: event-primitives
          #|    status: ported
          #|  - source: removed-cap
          #|    status: not-started
          #|
        ),
      ),
    )
    // Intentionally omit target spec for event-primitives.
    let opts = @port.PortCheckOptions::parse(
      ["--source", fx.source.to_string(), "--repo", fx.target.to_string()][:],
    )
    let report = fx.reader().read_check(opts)
    @expect.expect_all(s => {
      s.expect(report.ok()).to_equal(false)
      s
      .expect(
        report
        .problems()
        .iter()
        .map(p => (p.code(), p.capability().text()))
        .collect(),
      )
      .to_equal([
        ("missing-target-spec", "event-primitives"),
        ("unknown-source-capability", "removed-cap"),
        ("unmapped-source-capability", "testing-kits"),
      ])
    })
  })
}

///|
async test "port check detects added, modified (including non-spec file), nested, and deleted drift, and zero drift on code-only commit" {
  with_port_fixtures(fx => {
    let pin = fx.commit_source(
      [
        ("openspec/specs/event-primitives/spec.md", "# Event Primitives\n"),
        ("openspec/specs/storage/spec.md", "# Storage\n"),
        ("openspec/specs/storage/jsonl/spec.md", "# JSONL\n"),
        ("openspec/specs/legacy-cap/spec.md", "# Legacy\n"),
      ],
      "pinned specs",
    )
    fx.write_target_manifest(
      manifest_yaml(
        pin,
        (
          #|  - source: event-primitives
          #|    target: event-primitives
          #|    status: ported
          #|  - source: storage
          #|    target: storage
          #|    status: ported
          #|  - source: storage/jsonl
          #|    target: storage/jsonl
          #|    status: ported
          #|  - source: legacy-cap
          #|    status: not-started
          #|
        ),
      ),
    )
    fx.write_target_spec("event-primitives")
    fx.write_target_spec("storage")
    fx.write_target_spec("storage/jsonl")

    // 1. Code-only commit after pin -> zero drift, exit ok
    let code_only = fx.commit_source(
      [("src/main.mbt", "fn main {}\n")],
      "code only",
    )
    let opts_code = @port.PortCheckOptions::parse(
      [
        "--source",
        fx.source.to_string(),
        "--repo",
        fx.target.to_string(),
        "--compare",
        code_only,
      ][:],
    )
    let report_code = fx.reader().read_check(opts_code)
    @expect.expect_all(s => {
      s.expect(report_code.ok()).to_equal(true)
      s.expect(report_code.drift().length()).to_equal(0)
      s
      .expect(report_code.compare().map(c => c.equals_pin()))
      .to_equal(Some(false))
    })

    // 2. Compare equal to pin -> exit ok + equals_pin=true + informational note
    let opts_eq = @port.PortCheckOptions::parse(
      [
        "--source",
        fx.source.to_string(),
        "--repo",
        fx.target.to_string(),
        "--compare",
        pin,
      ][:],
    )
    let report_eq = fx.reader().read_check(opts_eq)
    @expect.expect_all(s => {
      s.expect(report_eq.ok()).to_equal(true)
      s
      .expect(report_eq.compare().map(c => c.equals_pin()))
      .to_equal(Some(true))
      s
      .expect(
        @port.render_text(report_eq).contains(
          "compared commit equals pinned commit",
        ),
      )
      .to_equal(true)
    })

    // 3. Spec drift: add design.md to event-primitives, edit storage/jsonl/spec.md,
    //    add snapshots/spec.md, delete legacy-cap/spec.md, touch .gitkeep
    ignore(
      fx.source_git(["rm", "--quiet", "openspec/specs/legacy-cap/spec.md"]),
    )
    let tip = fx.commit_source(
      [
        ("openspec/specs/event-primitives/design.md", "# Design notes\n"),
        ("openspec/specs/storage/jsonl/spec.md", "# JSONL v2\n"),
        ("openspec/specs/snapshots/spec.md", "# Snapshots\n"),
        ("openspec/specs/.gitkeep", "keep\n"),
      ],
      "spec drift",
    )
    let opts_drift = @port.PortCheckOptions::parse(
      [
        "--source",
        fx.source.to_string(),
        "--repo",
        fx.target.to_string(),
        "--compare",
        tip,
      ][:],
    )
    let report_drift = fx.reader().read_check(opts_drift)
    @expect.expect_all(s => {
      s.expect(report_drift.ok()).to_equal(false)
      s
      .expect(
        report_drift
        .drift()
        .iter()
        .map(d => (d.capability().text(), d.change().as_str()))
        .collect(),
      )
      .to_equal([
        ("event-primitives", "modified"),
        ("legacy-cap", "deleted"),
        ("snapshots", "added"),
        ("storage/jsonl", "modified"),
      ])
    })
  })
}

///|
async test "port check rejects --source subdirectory, older/unrelated --compare, and unknown ref" {
  with_port_fixtures(fx => {
    let older = fx.commit_source(
      [("openspec/specs/event-primitives/spec.md", "# v1\n")],
      "older",
    )
    let pin = fx.commit_source(
      [
        ("openspec/specs/event-primitives/spec.md", "# v2\n"),
        ("subdir/file.txt", "hi\n"),
      ],
      "pin",
    )
    // Create an unrelated orphan branch commit
    ignore(fx.source_git(["switch", "--quiet", "--orphan", "unrelated"]))
    let unrelated = fx.commit_source([("other.txt", "orphan\n")], "orphan")
    ignore(fx.source_git(["switch", "--quiet", "main"]))

    fx.write_target_manifest(
      manifest_yaml(
        pin,
        (
          #|  - source: event-primitives
          #|    status: not-started
          #|
        ),
      ),
    )

    // Subdirectory of source repo rejected
    let sub_dir = fx.source.join_tree(@app.TreePath("subdir")).to_string()
    let sub_opts = @port.PortCheckOptions::parse(
      ["--source", sub_dir, "--repo", fx.target.to_string()][:],
    )
    let sub_err : @port_git.PortReadError? = try {
      ignore(fx.reader().read_check(sub_opts))
      None
    } catch {
      err => Some(err)
    }

    // Older ancestor commit rejected
    let older_opts = @port.PortCheckOptions::parse(
      [
        "--source",
        fx.source.to_string(),
        "--repo",
        fx.target.to_string(),
        "--compare",
        older,
      ][:],
    )
    let older_err : @port_git.PortReadError? = try {
      ignore(fx.reader().read_check(older_opts))
      None
    } catch {
      err => Some(err)
    }

    // Unrelated commit rejected
    let unrelated_opts = @port.PortCheckOptions::parse(
      [
        "--source",
        fx.source.to_string(),
        "--repo",
        fx.target.to_string(),
        "--compare",
        unrelated,
      ][:],
    )
    let unrelated_err : @port_git.PortReadError? = try {
      ignore(fx.reader().read_check(unrelated_opts))
      None
    } catch {
      err => Some(err)
    }

    // Unknown compare ref fails with GitFailed
    let unknown_opts = @port.PortCheckOptions::parse(
      [
        "--source",
        fx.source.to_string(),
        "--repo",
        fx.target.to_string(),
        "--compare",
        "no-such-ref",
      ][:],
    )
    let unknown_err : @port_git.PortReadError? = try {
      ignore(fx.reader().read_check(unknown_opts))
      None
    } catch {
      err => Some(err)
    }

    @expect.expect_all(s => {
      s.expect(sub_err is Some(SourceNotGitRoot(_))).to_equal(true)
      s.expect(older_err is Some(CompareNotDescendant(..))).to_equal(true)
      s.expect(unrelated_err is Some(CompareNotDescendant(..))).to_equal(true)
      s.expect(unknown_err is Some(GitFailed(_))).to_equal(true)
    })
  })
}

///|
async test "port check ignores git replace refs, repo git config, and caller GIT_DIR" {
  with_port_fixtures(fx => {
    let pin = fx.commit_source(
      [("openspec/specs/event-primitives/spec.md", "# Real pinned spec\n")],
      "real pin",
    )
    // Make a second commit that drops event-primitives and adds decoy-cap, then
    // install a git replace ref pointing `pin` at the decoy commit.
    ignore(
      fx.source_git(["rm", "--quiet", "openspec/specs/event-primitives/spec.md"]),
    )
    let decoy = fx.commit_source(
      [("openspec/specs/decoy-cap/spec.md", "# Decoy\n")],
      "decoy",
    )
    ignore(fx.source_git(["replace", pin, decoy]))

    // Poison repository Git config settings
    for
      setting in [
        ("core.quotePath", "false"),
        ("color.ui", "always"),
        ("diff.renames", "copies"),
        ("diff.relative", "true"),
      ] {
      ignore(fx.source_git(["config", setting.0, setting.1]))
    }

    // Create a completely separate decoy repo and point caller GIT_DIR at it
    let other_repo = fx.folder.join_tree(@app.TreePath("other"))
    init_git_repo(other_repo, fx.env)
    write_repo_file(other_repo, "README.md", "other\n")
    ignore(run_git_in(other_repo, fx.env, ["add", "README.md"]))
    ignore(run_git_in(other_repo, fx.env, ["commit", "--quiet", "-m", "other"]))

    let poisoned_env = Map::from_iter(fx.env.iter())
    set_env(
      poisoned_env,
      "GIT_DIR",
      other_repo.join_tree(@app.TreePath(".git")).to_string(),
      fx.platform,
    )
    set_env(poisoned_env, "GIT_WORK_TREE", other_repo.to_string(), fx.platform)

    fx.write_target_manifest(
      manifest_yaml(
        pin,
        (
          #|  - source: event-primitives
          #|    target: event-primitives
          #|    status: ported
          #|
        ),
      ),
    )
    fx.write_target_spec("event-primitives")

    let opts = @port.PortCheckOptions::parse(
      ["--source", fx.source.to_string(), "--repo", fx.target.to_string()][:],
    )
    let report = fx.reader(extra_env=Some(poisoned_env)).read_check(opts)
    // Also exercise `--compare` under poisoned `diff.renames=copies` and `diff.relative=true`.
    let cmp_opts = @port.PortCheckOptions::parse(
      [
        "--source",
        fx.source.to_string(),
        "--compare",
        decoy,
        "--repo",
        fx.target.to_string(),
      ][:],
    )
    let cmp_report = fx
      .reader(extra_env=Some(poisoned_env))
      .read_check(cmp_opts)
    @expect.expect_all(s => {
      s.expect(report.ok(), label=@port.render_text(report)).to_equal(true)
      s.expect(report.counts().ported()).to_equal(1)
      s.expect(report.problems().length()).to_equal(0)
      s.expect(cmp_report.ok()).to_equal(false)
      s
      .expect(
        cmp_report
        .drift()
        .iter()
        .map(d => (d.capability().text(), d.change()))
        .collect(),
      )
      .to_equal([
        ("decoy-cap", @port.Added),
        ("event-primitives", @port.Deleted),
      ])
    })
  })
}

///|
async test "port status refuses symlinked manifest and symlinked target spec" {
  // Note: file symlinks on Windows may require Developer Mode/SeCreateSymbolicLinkPrivilege;
  // probe once and skip only if the OS refuses creating the symlink fixture itself.
  with_port_fixtures(fx => {
    let outside = fx.folder.join_tree(@app.TreePath("outside.yaml"))
    @fs.write_file(
      outside.to_string(),
      manifest_yaml(
        "1b9a565a75929469951b1a0e41ad7e5273023b37", "  - source: event-primitives\n    target: event-primitives\n    status: ported\n",
      ),
      create_mode=CreateOrTruncate,
    )
    let openspec_dir = fx.target.join_tree(@app.TreePath("openspec"))
    @fs.mkdir(openspec_dir.to_string(), recursive=true, allow_exist=true)
    let manifest_link = openspec_dir.join_tree(@app.TreePath("port.yaml"))
    let created_manifest_link = try {
      @fs.symlink(target=outside.to_string(), manifest_link.to_string())
      true
    } catch {
      _ => false
    }
    guard created_manifest_link else {
      // Only Windows without symlink privilege reaches here; fail on POSIX.
      if !(fx.platform is Windows) {
        fail("failed to create manifest symlink on POSIX")
      }
      return
    }
    let opts = @port.PortStatusOptions::parse(
      ["--repo", fx.target.to_string()][:],
    )
    let err_manifest : @port_git.PortReadError? = try {
      ignore(fx.reader().read_status(opts))
      None
    } catch {
      err => Some(err)
    }

    // Replace manifest symlink with a real manifest, then symlink target spec
    @fs.remove(manifest_link.to_string())
    fx.write_target_manifest(
      manifest_yaml(
        "1b9a565a75929469951b1a0e41ad7e5273023b37", "  - source: event-primitives\n    target: event-primitives\n    status: ported\n",
      ),
    )
    let outside_spec = fx.folder.join_tree(@app.TreePath("outside-spec.md"))
    @fs.write_file(
      outside_spec.to_string(),
      "# Outside\n",
      create_mode=CreateOrTruncate,
    )
    let spec_dir = fx.target.join_tree(
      @app.TreePath("openspec/specs/event-primitives"),
    )
    @fs.mkdir(spec_dir.to_string(), recursive=true, allow_exist=true)
    let spec_link = spec_dir.join_tree(@app.TreePath("spec.md"))
    @fs.symlink(target=outside_spec.to_string(), spec_link.to_string())

    let err_spec : @port_git.PortReadError? = try {
      ignore(fx.reader().read_status(opts))
      None
    } catch {
      err => Some(err)
    }

    @expect.expect_all(s => {
      s.expect(err_manifest is Some(Symlink(_))).to_equal(true)
      s.expect(err_spec is Some(Symlink(_))).to_equal(true)
    })
  })
}

///|
async test "port status returns ManifestInvalid on malformed YAML manifest" {
  with_port_fixtures(fx => {
    fx.write_target_manifest(
      "format: 1\nsource:\n  tag: 1.0\n  repository: https://example.com/r\n  commit: 1b9a565a75929469951b1a0e41ad7e5273023b37\ncapabilities: []\n",
    )
    let opts = @port.PortStatusOptions::parse(
      ["--repo", fx.target.to_string(), "--json"][:],
    )
    let err : @port_git.PortReadError? = try {
      ignore(fx.reader().read_status(opts))
      None
    } catch {
      e => Some(e)
    }
    @expect.expect(err is Some(ManifestInvalid(_))).to_equal(true)
  })
}
