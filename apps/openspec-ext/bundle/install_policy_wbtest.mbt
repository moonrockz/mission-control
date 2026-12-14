///|
test "InstallPolicy SafeRepair normalizes CRLF managed and retired files while still refusing local edits" {
  let layout = factory_layout([SelectionRule("agents", ["claude", "codex"])])
  let tool = Tool(
    "moonrockz/mission-control",
    @contracts.Version::Version("0.17.0"),
  )
  let kept = ManagedPath(".agents/skills/a/SKILL.md")
  let retired_path = ManagedPath(".claude/skills/a/SKILL.md")
  let lf_kept = b"line1\nline2\n"
  let crlf_kept = b"line1\r\nline2\r\n"
  let lf_retired = b"ret1\nret2\n"
  let crlf_retired = b"ret1\r\nret2\r\n"

  let prev_bundle = Bundle(
    Factory,
    files=[ManagedFile(kept, lf_kept), ManagedFile(retired_path, lf_retired)],
    known=[kept, retired_path],
  )
  let prev_sel = Selection::single("agents", ["claude", "codex"])
  let prev_lock = read_lock(
    layout,
    Some(lock_text(LockTarget(layout, prev_bundle, prev_sel), tool)),
  )

  let next_bundle = Bundle(Factory, files=[ManagedFile(kept, lf_kept)], known=[
    kept, retired_path,
  ])
  let next_target = LockTarget(
    layout,
    next_bundle,
    Selection::single("agents", ["codex"]),
  )

  // Strict refuses CRLF managed file.
  let strict_err = try {
    let _ = plan_install(
      target=next_target,
      tool~,
      previous=prev_lock,
      current=p => if p == kept { Some(crlf_kept) } else { Some(crlf_retired) },
      policy=Strict,
    )
    None
  } catch {
    err => Some(err)
  }
  assert_true(strict_err is Some(LineEndings(_)))

  // SafeRepair normalizes CRLF managed file AND deletes CRLF-only retired file.
  let safe_plan = plan_install(
    target=next_target,
    tool~,
    previous=prev_lock,
    current=p => if p == kept { Some(crlf_kept) } else { Some(crlf_retired) },
    policy=SafeRepair,
  )
  assert_eq(safe_plan.writes().map(f => f.path()), [kept])
  assert_eq(safe_plan.deletes(), [retired_path])

  // SafeRepair still refuses non-CRLF local edits.
  let safe_edit_err = try {
    let _ = plan_install(
      target=next_target,
      tool~,
      previous=prev_lock,
      current=p => if p == kept { Some(b"edited\n") } else { Some(lf_retired) },
      policy=SafeRepair,
    )
    None
  } catch {
    err => Some(err)
  }
  assert_true(safe_edit_err is Some(LocalEdit(_)))

  // ForceRepair overwrites local edit AND deletes edited retired file.
  let force_plan = plan_install(
    target=next_target,
    tool~,
    previous=prev_lock,
    current=p => {
      if p == kept {
        Some(b"edited\n")
      } else {
        Some(b"edited ret\n")
      }
    },
    policy=ForceRepair,
  )
  assert_eq(force_plan.writes().map(f => f.path()), [kept])
  assert_eq(force_plan.deletes(), [retired_path])
}
