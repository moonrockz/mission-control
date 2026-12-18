// Server tests for the read-only `repair-records` agent action and validated
// repair suggestions (`repair-ledger-records`, Tasks 5.1 & 5.2, AGT-1).

///|
async test "repair-records refuses clean projects and write policies, respects pre-send redaction, filters suggestions, gates before repair, and records provenance" {
  with_bridge_place(async fn(place) {
    let bin_dir = bridge_provider_folder(place.make("bin"))
    let user_dir = place.make("user-cfg")
    write_trusted_mcp_mode_config(user_dir, "off")
    let ws_dir = place.make("workspace")
    @fs.mkdir("\{ws_dir}/kb/plans", recursive=true, allow_exist=true)
    @fs.write_file(
      "\{ws_dir}/kb/index.md",
      @utf8.encode(
        "---\nokf_version: \"0.3\"\ntitle: Northwind\n---\n\n# Northwind\n",
      ),
      create_mode=CreateOrTruncate,
    )
    @fs.write_file(
      "\{ws_dir}/kb/plans/intake.md",
      @utf8.encode(
        "---\ntype: Milestone\ntitle: Traceable intake\nid: traceable-intake\nowner: Risk\ntarget: 2029-01\n---\n\n## Conditions\n\n- Every item has a link.\n",
      ),
      create_mode=CreateOrTruncate,
    )
    @fs.write_file(
      "\{ws_dir}/mission-control.toml",
      @utf8.encode(
        "[work]\ngithub_assignments = false\njira_fixture = \"jira.json\"\n",
      ),
      create_mode=CreateOrTruncate,
    )
    @fs.write_file(
      "\{ws_dir}/jira.json",
      @utf8.encode(
        "[{\"id\":\"bead-153\",\"title\":\"Issue 153\",\"unassigned_visible\":true}]",
      ),
      create_mode=CreateOrTruncate,
    )
    let runner_calls : Ref[Int32] = Ref(0)
    let seen_prompts : Array[String] = []
    let seen_contexts : Array[String] = []
    let fake_runner = async fn(
      req : @agents_core.TurnRequest,
      _emit : (@agents_core.AgentStreamItem) -> Unit,
      _wait_cancel : async () -> Unit,
    ) -> @agents_core.TurnOutcome {
      @async.pause()
      runner_calls.val += 1
      seen_prompts.push(req.context().prompt().as_string())
      seen_contexts.push(req.context().system_context())
      let answer =
        #|Record 2 looks like a link from issue 153 to traceable-intake. If record 2 was a milestone result, record it in the milestone form.
        #|
        #|```repair-suggestions
        #|[
        #|  {"action":"add_link","from":"work:bead-153","to":"milestone:traceable-intake","relation":"contributes-to","damaged_record":"Links, record 2","reason":"Surrounding records link to traceable-intake."},
        #|  {"action":"add_link","from":"work:invented-999","to":"milestone:traceable-intake","relation":"contributes-to","damaged_record":"Links, record 2","reason":"Invented item."},
        #|  {"action":"record_outcome","milestone":"milestone:traceable-intake","status":"Achieved","damaged_record":"Links, record 2","reason":"Milestone results must be rejected."}
        #|]
        #|```
      @agents_core.TurnOutcome(status=Completed, answer~)
    }

    @async.with_task_group(async fn(group) {
      let path_sep = match test_platform() {
        Windows => ";"
        Linux | MacOs => ":"
      }
      let env_vars : ReadOnlyArray[(String, String)] = [
        ("PATH", "\{bin_dir}\{path_sep}/usr/bin\{path_sep}/bin"),
        ("HOME", place.folder),
      ]
      let place_agent = {
        ..place,
        machine: {
          ..place.machine,
          machine: RealMachine::RealMachine(group) as &Machine,
          host_env: {
            platform: test_platform(),
            system_config_dir: None,
            user_config_dir: Some(@core.FolderPath(user_dir, test_platform())),
            env_vars,
          },
          test_provider_runner: Some(fake_runner),
        },
      }
      let opts = place_agent.options()
      place_agent.serve(opts, (running, _) => {
        let project = running.call(@app.add_project, {
            path: ws_dir,
            title: None,
            caption: None,
          }).project.id
        guard running.call(@app.list_workspaces, project) is Populated(set) else {
          fail("expected workspace")
        }
        let workspace : @app.WorkspaceRef = {
          project,
          workspace: set.default_id(),
        }
        let workspace_id = workspace.workspace.to_string()
        let resource_id = "ledger-repair:\{project.to_string()}"

        // 1. Clean project (no damage, no markers, no set-aside discoveries):
        //    both prompt preparation and session start are refused; agent never runs.
        let clean_prep = running.call(@app.prepare_repair_records_prompt, {
          project,
          workspace: Some(workspace),
        })
        assert_true(clean_prep is Refused(_))

        let clean_start_err = try {
          ignore(
            running.call(@app.start_agent_session, {
              view_context: None,
              provider_id: Some("claude"),
              workspace_id,
              prompt: "Help me inspect records",
              mutation_policy: Some(ReadOnly),
              model: None,
              action: Some("repair-records"),
              target: Some(ResourceTarget(workspace_id~, resource_id~)),
              effort: None,
              client_request_id: None,
            }),
          )
          "started"
        } catch {
          ServerCallError::Refused(reason) => reason
          err => fail(@debug.to_string(err))
        }
        assert_true(
          clean_start_err.contains("no damaged record"),
          msg=clean_start_err,
        )
        assert_eq(runner_calls.val, 0)

        // 2. Add two links, then damage line 2 with a private machine path inside.
        let prod = @app.WireProducerRef("human:alex@example.com")
        for n in [1, 2] {
          let added = running.call(@app.add_ledger_link, {
            project,
            link_id: @app.WireLinkId("l-\{n}"),
            from_ref: WorkItem(
              project~,
              work_item_id=@app.WireWorkItemKey("bead-15\{n}"),
            ),
            to_ref: Milestone(
              project~,
              milestone_id=@app.WireMilestoneId("traceable-intake"),
            ),
            relation: ContributesTo,
            producer: prod,
            source: @app.WireSourceAuthorityId("mission-control"),
            source_revision: @app.WireSourceRevision("local"),
            effective_at: None,
            rationale: @app.WireRationale("Link \{n}"),
          })
          assert_true(added is Ready(..))
        }
        // Locate g_links stream file and truncate line 2 with a local machine path.
        let streams_dir = "\{opts.folder.path()}/workflow-ledger/projects"
        let project_dirs = @fs.readdir(streams_dir)
        assert_eq(project_dirs.length(), 1)
        let proj_streams = "\{streams_dir}/\{project_dirs[0]}/streams"
        let stream_files = @fs.readdir(proj_streams)
        let mut links_path = ""
        for name in stream_files {
          if name.has_prefix("g_links") {
            links_path = "\{proj_streams}/\{name}"
          }
        }
        assert_false(links_path.is_empty())
        let orig_lines = @fs.read_file(links_path)
          .text()
          .split("\n")
          .map(s => s.to_owned())
          .filter(s => !s.is_empty())
          .collect()
        assert_eq(orig_lines.length(), 2)
        let secret_path = "C:/Users/private-machine/secret.txt"
        let damaged_line = "{\"v\":1,\"global_position\":2,\"stream_id\":\"g_links\",\"note\":\"\{secret_path}\",\"work\":\"bead-153\""
        @fs.write_file(
          links_path,
          @utf8.encode("\{orig_lines[0]}\n\{damaged_line}\n"),
          create_mode=CreateOrTruncate,
        )

        // 3. Write policy is refused and starts no agent.
        let write_err = try {
          ignore(
            running.call(@app.start_agent_session, {
              view_context: None,
              provider_id: Some("claude"),
              workspace_id,
              prompt: "Help me",
              mutation_policy: Some(WorkspaceWrite),
              model: None,
              action: Some("repair-records"),
              target: Some(ResourceTarget(workspace_id~, resource_id~)),
              effort: None,
              client_request_id: None,
            }),
          )
          "started"
        } catch {
          ServerCallError::Refused(reason) => reason
          err => fail(@debug.to_string(err))
        }
        assert_true(write_err.contains("read-only"), msg=write_err)
        assert_eq(runner_calls.val, 0)

        // 4. `prepare_repair_records_prompt` shows the damaged text (including
        //    the local path), surrounding record 1, and known work BEFORE Send,
        //    without starting any agent.
        guard running.call(@app.prepare_repair_records_prompt, {
            project,
            workspace: Some(workspace),
          })
          is Ready(draft~) else {
          fail("expected Ready prompt draft")
        }
        assert_true(draft.ledger_damaged)
        assert_true(draft.prompt.contains(secret_path))
        assert_true(draft.prompt.contains("record 1"))
        assert_true(draft.prompt.contains("work:bead-153"))
        assert_true(draft.prompt.contains("milestone:traceable-intake"))
        assert_eq(runner_calls.val, 0)

        // 5. User redacts the machine path from the composer prompt before Send.
        //    Verify neither the prompt nor system_context leaks the redacted path!
        let redacted_prompt = draft.prompt.replace_all(
          old=secret_path,
          new="[redacted]",
        )
        let started = running.call(@app.start_agent_session, {
          view_context: None,
          provider_id: Some("claude"),
          workspace_id,
          prompt: redacted_prompt,
          mutation_policy: Some(ReadOnly),
          model: None,
          action: Some("repair-records"),
          target: Some(ResourceTarget(workspace_id~, resource_id~)),
          effort: None,
          client_request_id: None,
        })
        let detail = wait_for_agent_session_settled(running, started.session_id)
        assert_eq(runner_calls.val, 1)
        assert_false(seen_prompts[0].contains(secret_path))
        assert_false(seen_contexts[0].contains(secret_path))
        assert_true(seen_prompts[0].contains("[redacted]"))

        // 6. Verify suggestions were filtered: valid link kept; invented ref
        //    and milestone result removed (`removed == 2`); flagged damaged.
        guard detail.turns[0].structured_output is Some(out_json) else {
          fail("expected structured_output")
        }
        let parsed : @app.RepairRecordsSuggestions = @json.from_json(out_json)
        assert_true(parsed.ledger_damaged)
        assert_eq(parsed.removed, 2)
        assert_false(parsed.unreadable)
        guard parsed.suggestions is [_] else {
          fail("expected 1 valid suggestion")
        }
        let turn_id = detail.turns[0].turn_id

        // 7. Accepting a suggestion while ledger is still damaged is REFUSED!
        let before_repair_apply = running.call(@app.apply_repair_suggestion, {
          project,
          workspace: Some(workspace),
          session_id: started.session_id,
          turn_id,
          suggestion_index: 0,
        })
        guard before_repair_apply is Refused(reason=dmg_reason) else {
          fail("expected refusal while ledger is damaged")
        }
        assert_true(
          dmg_reason.contains("Confirm the repair first"),
          msg=dmg_reason,
        )

        // Fabricated session id and out-of-range index are also refused.
        guard running.call(@app.apply_repair_suggestion, {
            project,
            workspace: Some(workspace),
            session_id: "sess-fabricated",
            turn_id,
            suggestion_index: 0,
          })
          is Refused(..) else {
          fail("expected fabricated session to be refused")
        }
        guard running.call(@app.apply_repair_suggestion, {
            project,
            workspace: Some(workspace),
            session_id: started.session_id,
            turn_id,
            suggestion_index: 9,
          })
          is Refused(..) else {
          fail("expected out-of-range suggestion index to be refused")
        }

        // 8. Preview and confirm the repair (sets aside record 2).
        guard running.call(@app.preview_ledger_repair, {
            project,
            workspace: Some(workspace),
            choices: [],
            producer: None,
            default_reason: None,
          })
          is Ready(preview~) else {
          fail("expected repair preview")
        }
        guard running.call(@app.confirm_ledger_repair, {
            project,
            workspace: Some(workspace),
            choices: [],
            expected_digest: preview.preview_digest,
            producer: None,
            default_reason: None,
          })
          is Repaired(..) else {
          fail("expected repair confirmation")
        }

        // 9. After repair, `prepare_repair_records_prompt` STILL works from the
        //    set-aside marker + saved before copy!
        guard running.call(@app.prepare_repair_records_prompt, {
            project,
            workspace: Some(workspace),
          })
          is Ready(draft=after_draft) else {
          fail("expected Ready prompt after set-aside repair")
        }
        assert_false(after_draft.ledger_damaged)
        assert_true(after_draft.prompt.contains("set aside"))

        // 10. Accepting the link now succeeds, appends at the end of `g_links`,
        //     with user producer, current timestamp, and rationale naming BOTH
        //     the damaged record and the agent!
        let applied = running.call(@app.apply_repair_suggestion, {
          project,
          workspace: Some(workspace),
          session_id: started.session_id,
          turn_id,
          suggestion_index: 0,
        })
        guard applied is Applied(summary~) else {
          fail(
            "expected Applied after repair, got \{@debug.to_string(applied)}",
          )
        }
        assert_true(summary.contains("Added link"), msg=summary)

        // Replaying the same suggestion is refused.
        guard running.call(@app.apply_repair_suggestion, {
            project,
            workspace: Some(workspace),
            session_id: started.session_id,
            turn_id,
            suggestion_index: 0,
          })
          is Refused(reason=replay_reason) else {
          fail("expected replay to be refused")
        }
        assert_true(replay_reason.contains("already added"), msg=replay_reason)

        guard running.call(@app.show_ledger_links, { project, effort_id: None, })
          is Ready(view~) else {
          fail("expected readable links after applying suggestion")
        }
        // Sequence 1: l-1, Sequence 2: Set-aside marker, Sequence 3: new link!
        assert_eq(view.freshness.local_sequence, 3L)
        let new_link = view.links
          .iter()
          .find_first(l => l.link_id.to_string().has_prefix("repair-"))
        guard new_link is Some(link) else {
          fail("expected newly appended repair-* link")
        }
        assert_true(
          link.provenance.rationale.to_string().contains("Links, record 2"),
          msg=link.provenance.rationale.to_string(),
        )
        assert_true(
          link.provenance.rationale.to_string().contains(parsed.agent_name),
          msg=link.provenance.rationale.to_string(),
        )
      })
    })
  })
}
