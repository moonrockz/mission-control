// The steps of `planning_links.feature`: the requests of the planning view
// against a real server (`add-planning-concepts`, task 4.2).

///|
fn configure_planning_link_steps(
  world : WorkflowLedgerWorld,
  setup : @moonspec.Setup,
) -> Unit {
  setup.when1("I read the work of the milestone {string}", (id : String) => {
    world.step(env => env.last_work = Some(env.read_milestone_work(id)))
  })
  setup.then1("the list of work is:", (doc : @moonspec.DocString) => {
    world.step(env => {
      guard env.last_work is Some(work) else { fail("no list of work") }
      assert_eq(
        work.candidates.iter().map(candidate_line).join("\n"),
        doc.content,
      )
    })
  })
  setup.then("each source of the list is available", _ => {
    world.step(env => {
      guard env.last_work is Some(work) else { fail("no list of work") }
      assert_eq(work.missing, [])
    })
  })
  setup.then1("the list names the missing source {string}", (name : String) => {
    world.step(env => {
      guard env.last_work is Some(work) else { fail("no list of work") }
      assert_true(work.missing.iter().any(text => text.contains(name)))
    })
  })
  setup.when3("I change the work of the milestone {string} because {string}:", (
    id : String,
    why : String,
    doc : @moonspec.DocString,
  ) => world.step(env => env.change_milestone_work(id, why, doc.content)))
  setup.when("I undo the change", _ => world.step(env => env.undo_change()))
  for words in [("links", "links"), ("link", "links"), ("link", "link")] {
    let (added_word, removed_word) = words
    setup.then2(
      "the change has {int} new \{added_word} and {int} removed \{removed_word}",
      (added : Int32, removed : Int32) => {
        world.step(env => {
          guard env.last_change is Some((_, Changed(change))) else {
            fail("no change: \{Repr(env.last_change)}")
          }
          assert_eq(
            (change.added.length(), change.removed.length()),
            (added, removed),
          )
        })
      },
    )
  }
  setup.then1("the change is refused with {string}", (text : String) => {
    world.step(env => {
      guard env.last_change is Some((_, Refused(reason))) else {
        fail("not refused: \{Repr(env.last_change)}")
      }
      guard reason.contains(text) else { fail(reason) }
      // A reason for a person has no path of the machine.
      assert_false(reason.contains(env.temp_root.to_string()))
    })
  })
  setup.then2("the milestone {string} has these direct links:", (
    id : String,
    doc : @moonspec.DocString,
  ) => {
    world.step(env => assert_eq(env.direct_links(id).join("\n"), doc.content))
  })
  setup.then1("the milestone {string} has no direct link", (id : String) => {
    world.step(env => assert_eq(env.direct_links(id), []))
  })
  setup.then1(
    "each link from the view has the name of the person and the reason {string}",
    (why : String) => {
      world.step(env => {
        let person = env.read_milestone_work("beta").recorded_as
        let mut found = 0
        for record in env.parse_jsonl_links_records() {
          for entry in record.links {
            if entry.provenance.rationale.to_string() == why {
              assert_eq(entry.provenance.producer.to_string(), person)
              found += 1
            }
          }
        }
        assert_eq(found, 2)
      })
    },
  )
  setup.when3(
    "I record for the milestone {string} the result {string} with {string}",
    (id : String, status : String, summary : String) => {
      world.step(env => {
        env.last_result = Some(
          env.server.call(@app.record_milestone_result, {
            workspace: env.main_workspace(),
            milestone_id: @app.WireMilestoneId(id),
            status: @json.from_json(Json::string(status)),
            summary: @app.WireRationale(summary),
          }),
        )
      })
    },
  )
  setup.then("the result has the name of the person", _ => {
    world.step(env => {
      guard env.last_result is Some(Recorded(outcome)) else {
        fail("no result: \{Repr(env.last_result)}")
      }
      assert_eq(outcome.producer, env.read_milestone_work("beta").recorded_as)
      assert_true(outcome.producer.has_prefix("human:"))
    })
  })
  setup.given("a newer version wrote the private links of the project", _ => {
    world.step(env => {
      env.rewrite_private_links("\"schema_version\":1", "\"schema_version\":9")
    })
  })
  setup.then1("the planning data says that the private records are {string}", (
    name : String,
  ) => {
    world.step(env => {
      let workspace = env.main_workspace()
      guard env.server.call(@app.list_planning, {
          attached: false,
          workspace,
          scope: Private,
        })
        is Available({ ledger: Unread(fault~, reason~), .. }) else {
        fail("the records are not unread")
      }
      assert_eq(fault.label(), name)
      assert_false(reason.contains(env.temp_root.to_string()))
    })
  })
}

///|
/// One line for a candidate: its reference, its name, its source, and the other
/// milestones.
fn candidate_line(candidate : @app.LinkCandidate) -> String {
  let parts = [candidate.entity.display(), candidate.label()]
  if candidate.source is Some(source) {
    parts.push(source)
  }
  if candidate.is_linked() {
    parts.push("linked")
  }
  for other in candidate.other_milestones {
    parts.push("other \{other.to_string()}")
  }
  parts.join(" | ")
}

///|
async fn LedgerEnv::read_milestone_work(
  self : LedgerEnv,
  id : String,
) -> @app.MilestoneWork {
  match
    self.server.call(@app.read_milestone_work, {
      workspace: self.main_workspace(),
      milestone_id: @app.WireMilestoneId(id),
    }) {
    Ready(work) => work
    Unavailable(reason) => fail(reason)
  }
}

///|
/// The references of the work with a direct link to the milestone.
async fn LedgerEnv::direct_links(
  self : LedgerEnv,
  id : String,
) -> Array[String] {
  self.read_milestone_work(id).candidates
  .iter()
  .filter(candidate => candidate.is_linked())
  .map(candidate => candidate.entity.display())
  .collect()
}

///|
/// Sends one change. Each line is `link <work>`, `unlink <link id>` or
/// `new campaign <title>`.
async fn LedgerEnv::change_milestone_work(
  self : LedgerEnv,
  id : String,
  why : String,
  lines : String,
) -> Unit {
  let workspace = self.main_workspace()
  let add : Array[@app.WireLedgerEntityRef] = []
  let remove : Array[@app.WireLinkId] = []
  let mut new_campaign : @app.WireDiscoveryTitle? = None
  for line in lines.split("\n") {
    if line.strip_prefix("link ") is Some(text) {
      add.push(
        work_ref(
          workspace.project,
          @request.parse_ledger_entity_spec("--from", text.to_owned()),
        ),
      )
    } else if line.strip_prefix("unlink ") is Some(text) {
      remove.push(@app.WireLinkId(text.to_owned()))
    } else if line.strip_prefix("new campaign ") is Some(text) {
      new_campaign = Some(@app.WireDiscoveryTitle(text.to_owned()))
    }
  }
  self.send_change({
    workspace,
    milestone_id: @app.WireMilestoneId(id),
    add: ReadOnlyArray::from_array(add),
    remove: ReadOnlyArray::from_array(remove),
    new_campaign,
    rationale: @app.WireRationale(why),
  })
}

///|
fn work_ref(
  project : @app.ProjectId,
  spec : @request.LedgerEntitySpec,
) -> @app.WireLedgerEntityRef raise {
  match spec {
    Effort(effort_id~, effort_kind~) =>
      Effort(project~, effort_id~, effort_kind~)
    WorkItem(work_item_id~) => WorkItem(project~, work_item_id~)
    PullRequest(forge~, repository~, number~) =>
      PullRequest(project~, forge~, repository~, number~)
    _ => fail("not work: \{Repr(spec)}")
  }
}

///|
async fn LedgerEnv::send_change(
  self : LedgerEnv,
  request : @app.ChangeMilestoneWorkRequest,
) -> Unit {
  let reply = self.server.call(@app.change_milestone_work, request)
  self.last_change = Some((request, reply))
}

///|
/// Sends the opposite of the last change, as the view does.
async fn LedgerEnv::undo_change(self : LedgerEnv) -> Unit {
  guard self.last_change is Some((request, Changed(change))) else {
    fail("no change to undo")
  }
  self.send_change({
    ..request,
    add: change.removed,
    remove: change.added,
    new_campaign: None,
    rationale: @app.WireRationale("Undo"),
  })
}

///|
fn extract_fingerprint(lines : Array[String]) -> String raise {
  for line in lines {
    if line.strip_prefix("Fingerprint: ") is Some(fp) {
      return fp.trim().to_owned()
    }
  }
  fail("no Fingerprint line in output: \{lines.join("\n")}")
}

///|
async test "planning map, unmap and counterparts work end to end against a real server" {
  with_ledger_env(env => {
    env.setup_project_without_git()
    env.write_file(
      "kb/index.md", "---\nokf_version: \"0.3\"\ntitle: Plans\n---\n* [Beta](beta.md) - The beta.\n",
    )
    let original = "---\ntype: Milestone\ntitle: Beta\nid: beta\nowner: Platform team\ndescription: The beta.\n# Keep this comment\n---\n\n## Conditions\n\n- One customer uses it.\n"
    env.write_file("kb/beta.md", original)
    let file_path = env.project_root.child("kb").child("beta.md").to_string()
    let addr = "https://tracker.example/versions/7"
    fn exit_code() -> Int32 {
      match env.last_outcome {
        Some(outcome) => outcome.exit.to_int()
        None => -1
      }
    }

    // 1. Preview only: writes nothing and gives fingerprint + complete command.
    env.run_cli("planning map beta \{addr}")
    assert_eq(exit_code(), 0)
    let preview_lines = env.stdout_lines()
    let fp = extract_fingerprint(preview_lines)
    let preview_text = preview_lines.join("\n")
    assert_true(preview_text.contains("kb/beta.md"))
    assert_true(preview_text.contains("--expected-fingerprint \{fp}"))
    assert_eq(@fs.read_file(file_path).text(), original)

    // 2. Confirm with fingerprint: writes maps_to and keeps each other byte.
    env.run_cli("planning map beta \{addr} --expected-fingerprint \{fp}")
    assert_eq(exit_code(), 0)
    let after_map = @fs.read_file(file_path).text()
    assert_true(after_map.contains("maps_to: [\"\{addr}\"]"))
    assert_true(after_map.contains("# Keep this comment"))
    assert_eq(
      after_map.replace(old="maps_to: [\"\{addr}\"]\n", new=""),
      original,
    )

    // 3. Mapping the same address again says nothing to change and exits 0.
    env.run_cli("planning map beta \{addr}")
    assert_eq(exit_code(), 0)
    assert_true(env.stdout_lines().join("\n").contains("Nothing to change"))

    // 4. Document changed after preview: old fingerprint refuses to write and prints new preview.
    env.run_cli("planning unmap beta \{addr}")
    assert_eq(exit_code(), 0)
    let unmap_fp = extract_fingerprint(env.stdout_lines())
    let edited = after_map.replace(
      old="One customer uses it.",
      new="Two customers use it.",
    )
    env.write_file("kb/beta.md", edited)
    env.run_cli(
      "planning unmap beta \{addr} --expected-fingerprint \{unmap_fp}",
    )
    assert_eq(exit_code(), 1)
    assert_eq(@fs.read_file(file_path).text(), edited)
    let fresh_fp = extract_fingerprint(env.stdout_lines())
    assert_not_eq(fresh_fp, unmap_fp)

    // 5. Remove the last address with the fresh fingerprint: removes maps_to field.
    env.run_cli(
      "planning unmap beta \{addr} --expected-fingerprint \{fresh_fp}",
    )
    assert_eq(exit_code(), 0)
    let after_unmap = @fs.read_file(file_path).text()
    assert_false(after_unmap.contains("maps_to"))
    assert_true(after_unmap.contains("Two customers use it."))

    // 6. Unknown milestone names existing milestones and exits with 2.
    env.run_cli("planning map nope \{addr}")
    assert_eq(exit_code(), 2)
    assert_true(env.stderr_lines().join("\n").contains("beta"))

    // 7. planning counterparts with no GitHub remote names --from.
    env.run_cli("planning counterparts")
    assert_eq(exit_code(), 0)
    let cp_text = env.stdout_lines().join("\n")
    assert_true(cp_text.contains("no remote `origin` on GitHub"))
    assert_true(cp_text.contains("--from"))
  })
}
