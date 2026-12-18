// The wire shape of the check of the private ledger files.

///|
test "a check of the ledger has the same content after its JSON" {
  let position = @app.WireStreamPosition(12L)
  let check : @app.WireLedgerCheck = {
    project: @app.ProjectId("urn:mc:proj:search-11223344"),
    records: 39,
    fault: Some(Damaged),
    findings: [
      {
        problem: DamagedRecord,
        fault: Some(Damaged),
        file: "g_links.jsonl",
        stream: Some(Links),
        line: Some(12),
        positions: Some({ first: position, last: position, }),
        reason: "the line stops in the middle of the record",
        text: Some("{\"v\":1"),
        choices: [Restore, SetAside],
      },
      {
        problem: MissingDescription,
        fault: Some(Damaged),
        file: "manifest.json",
        stream: None,
        line: None,
        positions: None,
        reason: "the file is missing",
        text: None,
        choices: [Rebuild],
      },
    ],
    copies: [
      UnfinishedWrite(
        copy="unfinished-1700000000000-1-g_links.jsonl",
        file="g_links.jsonl",
        saved_at=@app.UnixMillis(1_700_000_000_000L),
      ),
    ],
    repairs: [
      {
        repair_id: @app.WireRepairId("rep-1"),
        producer: @app.WireProducerRef("pm:alex"),
        recorded_at: @app.UnixMillis(1_700_000_005_000L),
        automatic: false,
        records_restored: 1,
        records_set_aside: 1,
        set_aside_discoveries: 0,
        copy_folder: "repairs/rep-1",
        undone_at: None,
        undone_by: None,
      },
    ],
    last_auto_repair: None,
  }
  let reply : @app.LedgerCheckReply = Ready(check~)
  let text = reply.to_json().stringify()
  debug_inspect(
    text,
    content=(
      #|"{\"Ready\":{\"check\":{\"project\":\"urn:mc:proj:search-11223344\",\"records\":39,\"findings\":[{\"problem\":\"DamagedRecord\",\"file\":\"g_links.jsonl\",\"reason\":\"the line stops in the middle of the record\",\"choices\":[\"Restore\",\"SetAside\"],\"fault\":\"Damaged\",\"stream\":\"Links\",\"line\":12,\"positions\":{\"first\":\"12\",\"last\":\"12\"},\"text\":\"{\\\"v\\\":1\"},{\"problem\":\"MissingDescription\",\"file\":\"manifest.json\",\"reason\":\"the file is missing\",\"choices\":[\"Rebuild\"],\"fault\":\"Damaged\"}],\"copies\":[{\"UnfinishedWrite\":{\"copy\":\"unfinished-1700000000000-1-g_links.jsonl\",\"file\":\"g_links.jsonl\",\"saved_at\":\"1700000000000\"}}],\"repairs\":[{\"repair_id\":\"rep-1\",\"producer\":\"pm:alex\",\"recorded_at\":\"1700000005000\",\"automatic\":false,\"records_restored\":1,\"records_set_aside\":1,\"set_aside_discoveries\":0,\"copy_folder\":\"repairs/rep-1\"}],\"fault\":\"Damaged\"}}}"
    ),
  )
  let again : @app.LedgerCheckReply = @json.from_json(@json.parse(text))
  assert_eq(again, reply)
  let refused : @app.LedgerCheckReply = Refused(
    code=StorageFailure,
    reason="the folder is not readable",
  )
  let again : @app.LedgerCheckReply = @json.from_json(refused.to_json())
  assert_eq(again, refused)
}

///|
test "each problem and each choice has its own name in the data" {
  for problem in @app.LedgerProblem::all() {
    let again : @app.LedgerProblem = @json.from_json(problem.to_json())
    assert_eq(again, problem)
  }
  for choice in @app.LedgerRepairChoice::all() {
    let again : @app.LedgerRepairChoice = @json.from_json(choice.to_json())
    assert_eq(again, choice)
  }
}

///|
test "the records of a file have their own name in the data" {
  let streams : Array[@app.WireLedgerStream] = [
    Links,
    ArchivedRuns,
    Discovery(discovery_id=@app.WireDiscoveryId("offline-search")),
  ]
  debug_inspect(
    streams.map(stream => stream.to_json().stringify()).join(" "),
    content=(
      #|"\"Links\" \"ArchivedRuns\" {\"Discovery\":{\"discovery_id\":\"offline-search\"}}"
    ),
  )
  for stream in streams {
    let again : @app.WireLedgerStream = @json.from_json(stream.to_json())
    assert_eq(again, stream)
  }
}

///|
test "wire ledger check decoders reject values outside schema bounds" {
  let bad_positions = [
    "{\"first\":\"0\",\"last\":\"1\"}", "{\"first\":\"5\",\"last\":\"3\"}",
  ]
  for raw in bad_positions {
    let decoded : Result[@app.WireLedgerPositions, Error] = Ok(
      @json.from_json(@json.parse(raw)),
    ) catch {
      err => Err(err)
    }
    assert_true(decoded is Err(_), msg=raw)
  }
  let bad_findings = [
    "{\"problem\":\"DamagedRecord\",\"file\":\"g_links.jsonl\",\"reason\":\"bad\",\"choices\":[],\"line\":0}",
    "{\"problem\":\"DamagedRecord\",\"file\":\"g_links.jsonl\",\"reason\":\"bad\",\"choices\":[],\"fault\":\"NotAvailable\"}",
  ]
  for raw in bad_findings {
    let decoded : Result[@app.WireLedgerFinding, Error] = Ok(
      @json.from_json(@json.parse(raw)),
    ) catch {
      err => Err(err)
    }
    assert_true(decoded is Err(_), msg=raw)
  }
  let bad_checks = [
    "{\"project\":\"urn:mc:proj:search-11223344\",\"records\":-1,\"findings\":[],\"copies\":[]}",
    "{\"project\":\"urn:mc:proj:search-11223344\",\"records\":0,\"fault\":\"NotAvailable\",\"findings\":[],\"copies\":[]}",
  ]
  for raw in bad_checks {
    let decoded : Result[@app.WireLedgerCheck, Error] = Ok(
      @json.from_json(@json.parse(raw)),
    ) catch {
      err => Err(err)
    }
    assert_true(decoded is Err(_), msg=raw)
  }
}
