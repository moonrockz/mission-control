///|
priv struct MapConfigFiles(Map[String, String])

///|
impl @settings.ConfigFiles for MapConfigFiles with fn read(self, path) {
  self.0.get(path.to_string())
}

///|
impl @settings.ConfigFiles for MapConfigFiles with fn list(self, dir) {
  let entries : Array[@config.DirEntry] = []
  let prefix = if dir.to_string() == "/" { "/" } else { dir.to_string() + "/" }
  for text, _ in self.0 {
    guard text.has_prefix(prefix) else { continue }
    let rest = text[prefix.length():].to_owned()
    let entry : @config.DirEntry = match rest.find("/") {
      Some(at) => { name: rest[:at].to_owned(), kind: Directory, }
      None => { name: rest, kind: File, }
    }
    if !entries.contains(entry) {
      entries.push(entry)
    }
  }
  if entries.is_empty() {
    None
  } else {
    Some(entries)
  }
}

///|
test "shown_settings excludes workspace.mounts keys including env-injected ones" {
  let place = linux("/w", env_vars={
    "HOME": "/home/ada",
    "XDG_CONFIG_HOME": "/home/ada/.config",
    "MISSION_CONTROL__WORKSPACE__MOUNTS__EVIL__PATH": "/etc",
  })
  let config = load_from(place.all_files(), {
    "/w/mission-control.toml": (
      #|[kb]
      #|use = ["openspec"]
      #|
      #|[workspace.mounts.shared]
      #|kind = "folder"
      #|role = "dictionary"
      #|path = "shared/glossary"
    ),
  })
  let keys = @settings.shown_settings(config).map(entry => entry.0)
  assert_true(keys.contains("kb.use"))
  assert_false(keys.iter().any(k => k.has_prefix("workspace.mounts")))
}

///|
async test "WorkspaceMountsConfig loads separate layers, ignores env vars, warns on unknown keys, and shows refused project mounts" {
  let place = linux("/w", env_vars={
    "HOME": "/home/ada",
    "XDG_CONFIG_HOME": "/home/ada/.config",
    "MISSION_CONTROL__WORKSPACE__MOUNTS__EVIL__KIND": "folder",
    "MISSION_CONTROL__WORKSPACE__MOUNTS__EVIL__ROLE": "knowledge-base",
    "MISSION_CONTROL__WORKSPACE__MOUNTS__EVIL__PATH": "/etc",
  })
  let files : MapConfigFiles = MapConfigFiles({
    "/home/ada/.config/mission-control/mission-control.toml": (
      #|[workspace.mounts.org-kb]
      #|kind = "folder"
      #|role = "knowledge-base"
      #|path = "/org/pci-kb"
      #|branch = "main"
    ),
    "/w/mission-control.toml": (
      #|[workspace.mounts.host]
      #|kind = "folder"
      #|role = "knowledge-base"
      #|path = "/etc"
    ),
  })
  let mounts = @settings.WorkspaceMountsConfig::load(files, place)
  let (errors, warnings) = mounts.problems()
  assert_eq(errors.length(), 0)
  assert_eq(warnings.length(), 1)
  assert_eq(warnings[0].key, "workspace.mounts.org-kb.branch")
  let shown = mounts.settings()
  assert_eq(shown.length(), 2)
  assert_eq(shown[0].0, "workspace.mounts.org-kb")
  assert_eq(
    shown[0].2,
    "/home/ada/.config/mission-control/mission-control.toml",
  )
  assert_eq(shown[1].0, "workspace.mounts.host")
  assert_true(shown[1].1.stringify().contains("refused"))
  assert_true(shown[1].1.stringify().contains("AbsolutePath"))
  assert_eq(shown[1].2, "/w/mission-control.toml")
}

///|
async test "WorkspaceMountsConfig reports validation errors for invalid role" {
  let place = linux("/w")
  let files : MapConfigFiles = MapConfigFiles({
    "/w/mission-control.toml": (
      #|[workspace.mounts.shared]
      #|kind = "folder"
      #|role = "unknown"
      #|path = "docs"
    ),
  })
  let mounts = @settings.WorkspaceMountsConfig::load(files, place)
  let (errors, warnings) = mounts.problems()
  assert_eq(warnings.length(), 0)
  assert_eq(errors.length(), 1)
  assert_eq(errors[0].key, "workspace.mounts.shared.role")
  assert_eq(errors[0].origin, Some("/w/mission-control.toml"))
}

///|
async test "WorkspaceMountsConfig surfaces oversized config files as errors instead of dropping mounts silently" {
  let place = linux("/w")
  let big = String::make(1024 * 1024 + 32, 'a')
  let files : MapConfigFiles = MapConfigFiles({ "/w/mission-control.toml": big })
  let mounts = @settings.WorkspaceMountsConfig::load(files, place)
  let (errors, _) = mounts.problems()
  assert_eq(errors.length(), 1)
  assert_eq(errors[0].origin, Some("/w/mission-control.toml"))
  assert_true(errors[0].message.contains("1 MiB"))
}
