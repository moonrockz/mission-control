// What the contract says about the findings and the copies of the ledger.

///|
test "each finding has choices that lose as little as possible" {
  let links = link_lines(6)
  let newer = links[1].replace(old="LinkAdded", new="LinkRenamed")
  let other = stored_line("g_links", 4, link_content(44), global=44)
  let text = text_of([
    links[0],
    newer,
    links[2],
    links[2],
    links[3],
    other,
    first_half(links[4]),
  ])
  let start = stored_line("d_offline-search", 1, discovery_content(1), global=8)
  let next = stored_line("d_offline-search", 2, discovery_content(2), global=9)
  let check = check_files(
    [
      stream_file("g_links", text),
      stream_file("d_offline-search", text_of([first_half(start), next])),
    ],
    description=None,
    receipts="{}",
  )
  let wire = check.to_wire(@app.ProjectId(check_project), [])
  let found = wire.findings.map(finding => {
    let place = match finding.positions {
      Some({ first, last, }) => "\{first}-\{last}"
      None => "none"
    }
    let choices = finding.choices.map(choice => choice.label())
    "\{finding.problem.label()} \{place}: \{choices.join(" or ")}"
  })
  debug_inspect(
    found,
    content=(
      #|<ReadOnlyArray:
      #|  [
      #|    "PossiblyNewer 2-2: Update",
      #|    "RepeatedLine 3-3: RemoveLine",
      #|    "TwoRecords 4-4: KeepOne",
      #|    "DamagedRecord 5-5: Restore or SetAside",
      #|    "DamagedRecord 1-1: Restore or SetDiscoveryAside",
      #|    "MissingDescription none: Rebuild",
      #|    "DamagedReceipts none: Rebuild",
      #|  ]>
    ),
  )
  assert_eq(wire.fault, Some(Damaged))
  assert_eq(wire.records, check.records())
}

///|
test "the name of a copy says its file and its time" {
  let saved_at = @app.UnixMillis(1_700_000_000_000L)
  for file in ["g_links.jsonl", "d_offline-search.jsonl", "a-b-c.jsonl"] {
    let copy = @workflow_ledger.unfinished_copy_name(file, saved_at~, number=2)
    guard @workflow_ledger.read_copy_name(copy)
      is Some(UnfinishedWrite(copy=name, file=original, saved_at=time)) else {
      fail("no copy in \{copy}")
    }
    assert_eq((name, original, time), (copy, file, saved_at))
  }
  for
    name in [
      "", "notes.txt", "unfinished-", "unfinished-x-1-a", "unfinished-1-a-b", "unfinished-1-2",
    ] {
    assert_true(@workflow_ledger.read_copy_name(name) is None, msg=name)
  }
}

///|
test "the newest copy is the first one" {
  let names = [(1_000L, 1), (3_000L, 1), (2_000L, 1), (3_000L, 2)].map(item => {
    @workflow_ledger.unfinished_copy_name(
      "g_links.jsonl",
      saved_at=@app.UnixMillis(item.0),
      number=item.1,
    )
  })
  let check = check_files([])
  let wire = check.to_wire(@app.ProjectId(check_project), names[:])
  let order = wire.copies.map(entry => {
    let UnfinishedWrite(copy~, ..) = entry
    copy
  })
  assert_eq(order, [names[1], names[3], names[2], names[0]])
}
