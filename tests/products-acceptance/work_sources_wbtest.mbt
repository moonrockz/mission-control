// Server-level acceptance tests for Wave 5 Task 3.1:
// - `list_workspace_work` RPC reads workspace-confined Jira fixture from `mission-control.toml`
// - `save_workspace_workflow` writes `.mission-control/workflow.toml` and leaves
//   `[work]` and `[policy.baseline]` in `mission-control.toml` untouched (Finding #5 closure).

///|
async test "list_workspace_work reads workspace Jira fixture and save_workspace_workflow preserves [work] in mission-control.toml" {
  with_workspace(ws => {
    let config_text =
      #|[policy.baseline]
      #|scheme = "demo-v1"
      #|minimum_assurance = "independent-review"
      #|
      #|[[policy.activities]]
      #|activity = "implement"
      #|minimum_assurance = "independent-human-approval"
      #|mandatory_conditions = ["security-review"]
      #|rationale = "Implementation work requires human approval and security review."
      #|
      #|[work]
      #|github_assignments = false
      #|jira_fixture = "fixtures/jira.json"
      #|actor = "ada"
      #|
    write_text(ws.root, "mission-control.toml", config_text)
    write_text(
      ws.root,
      "fixtures/jira.json",
      (
        #|{
        #|  "items": [
        #|    {
        #|      "id": "DEMO-42",
        #|      "title": "Wire connected work cards",
        #|      "summary": "Show assigned work on Today with capability links.",
        #|      "kind": "task",
        #|      "status": "in_progress",
        #|      "url": "https://jira.example.test/browse/DEMO-42",
        #|      "assignee": "ada",
        #|      "activity": "implement",
        #|      "revision": "rev-42",
        #|      "updated_at": "2026-12-12T15:00:00Z",
        #|      "product_path": "kb/demo/product.md",
        #|      "capability_path": "kb/demo/capabilities/work.md",
        #|      "linked_documents": ["kb/demo/prd.md"]
        #|    },
        #|    {
        #|      "id": "DEMO-99",
        #|      "title": "Someone else's task",
        #|      "assignee": "bob"
        #|    }
        #|  ]
        #|}
        #|
      ),
    )

    let (server, ws_ref) = ensure_registered(ws)

    // 1. Call `list_workspace_work` RPC before workflow save.
    let report = server.call(@app.list_workspace_work, ws_ref)
    assert_true(report.configured)
    assert_eq(report.actor, ConfiguredActor(actor="ada"))
    assert_eq(report.items.length(), 1)
    assert_eq(report.items[0].id, "DEMO-42")
    assert_eq(report.items[0].title, "Wire connected work cards")
    assert_eq(report.items[0].linked_documents, ["kb/demo/prd.md"])
    assert_false(report.items[0].read_only)
    // Configured `[[policy.activities]]` for `activity = "implement"` elevates
    // the work item's effective assurance floor above `[policy.baseline]`.
    guard report.items[0].policy is Some(work_pol) else {
      fail("expected work item policy summary from [[policy.activities]]")
    }
    assert_eq(work_pol.effective_minimum, IndependentHumanApproval)
    assert_true(work_pol.obligations.contains(Require("security-review")))

    // 2. Save workflow settings via `save_workspace_workflow` RPC.
    let _ = server.call(@app.save_workspace_workflow, {
      workspace: ws_ref,
      preset: "openspec-sdlc-v1",
      min_scorecard: 85,
      require_security_gate: true,
    })

    // 3. Verify `mission-control.toml` is completely unchanged and `list_workspace_work`
    //    still returns the exact same Jira fixture items!
    let mc_path = ws.root.join_tree(@app.TreePath("mission-control.toml"))
    let after_text = @fs.read_file(mc_path.to_string()).text()
    assert_eq(after_text, config_text)

    let report_after = server.call(@app.list_workspace_work, ws_ref)
    assert_eq(report_after, report)
  })
}
