// The agent action `link-work` with a scripted provider and a real server
// (`add-planning-concepts`, task 4.3).

///|
/// A `claude` that writes its arguments to `args.txt` and answers with the file
/// `reply.json`.
fn fake_claude_reply_script(folder : String) -> String {
  (
    #|#!/bin/sh
    #|if [ "$1" = "--version" ]; then echo "claude 2.1.339-test"; exit 0; fi
    #|if [ "$1" = "--help" ]; then
    #|  echo "Usage: claude --restricted --strict-mcp-config --disable-slash-commands --tools --output-format --include-partial-messages --worktree --permission-mode"
    #|  exit 0
    #|fi
    #|printf '%s\n' "$@" > "FOLDER/args.txt"
    #|echo '{"type":"system","subtype":"init","session_id":"ext-link-1","cwd":"'"$(pwd)"'"}'
    #|cat "FOLDER/reply.json"
    #|
  ).replace_all(old="FOLDER", new=folder)
}

///|
async fn write_reply(folder : String, answer : String) -> Unit {
  let reply = Json::object({
    "type": Json::string("result"),
    "subtype": Json::string("success"),
    "is_error": Json::boolean(false),
    "session_id": Json::string("ext-link-1"),
    "result": Json::string(answer),
  })
  @fs.write_file(
    "\{folder}/reply.json",
    @utf8.encode(reply.stringify() + "\n"),
    create_mode=CreateOrTruncate,
  )
}

///|
/// Waits for the end of the turn with this number, starting at 1.
async fn wait_for_turn(
  running : RunningServer,
  session_id : String,
  number : Int32,
) -> @app.AgentSessionDetailDto {
  for _ in 0..<1200 {
    let detail = running.call(@app.read_agent_session, {
      session_id,
      after_sequence: None,
    })
    if detail.turns.length() >= number && !(detail.summary.status is Running) {
      return detail
    }
    @async.sleep(25)
  }
  fail("the turn \{number} did not end")
}

///|
async test "link-work starts from the list of work, reads it again for each turn, and suggests only from it" {
  // The planted `/bin/sh` provider needs a POSIX host.
  guard !(@async.platform is Windows) else { return }
  with_place(async fn(place) {
    let bin_dir = "\{place.folder}/bin"
    let ws_dir = place.make("workspace")
    for
      file in [
        (
          "kb/index.md", "---\nokf_version: \"0.3\"\ntitle: Plans\n---\n* [Beta](beta.md) - The beta.\n* [First](twin-1.md) - One.\n* [Second](twin-2.md) - Two.\n",
        ),
        (
          "kb/beta.md", "---\ntype: Milestone\ntitle: Beta\nid: beta\ndescription: The beta.\n---\n\n## Conditions\n\n- One team uses it.\n",
        ),
        (
          "kb/twin-1.md", "---\ntype: Milestone\ntitle: First\nid: twin\ndescription: One.\n---\n\n## Conditions\n\n- One.\n",
        ),
        (
          "kb/twin-2.md", "---\ntype: Milestone\ntitle: Second\nid: twin\ndescription: Two.\n---\n\n## Conditions\n\n- Two.\n",
        ),
        (
          "mission-control.toml", "[work]\ngithub_assignments = false\njira_fixture = \"jira.json\"\n",
        ),
        (
          "jira.json", "[{\"id\":\"NW-1\",\"title\":\"Read an issue\",\"unassigned_visible\":true},{\"id\":\"NW-2\",\"title\":\"Show an issue\",\"unassigned_visible\":true}]",
        ),
      ] {
      @fs.mkdir("\{ws_dir}/kb", recursive=true, allow_exist=true)
      @fs.write_file(
        "\{ws_dir}/\{file.0}",
        @utf8.encode(file.1),
        create_mode=CreateOrTruncate,
      )
    }
    ignore(
      write_planted_agent_script(
        bin_dir,
        "claude",
        fake_claude_reply_script(place.folder),
      ),
    )
    @async.with_task_group(async fn(group) {
      let place = {
        ..place,
        machine: {
          ..place.machine,
          // The real machine finds the documents of the workspace.
          machine: RealMachine::RealMachine(group) as &Machine,
          host_env: {
            platform: test_platform(),
            system_config_dir: None,
            user_config_dir: None,
            env_vars: [
              ("PATH", "\{bin_dir}:/usr/bin:/bin"),
              ("HOME", place.folder),
            ],
          },
        },
      }
      place.serve(place.options(), (running, _) => {
        let project = running.call(@app.add_project, {
            path: ws_dir,
            title: None,
            caption: None,
          }).project.id
        guard running.call(@app.list_workspaces, project) is Populated(set) else {
          fail("no workspace")
        }
        let workspace : @app.WorkspaceRef = {
          project,
          workspace: set.default_id(),
        }
        let workspace_id = workspace.workspace.to_string()
        let start = async fn(
          id : String,
          policy : @app.AgentMutationPolicyDto,
        ) {
          running.call(@app.start_agent_session, {
            view_context: None,
            provider_id: Some("claude"),
            workspace_id,
            prompt: "Find the work",
            mutation_policy: Some(policy),
            model: None,
            action: Some("link-work"),
            target: Some(
              ResourceTarget(workspace_id~, resource_id="milestone:\{id}"),
            ),
            effort: None,
            client_request_id: None,
          })
        }
        // No refusal starts the provider.
        for
          item in [
            ("beta", @app.AgentMutationPolicyDto::WorkspaceWrite, "read-only"),
            ("gone", ReadOnly, "No active milestone has the id 'gone'"),
            ("twin", ReadOnly, "More than one milestone has the id 'twin'"),
          ] {
          let (id, policy, words) = item
          let reason = try {
            ignore(start(id, policy))
            "started"
          } catch {
            ServerCallError::Refused(reason) => reason
            err => fail(@debug.to_string(err))
          }
          assert_true(reason.contains(words), msg=reason)
        }
        assert_false(@fs.exists("\{place.folder}/args.txt"))

        // The first turn gets the milestone and the list before its answer.
        write_reply(
          place.folder,
          "NW-1 moves it.\n\n```links\n[{\"work\":\"work:NW-1\",\"reason\":\"It reads the issue.\",\"sources\":[\"NW-1\"]},{\"work\":\"work:NW-77\",\"reason\":\"It looks correct.\"}]\n```",
        )
        let session_id = start("beta", ReadOnly).session_id
        let first = wait_for_turn(running, session_id, 1)
        let arguments = @fs.read_file("\{place.folder}/args.txt").text()
        for
          part in [
            "Title: \"Beta\"", "- \"One team uses it.\"", "- work:NW-1 | \"Read an issue\" | Jira task\n",
          ] {
          assert_true(arguments.contains(part), msg=part)
        }
        assert_eq(first.summary.target_label, Some("Beta"))
        assert_eq(first.turns[0].answer, "NW-1 moves it.")
        guard first.turns[0].structured_output is Some(json) else {
          fail("no suggestions")
        }
        let found : @app.LinkSuggestions = @json.from_json(json)
        assert_eq(found.removed, 1)
        guard found.suggestions is [suggestion] else {
          fail("not one suggestion")
        }
        assert_eq(suggestion.work.label(), "Read an issue")

        // An answer makes no link. The person does, and the next turn sees it.
        let request : @app.ReadMilestoneWorkRequest = {
          workspace,
          milestone_id: @app.WireMilestoneId("beta"),
        }
        let linked = async fn() -> Array[String] {
          guard running.call(@app.read_milestone_work, request) is Ready(work) else {
            fail("no list of work")
          }
          work.candidates
          .iter()
          .filter(item => item.is_linked())
          .map(item => item.entity.display())
          .collect()
        }
        assert_eq(linked(), [])
        let change = running.call(@app.change_milestone_work, {
          workspace,
          milestone_id: request.milestone_id,
          add: [suggestion.work.entity],
          remove: [],
          new_campaign: None,
          rationale: @app.WireRationale(
            "\{suggestion.reason} An agent suggested this link.",
          ),
        })
        assert_true(change is Changed(_))
        assert_eq(linked(), ["work:NW-1"])
        write_reply(place.folder, "Is NW-2 part of this?")
        ignore(
          running.call(@app.send_agent_turn, {
            session_id,
            prompt: "And the rest?",
            model: None,
            effort: None,
            client_request_id: None,
          }),
        )
        let second = wait_for_turn(running, session_id, 2)
        let arguments = @fs.read_file("\{place.folder}/args.txt").text()
        assert_true(
          arguments.contains(
            "- work:NW-1 | \"Read an issue\" | Jira task | linked\n",
          ),
        )
        assert_eq(second.turns[1].answer, "Is NW-2 part of this?")
        guard second.turns[1].structured_output is Some(json) else {
          fail("no structured output")
        }
        let none : @app.LinkSuggestions = @json.from_json(json)
        assert_eq(none.suggestions.length(), 0)
        assert_false(none.unreadable)
        assert_eq(second.summary.mutation_policy, ReadOnly)
      })
    })
  })
}
