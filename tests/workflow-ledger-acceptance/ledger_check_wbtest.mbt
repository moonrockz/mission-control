// Steps and the test for the check of the private ledger records
// (`repair-ledger-records` CLI-1).

///|
/// The file with the links of the one project of a scenario.
async fn LedgerEnv::private_links_file(self : LedgerEnv) -> String {
  let projects = @core.FolderPath(self.instance.path(), self.platform)
    .child("workflow-ledger")
    .child("projects")
  let found : Array[String] = []
  for project in @fs.readdir(projects.to_string()) {
    let streams = projects.child(project).child("streams")
    guard @fs.exists(streams.to_string()) else { continue }
    for name in @fs.readdir(streams.to_string()) {
      let file = streams.child(name).to_string()
      if @fs.read_file(file).text().contains("\"LinkAdded\"") {
        found.push(file)
      }
    }
  }
  guard found is [file] else {
    fail("\{found.length()} files have links, and not one")
  }
  file
}

///|
/// Changes the text of the file with the links, and keeps the new text for a
/// later comparison.
async fn LedgerEnv::change_private_links(
  self : LedgerEnv,
  change : (String) -> String raise,
) -> Unit {
  let file = self.private_links_file()
  let before = @fs.read_file(file).text()
  let after = change(before)
  assert_not_eq(after, before)
  @fs.write_file(file, after, create_mode=CreateOrTruncate)
  self.private_links = after
}

///|
/// The text with a change of the line `number`. The first line is 1.
fn with_changed_line(
  text : String,
  number : Int32,
  change : (String) -> String,
) -> String {
  let lines = text.split("\n").map(line => line.to_owned()).collect()
  lines[number - 1] = change(lines[number - 1])
  lines.join("\n")
}

///|
/// The check that the last command printed.
fn LedgerEnv::parse_jsonl_check(self : LedgerEnv) -> @app.WireLedgerCheck raise {
  for line in self.stdout_lines() {
    if @output.Line::parse(line).record() is WorkflowLedgerCheck(check) {
      return check
    }
  }
  fail("expected a workflow.ledger_check JSONL record")
}

///|
fn configure_ledger_check_steps(
  world : WorkflowLedgerWorld,
  setup : @moonspec.Setup,
) -> Unit {
  setup.given2(
    "half of the lines {int} and {int} of the private links is gone",
    (first : Int32, second : Int32) => {
      let half = (line : String) => line.split(",").take(4).collect().join(",")
      world.step(env => {
        env.change_private_links(text => {
          with_changed_line(with_changed_line(text, first, half), second, half)
        })
      })
    },
  )
  setup.given2(
    "the record {int} of the private links has the unknown entity {string}",
    (number : Int32, name : String) => {
      world.step(env => {
        env.change_private_links(text => {
          with_changed_line(text, number, line => {
            line.replace(old="\"WorkItem\"", new="\"\{name}\"")
          })
        })
      })
    },
  )
  setup.given("a write of the private links stopped in the middle of a line", _ => {
    world.step(env => {
      env.change_private_links(text => "\{text}{\"v\":1,\"global_pos")
    })
  })
  setup.then2(
    "the JSONL check has {int} readable records and these findings:",
    (records : Int32, doc : @moonspec.DocString) => {
      world.step(env => {
        let check = env.parse_jsonl_check()
        let found : Array[String] = []
        for finding in check.findings {
          guard finding
            is { line: Some(line), positions: Some({ first, last, }), .. } else {
            fail("a finding has no place")
          }
          assert_eq(first, last)
          assert_false(finding.reason.is_empty())
          let choices = finding.choices.map(choice => choice.label())
          found.push(
            "\{finding.problem.label()} line \{line} position \{first}: \{choices.join(" ")}",
          )
        }
        let expected = doc.content
          .split("\n")
          .map(line => line.trim().to_owned())
          .filter(line => !line.is_empty())
          .collect()
        assert_eq(found, expected)
        assert_eq(check.records, records)
      })
    },
  )
  setup.then("the check changed no file of the private ledger", _ => {
    world.step(env => {
      let text = @fs.read_file(env.private_links_file()).text()
      assert_eq(text, env.private_links)
    })
  })
  setup.then(
    "the repair preview printed a confirmation command and changed no file",
    _ => {
      world.step(env => {
        let mut found_cmd = ""
        for chunk in env.stdout_lines() {
          for line in chunk.split("\n") {
            let trimmed = line.trim().to_owned()
            if trimmed.has_prefix("mission-control ledger repair confirm ") {
              let prefix_len = "mission-control ".length()
              let chars = trimmed.to_array()
              found_cmd = String::from_array(chars[prefix_len:])
              break
            }
          }
          if !found_cmd.is_empty() {
            break
          }
        }
        assert_false(
          found_cmd.is_empty(),
          msg="expected preview to print full confirmation command",
        )
        env.saved_repair_confirm_cmd = found_cmd
        let text = @fs.read_file(env.private_links_file()).text()
        assert_eq(text, env.private_links)
      })
    },
  )
  setup.when("I run the printed repair confirmation command", _ => {
    world.step(env => {
      assert_false(env.saved_repair_confirm_cmd.is_empty())
      env.run_cli(env.saved_repair_confirm_cmd)
      for chunk in env.stdout_lines() {
        for line in chunk.split("\n") {
          let trimmed = line.trim().to_owned()
          if trimmed.has_prefix("Repair ID: ") {
            let chars = trimmed.to_array()
            env.saved_repair_id = String::from_array(
              chars["Repair ID: ".length():],
            )
            break
          }
        }
        if !env.saved_repair_id.is_empty() {
          break
        }
      }
      assert_false(
        env.saved_repair_id.is_empty(),
        msg="expected Repair ID in confirm output",
      )
    })
  })
  setup.then(
    "the JSONL ledger check lists the confirmed repair identifier and copy folder",
    _ => {
      world.step(env => {
        env.run_cli("ledger check --format jsonl")
        let check = env.parse_jsonl_check()
        assert_eq(check.fault, None)
        let matching = check.repairs
          .iter()
          .filter(r => r.repair_id.to_string() == env.saved_repair_id)
          .collect()
        assert_eq(matching.length(), 1)
        assert_eq(matching[0].producer.to_string(), "pm:alex")
        assert_eq(matching[0].copy_folder, "repairs/\{env.saved_repair_id}")
        assert_eq(matching[0].undone_at, None)
      })
    },
  )
  setup.when1("I undo the confirmed ledger repair as {string}", (
    producer : String,
  ) => {
    world.step(env => {
      assert_false(env.saved_repair_id.is_empty())
      env.run_cli(
        "ledger repair undo \{env.saved_repair_id} --producer \{producer}",
      )
    })
  })
  setup.when2(
    "I preview a per-record set-aside choice for line {int} with reason {string}",
    (line : Int32, reason : String) => {
      world.step(env => {
        let links_path = env.private_links_file()
        let file_name = match links_path.split("/").last() {
          Some(part) =>
            match part.split("\\").last() {
              Some(name) => name.to_owned()
              None => part.to_owned()
            }
          None => links_path
        }
        env.run_cli(
          "ledger repair preview --choice \{file_name}:\{line}=set-aside --producer pm:alex --reason \"\{reason}\" --format jsonl",
        )
        let mut digest = ""
        for out_line in env.stdout_lines() {
          if @output.Line::parse(out_line).record()
            is WorkflowLedgerRepairPreview(p) {
            digest = p.preview_digest.to_string()
            break
          }
        }
        assert_false(digest.is_empty(), msg="expected preview digest in JSONL")
        env.saved_preview_digest = digest
        env.saved_repair_confirm_cmd = "ledger repair confirm --digest \{digest} --choice \{file_name}:\{line}=set-aside --producer pm:alex --reason \"\{reason}\""
      })
    },
  )
  setup.when(
    "I confirm the saved repair preview with the old digest and line 2 choice",
    _ => {
      world.step(env => {
        assert_false(env.saved_repair_confirm_cmd.is_empty())
        env.run_cli(env.saved_repair_confirm_cmd)
      })
    },
  )
  setup.when1(
    "I preview and confirm the repair with JSONL output as {string}",
    (producer : String) => {
      world.step(env => {
        env.run_cli(
          "ledger repair preview --producer \{producer} --format jsonl",
        )
        let mut digest = ""
        for out_line in env.stdout_lines() {
          if @output.Line::parse(out_line).record()
            is WorkflowLedgerRepairPreview(p) {
            digest = p.preview_digest.to_string()
            break
          }
        }
        assert_false(digest.is_empty())
        env.run_cli(
          "ledger repair confirm --digest \{digest} --producer \{producer} --format jsonl",
        )
        let mut got_confirm = false
        for out_line in env.stdout_lines() {
          if @output.Line::parse(out_line).record()
            is WorkflowLedgerRepairConfirm(c) {
            env.saved_repair_id = c.repair.repair_id.to_string()
            got_confirm = true
            break
          }
        }
        assert_true(
          got_confirm,
          msg="expected workflow.ledger_repair_confirm JSONL",
        )
      })
    },
  )
}

///|
async test "ledger check acceptance scenarios" {
  run_ledger_scenarios(["ledger_check"])
}

///|
async test "ledger repair acceptance scenarios" {
  run_ledger_scenarios(["ledger_repair"])
}
