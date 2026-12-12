// Unit tests for pure cross-platform `check_store_outside_git`,
// `ancestor_folders`, `rejoin_real_path`, and `InstanceFolder::runs_dir()`.

///|
test "InstanceFolder::runs_dir appends runs on every platform" {
  let linux_base = @core.BaseFolder::of_env(
    Linux,
    Map([("MISSION_CONTROL_HOME", "/var/lib/mc")]),
  )
  let inst = linux_base.instance(@app.InstanceName("default"))
  assert_eq(inst.runs_dir().to_string(), "/var/lib/mc/instances/default/runs")

  let win_base = @core.BaseFolder::of_env(
    Windows,
    Map([("MISSION_CONTROL_HOME", "C:\\Data\\mc")]),
  )
  let win_inst = win_base.instance(@app.InstanceName("default"))
  assert_eq(
    win_inst.runs_dir().to_string(),
    "C:\\Data\\mc\\instances\\default\\runs",
  )
}

///|
test "check_store_outside_git enforces containment across Linux, macOS, and Windows paths" {
  // Linux: inside git repo refused, sibling outside allowed.
  let l_repo = @core.FolderPath("/home/dev/repo", Linux)
  let l_inside = @core.FolderPath("/home/dev/repo/.mc/runs", Linux)
  let l_sibling = @core.FolderPath("/home/dev/repo-data/runs", Linux)
  assert_eq(@core.check_store_outside_git(l_inside, [l_repo], []), Err(l_repo))
  assert_eq(@core.check_store_outside_git(l_sibling, [l_repo], []), Ok(()))

  // macOS: workspace root containment.
  let m_ws = @core.FolderPath("/Users/dev/Work/app", MacOs)
  let m_store = @core.FolderPath("/Users/dev/Work/app/sub/runs", MacOs)
  assert_eq(@core.check_store_outside_git(m_store, [], [m_ws]), Err(m_ws))

  // Windows: case-folding, lowercase drive letter, verbatim \\?\ prefix, and UNC share.
  let w_repo = @core.FolderPath("c:\\Users\\Dev\\Repo", Windows)
  let w_store_verbatim = @core.FolderPath(
    "\\\\?\\C:\\users\\dev\\repo\\nested\\runs",
    Windows,
  )
  assert_eq(
    @core.check_store_outside_git(w_store_verbatim, [w_repo], []),
    Err(w_repo),
  )

  let unc_repo = @core.FolderPath("\\\\Server\\Share\\Project", Windows)
  let unc_store = @core.FolderPath(
    "\\\\?\\UNC\\server\\share\\project\\runs",
    Windows,
  )
  let unc_outside = @core.FolderPath("\\\\server\\share\\other\\runs", Windows)
  assert_eq(
    @core.check_store_outside_git(unc_store, [unc_repo], []),
    Err(unc_repo),
  )
  assert_eq(@core.check_store_outside_git(unc_outside, [unc_repo], []), Ok(()))

  // Ancestors and suffix rejoining.
  let ancestors = @core.ancestor_folders(@core.FolderPath("/a/b/c", Linux))
  assert_eq(ancestors.length(), 4)
  assert_eq(
    @core.rejoin_real_path(@core.FolderPath("/a", Linux), ["b", "c"]).to_string(),
    "/a/b/c",
  )
}
