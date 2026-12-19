// `mission-control ledger check`: each problem of the private ledger files of a
// project (`repair-ledger-records` CLI-1).

///|
/// The longest part of a damaged line that the text output shows. The JSONL
/// output has all of it.
let damaged_text_limit : Int32 = 160

///|
/// Where a problem is, in the words of the product.
fn ledger_finding_place(finding : @app.WireLedgerFinding) -> String {
  let records = match finding.stream {
    Some(Links) => "Links"
    Some(ArchivedRuns) => "Archived runs"
    Some(Discovery(discovery_id~)) => "Discovery \{discovery_id}"
    None =>
      match finding.problem {
        DamagedReceipts | NewerReceipts => "Receipts of the publication"
        DamagedDescription | NewerDescription | MissingDescription =>
          "Description of the store"
        _ => finding.file
      }
  }
  match finding.positions {
    Some({ first, last, }) if first == last => "\{records}, record \{first}"
    Some({ first, last, }) => "\{records}, records \{first} to \{last}"
    None => records
  }
}

///|
fn ledger_problem_text(problem : @app.LedgerProblem) -> String {
  match problem {
    DamagedRecord => "damaged"
    MissingRecords => "missing"
    RepeatedLine => "there two times"
    TwoRecords => "two different records with one position"
    MisplacedRecord => "in a wrong place"
    IncompleteGroup => "part of a change that is not complete"
    RepeatedIdentifier => "has the identifier of a different record"
    PossiblyNewer => "possibly from a newer version of Mission Control"
    UnfinishedWrite => "unfinished write"
    MissingLineEnding => "no line ending"
    DamagedReceipts | DamagedDescription => "damaged file"
    NewerReceipts | NewerDescription =>
      "file from a newer version of Mission Control"
    MissingDescription => "missing file"
  }
}

///|
fn ledger_choice_text(choice : @app.LedgerRepairChoice) -> String {
  match choice {
    Restore => "restore the record, if the project published it"
    CorrectLine => "correct the line and keep the record"
    RemoveLine => "remove the second line"
    Rebuild => "build the file again from the records"
    KeepOne => "keep one of the two records"
    SetAside => "set the record aside, so that the other records stay readable"
    SetDiscoveryAside => "set the discovery aside with all its records"
    Update => "update Mission Control to read it"
  }
}

///|
/// The start of a damaged line for a terminal. The bytes of a damaged file can
/// have control characters, and a terminal would obey them.
fn damaged_text_line(text : String) -> String {
  let shown = StringBuilder()
  let mut count = 0
  for char in text {
    if count == damaged_text_limit {
      shown.write_string("…")
      break
    }
    shown.write_char(if char.is_control() { '\u{FFFD}' } else { char })
    count += 1
  }
  shown.to_string()
}

///|
fn ledger_finding_lines(finding : @app.WireLedgerFinding) -> Array[String] {
  let place = match finding.line {
    Some(line) => "line \{line} of \{finding.file}"
    None => finding.file
  }
  let lines = [
    "\{ledger_finding_place(finding)}: \{ledger_problem_text(finding.problem)}",
    "  Where: \{place}",
    "  Cause: \{finding.reason}",
  ]
  if finding.text is Some(text) {
    lines.push("  Text: \{damaged_text_line(text)}")
  }
  for number, choice in finding.choices {
    let start = if number == 0 { "  Choices:" } else { "          " }
    lines.push("\{start} \{ledger_choice_text(choice)}")
  }
  lines
}

///|
fn ledger_check_text(name : String, check : @app.WireLedgerCheck) -> String {
  let faults = check.findings.iter().filter(f => f.fault is Some(_)).count()
  let readable = if check.records == 1 {
    "1 record is readable."
  } else {
    "\{check.records} records are readable."
  }
  let lines = [
    match faults {
      0 => "The private ledger of \{name} is good. \{readable}"
      1 => "The private ledger of \{name} has 1 problem. \{readable}"
      _ => "The private ledger of \{name} has \{faults} problems. \{readable}"
    },
  ]
  for finding in check.findings {
    lines.push("")
    lines.append(ledger_finding_lines(finding)[:])
  }
  if !check.copies.is_empty() {
    lines.push("")
    lines.push("Copies of unfinished writes:")
    for entry in check.copies {
      match entry {
        UnfinishedWrite(copy~, file~, saved_at~) =>
          lines.push("  \{saved_at.iso8601()}  \{file}  \{copy}")
      }
    }
  }
  if !check.repairs.is_empty() {
    lines.push("")
    lines.push("Repairs:")
    for rep in check.repairs {
      let auto_tag = if rep.automatic { "  [automatic]" } else { "" }
      let undone_tag = match (rep.undone_at, rep.undone_by) {
        (Some(ts), Some(who)) =>
          "  [undone \{ts.iso8601()} by \{who.to_string()}]"
        (Some(ts), None) => "  [undone \{ts.iso8601()}]"
        _ => ""
      }
      lines.push(
        "  \{rep.repair_id.to_string()}  \{rep.recorded_at.iso8601()}  \{rep.producer.to_string()}\{auto_tag}  restored=\{rep.records_restored}  set-aside=\{rep.records_set_aside}  copies=\{rep.copy_folder}\{undone_tag}",
      )
    }
  }
  lines.join("\n")
}

///|
async fn ledger_check(
  host : Host,
  request : @request.LedgerCheckRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request.instance)
  let (server, _projects, project) = match
    connect_ledger_project(host, command, request.project) {
    Ok(triple) => triple
    Err(outcome) => return outcome
  }
  let reply = host.call(server, @app.check_ledger_records, project.id) catch {
    failure => return command.launch_failure(failure)
  }
  match reply {
    Ready(check~) => {
      command.writer.record(
        WorkflowLedgerCheck(check),
        ledger_check_text(project.name, check),
      )
      command.writer.done(
        if check.fault is None {
          ExitCode::success()
        } else {
          ExitCode::failure()
        },
      )
    }
    Refused(code~, reason~) =>
      command.writer.fail("[\{code.label()}] \{reason}")
  }
}
