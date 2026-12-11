///|
fn run_mount_inquiry(
  inquiry : @core.Inquiry[@core.MountConfigResult],
  files : Map[String, @core.FileText],
) -> @core.MountConfigResult {
  let mut step = inquiry
  for _ in 0..<2048 {
    match step {
      Done(value) => return value
      ReadFile(path, next) | ReadFileUpTo(path, _, next) => {
        let answer = files.get(path.to_string()).unwrap_or(Missing)
        step = next(answer)
      }
      Names(dir, next) => {
        let dir_str = dir.to_string()
        let prefix = if dir_str == "/" { "/" } else { dir_str + "/" }
        let entries : Array[String] = []
        for path, _ in files {
          guard path.has_prefix(prefix) else { continue }
          let rest = path[prefix.length():].to_owned()
          let name = match rest.find("/") {
            Some(at) => rest[:at].to_owned()
            None => rest
          }
          if !entries.contains(name) {
            entries.push(name)
          }
        }
        let listing : @core.Listing = if entries.is_empty() {
          Missing
        } else {
          Entries(ReadOnlyArray::from_array(entries))
        }
        step = next(listing)
      }
      Look(_, next) => step = next(Missing)
      RealPath(path, next) => step = next(Resolved(path))
      Run(_, next) => step = next(NotInstalled)
    }
  }
  panic()
}

///|
test "trust_tier_of_file_role maps every FileRole exhaustively and treats UserOverride as LocalMount" {
  assert_eq(@core.trust_tier_of_file_role(System), SystemMount)
  assert_eq(@core.trust_tier_of_file_role(Global), UserMount)
  assert_eq(@core.trust_tier_of_file_role(Explicit), UserMount)
  assert_eq(@core.trust_tier_of_file_role(Workspace), ProjectMount)
  assert_eq(@core.trust_tier_of_file_role(Member), ProjectMount)
  assert_eq(@core.trust_tier_of_file_role(Legacy), ProjectMount)
  assert_eq(@core.trust_tier_of_file_role(EnvironmentFile), ProjectMount)
  let profile = @config.ProfileName::parse("ci")
  assert_eq(@core.trust_tier_of_file_role(ProfileFile(profile)), ProjectMount)
  assert_eq(@core.trust_tier_of_file_role(LocalOverride), LocalMount)
  assert_eq(@core.trust_tier_of_file_role(UserOverride), LocalMount)
}

///|
test "load_workspace_mounts isolates trust layers, maps UserOverride to LocalMount, and refuses shadowing" {
  let ws_root = @core.FolderPath::FolderPath("/code/payments", Linux)
  let env : @core.HostEnv = {
    platform: Linux,
    system_config_dir: None,
    user_config_dir: None,
    env_vars: [
      ("HOME", "/home/ada"),
      ("XDG_CONFIG_HOME", "/home/ada/.config"),
      ("MISSION_CONTROL__WORKSPACE__MOUNTS__EVIL__KIND", "folder"),
      ("MISSION_CONTROL__WORKSPACE__MOUNTS__EVIL__ROLE", "knowledge-base"),
      ("MISSION_CONTROL__WORKSPACE__MOUNTS__EVIL__PATH", "/etc"),
    ],
  }
  let files : Map[String, @core.FileText] = {
    "/etc/mission-control/mission-control.toml": Found(
      (
        #|[workspace.mounts.org-kb]
        #|kind = "folder"
        #|role = "knowledge-base"
        #|path = "/etc/org-kb"
        #|
        #|[workspace.mounts.sys-policy]
        #|kind = "folder"
        #|role = "policy"
        #|path = "/etc/org-policy"
      ),
    ),
    "/home/ada/.config/mission-control/mission-control.toml": Found(
      (
        #|[workspace.mounts.org-kb]
        #|kind = "folder"
        #|role = "knowledge-base"
        #|path = "/org/pci-kb"
        #|access = "read-write"
      ),
    ),
    "/code/payments/mission-control.toml": Found(
      (
        #|[workspace.mounts.org-kb]
        #|kind = "folder"
        #|role = "knowledge-base"
        #|path = "local-kb"
        #|
        #|[workspace.mounts.shared]
        #|kind = "folder"
        #|role = "dictionary"
        #|path = "shared/glossary"
      ),
    ),
    "/code/payments/mission-control.user.toml": Found(
      (
        #|[workspace.mounts.user-override-escape]
        #|kind = "folder"
        #|role = "knowledge-base"
        #|path = "/etc"
      ),
    ),
  }
  let res = run_mount_inquiry(
    @core.load_workspace_mounts(None, Some(ws_root), env),
    files,
  )
  assert_eq(res.problems.length(), 0)
  assert_eq(res.errors.length(), 0)
  // Expect: sys-policy (SystemMount), org-kb (UserMount overriding SystemMount),
  // org-kb (ProjectMount -> Refused(ShadowsTrustedMount)), shared (ProjectMount),
  // user-override-escape (LocalMount -> Refused(InvalidPath(AbsolutePath))).
  // No `evil` from env var!
  assert_eq(res.mounts.length(), 5)
  assert_false(
    res.mounts
    .iter()
    .any(m => {
      match m {
        Accepted(s) => s.name.to_string() == "evil"
        Refused(r) => r.name.to_string() == "evil"
      }
    }),
  )
  // UserMount replaced SystemMount for org-kb.
  let user_org = res.mounts
    .iter()
    .find_first(m => {
      match m {
        Accepted(s) => s.name.to_string() == "org-kb"
        Refused(_) => false
      }
    })
  guard user_org is Some(Accepted(org_spec)) else {
    fail("expected Accepted UserMount org-kb")
  }
  assert_eq(org_spec.trust(), UserMount)
  assert_eq(org_spec.access(), ReadWrite)
  assert_eq(org_spec.target().display(), "/org/pci-kb")
  // ProjectMount org-kb is separately refused as ShadowsTrustedMount.
  let shadowed_org = res.mounts
    .iter()
    .find_first(m => {
      match m {
        Refused(r) =>
          r.name.to_string() == "org-kb" && r.reason == ShadowsTrustedMount
        _ => false
      }
    })
  assert_true(shadowed_org is Some(_))
  // mission-control.user.toml is treated as LocalMount (untrusted), so /etc is refused.
  let user_override_refused = res.mounts
    .iter()
    .find_first(m => {
      match m {
        Refused(r) =>
          r.name.to_string() == "user-override-escape" &&
          r.trust == LocalMount &&
          r.reason is InvalidPath(InvalidTreePath(rule=AbsolutePath, ..))
        _ => false
      }
    })
  assert_true(user_override_refused is Some(_))
}

///|
test "load_workspace_mounts enforces project refusal rules, unknown-key warnings, invalid entries, and invalid mount names" {
  let ws_root = @core.FolderPath::FolderPath("/code/payments", Linux)
  let env = @core.HostEnv::empty(Linux)
  let files : Map[String, @core.FileText] = {
    "/code/payments/mission-control.toml": Found(
      (
        #|[workspace.mounts.escape]
        #|kind = "folder"
        #|role = "knowledge-base"
        #|path = "../secrets"
        #|
        #|[workspace.mounts.writable]
        #|kind = "folder"
        #|role = "knowledge-base"
        #|path = "docs"
        #|access = "read-write"
        #|
        #|[workspace.mounts.good-with-extra]
        #|kind = "folder"
        #|role = "knowledge-base"
        #|path = "docs"
        #|branch = "main"
        #|
        #|[workspace.mounts.bad-role]
        #|kind = "folder"
        #|role = "unknown"
        #|path = "docs"
        #|
        #|[workspace.mounts."Bad Name"]
        #|kind = "folder"
        #|role = "knowledge-base"
        #|path = "docs"
      ),
    ),
  }
  let res = run_mount_inquiry(
    @core.load_workspace_mounts(None, Some(ws_root), env),
    files,
  )
  // Invalid mount name emits SourceProblem::InvalidMountName without dropping others.
  assert_eq(res.problems.length(), 1)
  guard res.problems[0].problem
    is InvalidMountName(name="Bad Name", rule=InvalidStart, ..) else {
    fail("expected InvalidMountName for Bad Name")
  }
  // Unknown key `branch` emits a warning and keeps the mount Accepted.
  assert_eq(res.warnings.length(), 1)
  assert_eq(res.warnings[0].key, "workspace.mounts.good-with-extra.branch")
  // bad-role and Bad Name produce config errors.
  assert_eq(res.errors.length(), 2)
  assert_true(
    res.errors.iter().any(e => e.key == "workspace.mounts.bad-role.role"),
  )
  // Verify each evaluated mount reason.
  assert_true(
    res.mounts
    .iter()
    .any(m => {
      m is Refused(r) &&
      r.reason is InvalidPath(InvalidTreePath(rule=PathTraversal, ..)) &&
      r.name.to_string() == "escape"
    }),
  )
  assert_true(
    res.mounts
    .iter()
    .any(m => {
      m is Refused(r) &&
      r.reason == WriteAccessNotAllowed &&
      r.name.to_string() == "writable"
    }),
  )
  assert_true(
    res.mounts
    .iter()
    .any(m => m is Accepted(spec) && spec.name.to_string() == "good-with-extra"),
  )
  assert_true(
    res.mounts
    .iter()
    .any(m => {
      m is Refused(r) &&
      r.reason is InvalidEntry(_) &&
      r.name.to_string() == "bad-role"
    }),
  )
}

///|
test "load_workspace_mounts reports malformed and oversized project files without hiding trusted mounts" {
  let ws_root = @core.FolderPath::FolderPath("/code/payments", Linux)
  let env : @core.HostEnv = {
    platform: Linux,
    system_config_dir: None,
    user_config_dir: None,
    env_vars: [("HOME", "/home/ada"), ("XDG_CONFIG_HOME", "/home/ada/.config")],
  }
  // Malformed project TOML
  let malformed_files : Map[String, @core.FileText] = {
    "/home/ada/.config/mission-control/mission-control.toml": Found(
      (
        #|[workspace.mounts.org-kb]
        #|kind = "folder"
        #|role = "knowledge-base"
        #|path = "/org/pci-kb"
      ),
    ),
    "/code/payments/mission-control.toml": Found("not = [valid toml"),
  }
  let res_parse = run_mount_inquiry(
    @core.load_workspace_mounts(None, Some(ws_root), env),
    malformed_files,
  )
  assert_eq(res_parse.mounts.length(), 1)
  assert_true(
    res_parse.problems.iter().any(p => p.problem is ConfigParseFailed(..)),
  )
  // Oversized project TOML
  let oversized_files : Map[String, @core.FileText] = {
    "/home/ada/.config/mission-control/mission-control.toml": Found(
      (
        #|[workspace.mounts.org-kb]
        #|kind = "folder"
        #|role = "knowledge-base"
        #|path = "/org/pci-kb"
      ),
    ),
    "/code/payments/mission-control.toml": TooLarge,
  }
  let res_big = run_mount_inquiry(
    @core.load_workspace_mounts(None, Some(ws_root), env),
    oversized_files,
  )
  assert_eq(res_big.mounts.length(), 1)
  assert_true(res_big.problems.iter().any(p => p.problem is ConfigTooLarge(..)))
}

///|
test "load_workspace_mounts does not misclassify user config in HOME when workspace lives under HOME" {
  let ws_root = @core.FolderPath::FolderPath("/home/ada/code/payments", Linux)
  let env : @core.HostEnv = {
    platform: Linux,
    system_config_dir: None,
    user_config_dir: None,
    env_vars: [("HOME", "/home/ada")],
  }
  let files : Map[String, @core.FileText] = {
    "/home/ada/.mission-control/mission-control.toml": Found(
      (
        #|[workspace.mounts.org-kb]
        #|kind = "folder"
        #|role = "knowledge-base"
        #|path = "/org/pci-kb"
      ),
    ),
  }
  let res = run_mount_inquiry(
    @core.load_workspace_mounts(None, Some(ws_root), env),
    files,
  )
  assert_eq(res.mounts.length(), 1)
  guard res.mounts[0] is Accepted(spec) else {
    fail("expected single Accepted UserMount")
  }
  assert_eq(spec.trust(), UserMount)
}

///|
fn load_plan_result(
  files : Map[String, @core.FileText],
) -> @core.MountConfigResult raise {
  let env : @core.HostEnv = {
    platform: Linux,
    system_config_dir: None,
    user_config_dir: None,
    env_vars: [("HOME", "/home/ada"), ("XDG_CONFIG_HOME", "/home/ada/.config")],
  }
  run_mount_inquiry(
    @core.load_workspace_mounts(
      None,
      Some(@core.FolderPath::FolderPath("/code/payments", Linux)),
      env,
    ),
    files,
  )
}

///|
test "workspace.bundles entry gives a declared root" {
  let res = load_plan_result({
    "/code/payments/mission-control.toml": Found(
      (
        #|[workspace.bundles.glossary]
        #|path = "glossary"
      ),
    ),
  })
  assert_eq(res.problems.length(), 0)
  assert_eq(res.plan.declared.length(), 1)
  assert_eq(res.plan.declared[0].name.to_string(), "glossary")
  assert_eq(res.plan.declared[0].path.to_string(), "glossary")
  assert_true(res.plan.okf_scan)
  assert_true(res.plan.legacy)
}

///|
test "workspace.bundles refuses bad paths" {
  let res = load_plan_result({
    "/code/payments/mission-control.toml": Found(
      (
        #|[workspace.bundles.abs]
        #|path = "/org/kb"
        #|
        #|[workspace.bundles.dot]
        #|path = "."
        #|
        #|[workspace.bundles.back]
        #|path = 'docs\kb'
        #|
        #|[workspace.bundles.up]
        #|path = "../x"
      ),
    ),
  })
  assert_eq(res.plan.declared.length(), 0)
  assert_eq(res.problems.length(), 4)
  let expected = [
    ("abs", "InvalidPath(AbsolutePath)"),
    ("back", "InvalidPath(BackslashNotAllowed)"),
    ("dot", "InvalidPath(DotSegment)"),
    ("up", "InvalidPath(PathTraversal)"),
  ]
  for i in 0..<4 {
    guard res.problems[i].problem is InvalidBundleEntry(name~, reason~, ..) else {
      fail("expected InvalidBundleEntry")
    }
    assert_eq((name, reason), expected[i])
  }
}

///|
test "workspace.bundles in the user file is refused" {
  let res = load_plan_result({
    "/home/ada/.config/mission-control/mission-control.toml": Found(
      (
        #|[workspace.bundles.notes]
        #|path = "notes"
      ),
    ),
  })
  assert_eq(res.plan.declared.length(), 0)
  assert_eq(res.problems.length(), 1)
  guard res.problems[0].problem is InvalidBundleEntry(origin~, name~, reason~) else {
    fail("expected InvalidBundleEntry")
  }
  assert_eq(name, "notes")
  assert_eq(reason, "use a mount for a folder outside the workspace")
  assert_eq(
    origin.to_string(),
    "/home/ada/.config/mission-control/mission-control.toml",
  )
}

///|
test "Local bundle entry replaces Project entry" {
  let res = load_plan_result({
    "/code/payments/mission-control.toml": Found(
      (
        #|[workspace.bundles.kb]
        #|path = "project-kb"
      ),
    ),
    "/code/payments/mission-control.user.toml": Found(
      (
        #|[workspace.bundles.kb]
        #|path = "local-kb"
      ),
    ),
  })
  assert_eq(res.problems.length(), 0)
  assert_eq(res.plan.declared.length(), 1)
  assert_eq(res.plan.declared[0].path.to_string(), "local-kb")
}

///|
test "workspace.discovery precedence and type errors" {
  let res = load_plan_result({
    "/home/ada/.config/mission-control/mission-control.toml": Found(
      (
        #|[workspace.discovery]
        #|legacy = false
      ),
    ),
    "/code/payments/mission-control.toml": Found(
      (
        #|[workspace.discovery]
        #|legacy = "no"
      ),
    ),
    "/code/payments/mission-control.user.toml": Found(
      (
        #|[workspace.discovery]
        #|okf-scan = false
      ),
    ),
  })
  assert_false(res.plan.legacy)
  assert_false(res.plan.okf_scan)
  assert_eq(res.problems.length(), 1)
  guard res.problems[0].problem is InvalidDiscoverySetting(key~, reason~, ..) else {
    fail("expected InvalidDiscoverySetting")
  }
  assert_eq(key, "legacy")
  assert_eq(reason, "expected true or false")
}

///|
/// The name and the reason of each `InvalidBundleEntry` problem.
fn bundle_entry_problems(
  res : @core.MountConfigResult,
) -> Array[(String, String)] {
  res.problems
  .iter()
  .filter_map(p => {
    match p.problem {
      InvalidBundleEntry(name~, reason~, ..) => Some((name, reason))
      _ => None
    }
  })
  .collect()
}

///|
/// The key and the reason of each `InvalidDiscoverySetting` problem.
fn discovery_setting_problems(
  res : @core.MountConfigResult,
) -> Array[(String, String)] {
  res.problems
  .iter()
  .filter_map(p => {
    match p.problem {
      InvalidDiscoverySetting(key~, reason~, ..) => Some((key, reason))
      _ => None
    }
  })
  .collect()
}

///|
test "workspace.bundles refuses a bad name, a missing or wrong path, and an entry that is not a table" {
  let res = load_plan_result({
    "/code/payments/mission-control.toml": Found(
      (
        #|[workspace.bundles]
        #|plain = "notes"
        #|
        #|[workspace.bundles."Bad Name"]
        #|path = "notes"
        #|
        #|[workspace.bundles.empty]
        #|
        #|[workspace.bundles.number]
        #|path = 3
      ),
    ),
  })
  assert_eq(res.plan.declared.length(), 0)
  assert_eq(bundle_entry_problems(res), [
    ("Bad Name", "name must start with a lower-case letter or digit"),
    ("empty", "path is required"),
    ("number", "path must be a string"),
    ("plain", "expected a table with a path"),
  ])
}

///|
test "workspace.bundles reports an unknown key and keeps the entry" {
  let res = load_plan_result({
    "/code/payments/mission-control.toml": Found(
      (
        #|[workspace.bundles.glossary]
        #|path = "glossary"
        #|title = "Glossary"
      ),
    ),
  })
  assert_eq(res.plan.declared.map(d => d.path.to_string()), ["glossary"])
  assert_eq(bundle_entry_problems(res), [
    ("glossary", "`title` is not a bundle setting; the server ignores it"),
  ])
}

///|
test "workspace.bundles that is not a table is refused" {
  let res = load_plan_result({
    "/code/payments/mission-control.toml": Found(
      (
        #|[workspace]
        #|bundles = 3
      ),
    ),
  })
  assert_eq(res.plan.declared.length(), 0)
  assert_eq(bundle_entry_problems(res), [
    ("workspace.bundles", "expected a table of named bundles"),
  ])
}

///|
test "workspace.discovery reports an unknown key and keeps the defaults" {
  let res = load_plan_result({
    "/code/payments/mission-control.toml": Found(
      (
        #|[workspace.discovery]
        #|okf_scan = false
      ),
    ),
  })
  assert_true(res.plan.okf_scan)
  assert_true(res.plan.legacy)
  assert_eq(discovery_setting_problems(res), [
    (
      "okf_scan", "`okf_scan` is not a discovery setting; use okf-scan or legacy",
    ),
  ])
}

///|
test "workspace.discovery that is not a table is refused" {
  let res = load_plan_result({
    "/code/payments/mission-control.toml": Found(
      (
        #|[workspace]
        #|discovery = false
      ),
    ),
  })
  assert_true(res.plan.okf_scan)
  assert_true(res.plan.legacy)
  assert_eq(discovery_setting_problems(res), [
    ("workspace.discovery", "expected a table of discovery settings"),
  ])
}
