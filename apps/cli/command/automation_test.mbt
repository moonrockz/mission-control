///|
async test "trigger reads, approvals and control replies use the shared commands" {
  let project = lr_cli_project()
  let run = @app.LiveRunId("review")
  let rule = @app.TriggerKey("flow/budget")
  let revision = @app.WorkflowDigest("sha256:" + "1".repeat(64))
  let id = @app.ActionItemId("trigger-2-0")
  let digest = @app.RevisionId("2".repeat(64))
  let at = @app.UnixMillis(20000L)
  let receipt : @app.TriggerReceipt = { reference: digest, at, }
  let launcher = live_run_launcher([project], replies={
    "control_trigger": ToJson::to_json(receipt),
  })
  let draft : @app.TriggerDraft = {
    workspace: {
      project: project.id,
      workspace: @app.WorkspaceId("urn:mc:ws:main-89abcdef"),
    },
    workflow: @app.WireWorkflowName("flow"),
    file: ".mission-control/workflows/flow.yaml",
    policy_root: false,
    create: true,
    definition: "quality",
  }
  let diff : @app.TriggerDiff = {
    draft,
    rule,
    previous: "",
    effective: draft.definition,
    revision,
    line: 4,
    removed: "",
    inserted: draft.definition,
    permitted: true,
    issued: at,
    review: digest,
  }
  let input : @app.TriggerSave = {
    draft,
    issued: at,
    review: digest,
    mutation: digest,
  }
  launcher.replies["preview_trigger_edit"] = ToJson::to_json(diff)
  launcher.replies["save_trigger_edit"] = ToJson::to_json(receipt)
  let flags = ["--draft", ToJson::to_json(draft).stringify(), "--format=jsonl"]
  let edit = @command.execute(["trigger", "preview", ..flags], launcher.host())
  assert_eq(edit.exit.to_int(), 0)
  assert_eq(
    launcher.calls.last(),
    Some(("preview_trigger_edit", ToJson::to_json(draft))),
  )
  assert_eq(records(edit)[0], TriggerEdit(diff))
  let saved = @command.execute(
    [
      "trigger",
      "save",
      ..flags,
      "--issued",
      "20000",
      "--review",
      digest.to_string(),
      "--mutation",
      digest.to_string(),
    ],
    launcher.host(),
  )
  assert_eq(saved.exit.to_int(), 0)
  assert_eq(
    launcher.calls.last(),
    Some(("save_trigger_edit", ToJson::to_json(input))),
  )
  assert_eq(records(saved)[0], TriggerReceipt(receipt))
  let cases : Array[(Array[String], @app.TriggerQuery, @app.TriggerDetail)] = [
    (
      ["trigger", "list"],
      List,
      Definition({
        overview: None,
        workflow: @app.WireWorkflowName("flow"),
        paused: false,
        definition: None,
      }),
    ),
    (
      ["trigger", "show", rule.text],
      Show(rule),
      Definition({
        overview: None,
        workflow: @app.WireWorkflowName("flow"),
        paused: false,
        definition: Some("quality"),
      }),
    ),
    (
      ["trigger", "history", "--rule", rule.text],
      History(Some(rule)),
      Activity({
        audit: None,
        request: id,
        at,
        status: "passed",
        reason: None,
        answer: None,
      }),
    ),
    (
      ["approval", "list"],
      Approvals,
      Approval({
        request: id,
        review: digest,
        expires: at,
        worker: digest,
        destination: digest,
        operation: rule,
      }),
    ),
    (
      ["action", "list"],
      Actions,
      Action({ request: id, question: true, text: "Review the report?", }),
    ),
    (
      ["action", "show", id.to_string()],
      Action(id),
      Action({ request: id, question: false, text: "Review the report", }),
    ),
  ]
  for example in cases {
    let entry : @app.TriggerEntry = {
      project: project.id,
      run,
      rule,
      revision,
      detail: example.2,
    }
    launcher.replies["read_triggers"] = ToJson::to_json(@app.TriggerReport::{
      entries: [entry],
    })
    let argv = [..example.0, "--run", run.to_string()]
    let plain = @command.execute(argv, launcher.host())
    assert_eq(plain.exit.to_int(), 0)
    assert_true(stdout(plain).join("\n").contains(rule.text))
    let out = @command.execute([..argv, "--format=jsonl"], launcher.host())
    assert_eq(out.exit.to_int(), 0)
    assert_eq(records(out), [TriggerEntry(entry)])
    let expected : @app.TriggerRead = {
      project: project.id,
      run: Some(run),
      query: example.1,
    }
    assert_eq(
      launcher.calls.last(),
      Some(("read_triggers", ToJson::to_json(expected))),
    )
  }
  let preview : @app.TriggerEvaluation = {
    matches: true,
    conditions: "match",
    operation: rule,
    policy: "approval_required",
    rights: [rule],
    missing: [],
    paused: false,
    request: None,
  }
  let sample : @app.TriggerSample = {
    stage: @app.WireStageId("review"),
    step: None,
    health: None,
    event: Health(OnPlan, OffPlan),
  }
  let selection : @app.TriggerSelection = {
    project: project.id,
    run,
    rule,
    revision,
  }
  let dry : @app.TriggerSimulation = { selection, sample: Some(sample), }
  let args = [
    "trigger",
    "evaluate",
    rule.text,
    "--run",
    run.to_string(),
    "--revision",
    revision.to_string(),
    "--format=jsonl",
  ]
  let example = ["--sample", ToJson::to_json(sample).stringify()]
  launcher.replies["simulate_trigger"] = ToJson::to_json(preview)
  launcher.replies["evaluate_trigger"] = ToJson::to_json(@app.TriggerEvaluation::{
    ..preview,
    request: Some(id),
  })
  let result = @command.execute(
    [..args, "--dry-run", ..example],
    launcher.host(),
  )
  assert_eq(result.exit.to_int(), 0)
  assert_eq(
    launcher.calls.last(),
    Some(("simulate_trigger", ToJson::to_json(dry))),
  )
  assert_true(
    records(result)[0]
    is TriggerEntry({ detail: Evaluation({ request: None, .. }), .. }),
  )
  let prior = launcher.calls.length()
  assert_eq(
    @command.execute([..args, ..example], launcher.host()).exit.to_int(),
    2,
  )
  assert_eq(launcher.calls.length(), prior)
  let live = @command.execute(args, launcher.host())
  assert_eq(stderr(live).join("\n"), "")
  assert_eq(live.exit.to_int(), 0)
  assert_eq(
    launcher.calls.last(),
    Some(("evaluate_trigger", ToJson::to_json(selection))),
  )
  assert_true(
    records(live)[0]
    is TriggerEntry({ detail: Evaluation({ request: Some(_), .. }), .. }),
  )
  let adoption : @app.TriggerAdoption = {
    previous: "unbound",
    definition: "rule",
    obsolete: [id],
    in_flight: [],
    permitted: true,
    issued: at,
    review: digest,
  }
  launcher.replies["preview_adoption"] = ToJson::to_json(adoption)
  let review = @command.execute(
    ["trigger", "preview", ..args[2:]],
    launcher.host(),
  )
  assert_eq(review.exit.to_int(), 0)
  assert_eq(
    launcher.calls.last(),
    Some(("preview_adoption", ToJson::to_json(selection))),
  )
  guard records(review)[0] is TriggerEntry({ detail: Adoption(report), .. }) else {
    fail("missing adoption report")
  }
  assert_eq(report, adoption)
  let controls : Array[(Array[String], @app.TriggerControl)] = [
    (
      [
        "action",
        "respond",
        "--request",
        id.to_string(),
        "--answer",
        "Split the change",
      ],
      Respond(id, @app.TriggerAnswer("Split the change")),
    ),
    (
      ["trigger", "adopt", "--issued", "20000", "--review", digest.to_string()],
      Adopt(digest, at),
    ),
    (["trigger", "pause"], Pause),
    (["trigger", "resume"], Resume),
    (["trigger", "grant", "--expires", "20000"], Grant(at)),
    (["trigger", "revoke", "--grant", digest.to_string()], Revoke(digest)),
    (
      [
        "approval",
        "approve",
        "--request",
        id.to_string(),
        "--review",
        digest.to_string(),
      ],
      Approve(id, digest),
    ),
    (
      [
        "approval",
        "reject",
        "--request",
        id.to_string(),
        "--review",
        digest.to_string(),
      ],
      Reject(id, digest),
    ),
  ]
  for example in controls {
    let argv = [
      ..example.0,
      rule.text,
      "--run",
      run.to_string(),
      "--mutation",
      digest.to_string(),
      "--revision",
      revision.to_string(),
      "--format=jsonl",
    ]
    let out = @command.execute(argv, launcher.host())
    assert_eq(out.exit.to_int(), 0)
    assert_eq(records(out), [TriggerReceipt(receipt)])
    let expected : @app.TriggerMutation = {
      project: project.id,
      run,
      rule,
      revision,
      mutation: digest,
      control: example.1,
    }
    assert_eq(
      launcher.calls.last(),
      Some(("control_trigger", ToJson::to_json(expected))),
    )
  }
}

///|
async test "invalid options never write and a server without triggers fails clearly" {
  let host = live_run_launcher([lr_cli_project()], refusals={
    "read_triggers": "Trigger access is unavailable on this server.",
  })
  let bad : Array[Array[String]] = [
    ["trigger", "resume", "budget"],
    ["trigger", "show", "bad key"],
    ["trigger", "list", "--run", "a", "--run", "b"],
    ["trigger", "history", "--grant", "anything"],
    ["approval", "approve", "budget", "--run", "a", "--revision", "old"],
  ]
  for argv in bad {
    let out = @command.execute(argv, host.host())
    assert_eq(out.exit.to_int(), 2)
  }
  assert_true(host.calls.is_empty())
  let unavailable = @command.execute(["trigger", "list"], host.host())
  assert_eq(unavailable.exit.to_int(), 1)
  assert_true(stderr(unavailable).join("\n").contains("unavailable"))
  for
    code in [
      "trigger.stale_review", "trigger.mutation_conflict", "trigger.ambiguous_layout",
    ] {
    let refused = live_run_launcher([lr_cli_project()], refusals={
      "preview_adoption": "[" + code + "] Review the selection.",
    })
    let args = [
      "trigger",
      "preview",
      "budget",
      "--run",
      "review",
      "--revision",
      "sha256:" + "a".repeat(64),
    ]
    let text = @command.execute(args, refused.host())
    assert_eq(text.exit.to_int(), 1)
    assert_true(stderr(text).join("\n").contains(code))
    let json = @command.execute([..args, "--format=jsonl"], refused.host())
    assert_eq(json.exit.to_int(), 1)
    guard records(json)[0] is Error(error) else { fail("missing refusal") }
    assert_true(error.message.contains(code))
  }
}
