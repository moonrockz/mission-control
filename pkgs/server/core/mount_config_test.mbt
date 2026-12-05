///|
fn run_mount_inquiry(
  inquiry : @core.Inquiry[@core.MountConfigResult],
  files : Map[String, @core.FileText],
) -> @core.MountConfigResult {
  let mut step = inquiry
  for _ in 0..<2048 {
    match step {
      Done(value) => return value
      ReadFile(path, next) => {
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
  guard res.problems[0]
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
  assert_true(res_parse.problems.iter().any(p => p is ConfigParseFailed(..)))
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
  assert_true(res_big.problems.iter().any(p => p is ConfigTooLarge(..)))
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
