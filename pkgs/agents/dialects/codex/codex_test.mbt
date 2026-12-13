///|
fn make_codex_request(
  prompt : String,
  policy : @core.MutationPolicy,
  working_dir~ : String = "/repo",
  handle~ : @core.ExternalSessionHandle? = None,
  worktree_binding~ : @core.WorktreeBinding? = None,
  model~ : String? = None,
) -> @core.TurnRequest raise {
  let ctx = @core.ContextPacket(
    action_id=@core.ActionId::general(),
    target=@core.Workspace(workspace_id="ws-1"),
    prompt=@core.PromptText(prompt),
  )
  let model_opt = match model {
    Some(m) => Some(@core.ModelName(m))
    None => None
  }
  @core.TurnRequest(
    turn_id=@core.TurnId("turn-1"),
    context=ctx,
    mutation_policy=policy,
    working_dir=@core.WorkingDir(working_dir),
    model=model_opt,
    external_handle=handle,
    worktree_binding~,
  )
}

///|
test "Codex build_args orders flags before resume and enforces worktree binding" {
  let init_req = make_codex_request("-check docs", IsolatedWorktree)
  let init_args = @codex.build_args(init_req).iter().collect()
  let handle = @core.ExternalSessionHandle("thread-42")
  let resume_req = make_codex_request(
    "follow up",
    ReadOnly,
    handle=Some(handle),
    model=Some("gpt-5.3-codex"),
  )
  let resume_args = @codex.build_args(
      resume_req,
      output_schema_path=Some(@core.WorkingDir("/tmp/schema.json")),
    )
    .iter()
    .collect()
  let binding = @core.WorktreeBinding(
    checkout_root="/tmp/wt-42",
    base_workspace="/repo",
  )
  let wt_resume_ok = make_codex_request(
    "continue worktree",
    IsolatedWorktree,
    handle=Some(handle),
    worktree_binding=Some(binding),
  )
  let wt_args = @codex.build_args(wt_resume_ok).iter().collect()
  let wt_resume_bad = make_codex_request(
    "missing binding",
    IsolatedWorktree,
    handle=Some(handle),
  )
  let refused = try {
    let _ = @codex.build_args(wt_resume_bad)
    false
  } catch {
    @codex.WorktreeBindingUnavailable => true
  }
  @expect.expect_all(s => {
    s
    .expect(init_args)
    .to_equal([
      "exec", "-s", "workspace-write", "-C", "/repo", "--skip-git-repo-check", "--ignore-rules",
      "--json", "--worktree", "--", "-check docs",
    ])
    s
    .expect(resume_args)
    .to_equal([
      "exec", "-s", "read-only", "-C", "/repo", "--skip-git-repo-check", "--ignore-rules",
      "--json", "-m", "gpt-5.3-codex", "--output-schema", "/tmp/schema.json", "resume",
      "thread-42", "--", "follow up",
    ])
    s.expect(wt_args.contains("--worktree")).to_be_false()
    s
    .expect(wt_args)
    .to_equal([
      "exec", "-s", "workspace-write", "-C", "/tmp/wt-42", "--skip-git-repo-check",
      "--ignore-rules", "--json", "resume", "thread-42", "--", "continue worktree",
    ])
    s.expect(refused).to_be_true()
  })
}

///|
test "Codex classifier tolerates retryable error before turn.completed and caps cached tokens" {
  let clf = @codex.CodexStreamClassifier(
    base_workspace=Some(@core.WorkingDir("/repo")),
  )
  let lines : Array[String] = [
    "{\"type\":\"thread.started\",\"thread_id\":\"th-1\",\"worktree_path\":\"/tmp/wt-1\"}",
    "{\"type\":\"turn.started\"}", "{\"type\":\"unknown.future.event\",\"payload\":true}",
    "{\"type\":\"error\",\"message\":\"Reconnecting... 1/5\"}", "{\"type\":\"item.started\",\"item\":{\"id\":\"cmd_1\",\"type\":\"command_execution\",\"command\":\"ls\",\"status\":\"in_progress\"}}",
    "{\"type\":\"item.completed\",\"item\":{\"id\":\"cmd_1\",\"type\":\"command_execution\",\"command\":\"ls\",\"status\":\"completed\",\"aggregated_output\":\"README.md\"}}",
    "{\"type\":\"item.updated\",\"item\":{\"id\":\"msg_1\",\"type\":\"agent_message\",\"text\":\"Part 1\"}}",
    "{\"type\":\"item.completed\",\"item\":{\"id\":\"msg_1\",\"type\":\"agent_message\",\"text\":\"Part 1 and Part 2\"}}",
    "{\"type\":\"turn.completed\",\"usage\":{\"input_tokens\":100,\"cached_input_tokens\":140,\"output_tokens\":25}}",
  ]
  let emitted_text = StringBuilder()
  let notices : Array[String] = []
  let tool_statuses : Array[@core.ToolActivityStatus] = []
  let mut saw_worktree = false
  for line in lines {
    for item in clf.feed_line(line) {
      match item {
        TextDelta(t) => emitted_text.write_string(t)
        DiagnosticNotice(m) => notices.push(m)
        ToolActivity(status~, ..) => tool_statuses.push(status)
        WorktreeObserved(_) => saw_worktree = true
        _ => ()
      }
    }
  }
  let outcome = clf.finish(exit_code=0)
  let expected_handle = @core.ExternalSessionHandle("th-1")
  let expected_binding = @core.WorktreeBinding(
    checkout_root="/tmp/wt-1",
    base_workspace="/repo",
  )
  guard outcome.usage() is Some(u) else { fail("expected Codex usage") }
  @expect.expect_all(s => {
    s.expect(emitted_text.to_string()).to_equal("Part 1 and Part 2")
    s.expect(notices.length()).to_equal(2)
    s.expect(tool_statuses).to_equal([@core.InProgress, @core.Completed])
    s.expect(saw_worktree).to_be_true()
    s.expect(outcome.status()).to_equal(@core.Completed)
    s.expect(outcome.answer()).to_equal("Part 1 and Part 2")
    s.expect(outcome.external_handle()).to_equal(Some(expected_handle))
    s.expect(outcome.worktree_binding()).to_equal(Some(expected_binding))
    s.expect(u.scope()).to_equal(@core.CumulativeSessionSnapshot)
    s.expect(u.input_tokens()).to_equal(100L)
    s.expect(u.cached_input_tokens()).to_equal(100L)
    s.expect(u.output_tokens()).to_equal(25L)
  })
}

///|
test "Codex classifier fails once on error followed by EOF/non-zero exit and supports two-turn cumulative usage" {
  let clf_err = @codex.CodexStreamClassifier()
  let _ = clf_err.feed_line(
    "{\"type\":\"thread.started\",\"thread_id\":\"th-err\"}",
  )
  let notices = clf_err.feed_line(
    "{\"type\":\"error\",\"message\":\"rate limit exhausted\"}",
  )
  let err_outcome = clf_err.finish(exit_code=1)
  let clf1 = @codex.CodexStreamClassifier()
  let _ = clf1.feed_line(
    "{\"type\":\"turn.completed\",\"usage\":{\"input_tokens\":100,\"cached_input_tokens\":20,\"output_tokens\":10}}",
  )
  let o1 = clf1.finish(exit_code=0)
  let clf2 = @codex.CodexStreamClassifier()
  let _ = clf2.feed_line(
    "{\"type\":\"turn.completed\",\"usage\":{\"input_tokens\":300,\"cached_input_tokens\":80,\"output_tokens\":40}}",
  )
  let o2 = clf2.finish(exit_code=0)
  guard o1.usage() is Some(u1) && o2.usage() is Some(u2) else {
    fail("expected two-turn usages")
  }
  let (d1, b1, r1) = u1.normalize_against_baseline(None)
  let (d2, b2, r2) = u2.normalize_against_baseline(b1)
  @expect.expect_all(s => {
    s.expect(notices.length()).to_equal(1)
    s
    .expect(err_outcome.status())
    .to_equal(@core.Failed("rate limit exhausted"))
    s.expect(r1).to_be_false()
    s.expect(r2).to_be_false()
    s.expect(d1.input_tokens()).to_equal(100L)
    s.expect(d2.input_tokens()).to_equal(200L)
    s.expect(d2.cached_input_tokens()).to_equal(60L)
    s.expect(d2.output_tokens()).to_equal(30L)
    s.expect(b2 is Some(_)).to_be_true()
  })
}

///|
test "Codex build_args places --ignore-user-config --disable apps before resume and supports stdin (-)" {
  let req = @core.TurnRequest(
    turn_id=@core.TurnId("turn-2"),
    context=@core.ContextPacket(
      action_id=@core.ActionId::general(),
      target=@core.Workspace(workspace_id="ws-1"),
      prompt=@core.PromptText("bridge round 2"),
      system_context="Mission Control | general | Read-only\nWorkspace: 世界",
    ),
    mutation_policy=ReadOnly,
    working_dir=@core.WorkingDir("/repo"),
    external_handle=Some(@core.ExternalSessionHandle("th-99")),
    stdin_prompt=true,
    isolate_ambient_mcp=true,
  )
  let args = @codex.build_args(req).iter().collect()
  let idx_of = (needle : String) => {
    for i = 0; i < args.length(); i = i + 1 {
      if args[i] == needle {
        return i
      }
    }
    -1
  }
  let ignore_idx = idx_of("--ignore-user-config")
  let disable_idx = idx_of("--disable")
  let resume_idx = idx_of("resume")
  assert_true(ignore_idx > 0 && ignore_idx < resume_idx)
  assert_true(disable_idx > 0 && disable_idx < resume_idx)
  assert_eq(args[disable_idx + 1], "apps")
  assert_eq(args[args.length() - 1], "-")
  assert_false(args.contains("--"))
  assert_eq(
    @codex.format_codex_prompt(req),
    "Mission Control | general | Read-only\nWorkspace: 世界\n\nbridge round 2",
  )

  // Recorded real-CLI fixture: Codex root-object bridge envelope structured output.
  let clf = @codex.CodexStreamClassifier(expect_structured_output=true)
  let _ = clf.feed_line(
    "{\"type\":\"thread.started\",\"thread_id\":\"th-bridge-1\"}",
  )
  let _ = clf.feed_line(
    "{\"type\":\"item.completed\",\"item\":{\"id\":\"m1\",\"type\":\"agent_message\",\"text\":\"{\\\"kind\\\":\\\"final\\\",\\\"calls\\\":[],\\\"final_answer\\\":\\\"Done\\\",\\\"final_structured_json\\\":null}\"}}",
  )
  let _ = clf.feed_line(
    "{\"type\":\"turn.completed\",\"usage\":{\"input_tokens\":80,\"cached_input_tokens\":10,\"output_tokens\":15}}",
  )
  let outcome = clf.finish(exit_code=0)
  assert_eq(outcome.status(), @core.Completed)
  assert_true(outcome.structured_output() is Some(_))
}
