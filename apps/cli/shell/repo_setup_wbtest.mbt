///|
async test "MachineRepoSetupHost inspects and repairs broken setup on real disk" {
  let root = @fs.tmpdir(prefix="cli-shell-doctor-fix")
  defer @openspec_host.remove_tree(@openspec_ext.RepositoryPath(root))
  let repo = @openspec_ext.RepositoryPath(root)

  // Clean uninitialized repo passes cleanly.
  let host_impl : &@command.RepoSetupHost = MachineRepoSetupHost::{ }
  let initial = host_impl.inspect_repo(root)
  assert_eq(initial.factory, NotInstalled)
  assert_eq(initial.openspec, NotInstalled)
  assert_eq(initial.gitattributes, NotRequired)

  // Install factory bundle + OpenSpec schema + .gitattributes via preview & apply.
  let sel : @openspec_host.RepoSetupSelection = {
    agents: [Claude, Codex],
    profile: Moonbit,
    openspec_schema: Some(MoonrockzDesign),
    update_gitattributes: true,
    run_openspec_init: false,
  }
  let preview = @openspec_host.preview_repo_setup(repo, sel)
  let _ = @openspec_host.apply_repo_setup(repo, sel, preview.digest)

  // Delete a managed skill file, corrupt a wrapper to CRLF, delete .gitattributes.
  let skill = "\{root}/.agents/skills/code-review/SKILL.md"
  let wrapper = "\{root}/.claude/skills/mission-control/SKILL.md"
  @fs.remove(skill)
  let wrapper_text = @fs.read_file(wrapper).text()
  @fs.write_file(
    wrapper,
    @utf8.encode(wrapper_text.replace_all(old="\n", new="\r\n")),
  )
  @fs.remove("\{root}/.gitattributes")

  let broken = host_impl.inspect_repo(root)
  assert_true(broken.factory is Broken(_))
  assert_true(broken.has_crlf_drift)
  assert_true(broken.gitattributes is MissingRules(_))

  // Safe repair fixes missing file, CRLF, and .gitattributes cleanly.
  let repaired = host_impl.repair_repo(root, Safe)
  assert_eq(repaired.refusals, [])
  assert_true(repaired.after.factory is Healthy(_))
  assert_eq(repaired.after.gitattributes, Healthy)

  // Locally edited managed file is refused by Safe and fixed by Force.
  @fs.write_file(skill, b"local edit\n")
  let refused = host_impl.repair_repo(root, Safe)
  assert_eq(refused.local_edit_paths, [".agents/skills/code-review/SKILL.md"])
  let forced = host_impl.repair_repo(root, Force)
  assert_eq(forced.refusals, [])
  assert_true(forced.after.factory is Healthy(_))
}
