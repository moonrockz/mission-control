///|
/// Recorded from factory open, record-evidence and close --storage local.
/// Stable fixture identifiers replace the local checkout IDs.
let recorded_reminder_stream =
  #|{"v":1,"global_position":1,"stream_id":"change:work-reminder-r3","stream_type":"factory-change","stream_version":1,"event_id":"fixture-0","event_type":"factory.change.opened.v1","schema_version":1,"recorded_at":1700000000000,"payload":{"json":{"ChangeOpened":{"change_id":"work-reminder-r3","base_branch":"main","openspec_change":"fix-reminders","required_checks":["test"],"loop_threshold":2}}}}
  #|{"v":1,"global_position":2,"stream_id":"change:work-reminder-r3","stream_type":"factory-change","stream_version":2,"event_id":"fixture-1","event_type":"factory.evidence.recorded.v2","schema_version":2,"recorded_at":1700000000001,"payload":{"json":{"EvidenceRecorded":{"evidence_id":"ev-test","check_name":"test","kind":{"Behavioral":{"reproduced_before_fix":null}},"revision":"1111111111111111111111111111111111111111","input_digest":"sha256:2222222222222222222222222222222222222222222222222222222222222222","target_env":"","command_or_location":"test reminder","addresses_findings":[],"addresses_situations":[],"outcome":"Passed"}}}}
  #|{"v":1,"global_position":3,"stream_id":"change:work-reminder-r3","stream_type":"factory-change","stream_version":3,"event_id":"fixture-2","event_type":"factory.change.closed.v1","schema_version":1,"recorded_at":1700000000002,"payload":{"json":{"ChangeClosed":{"outcome":{"Merged":{"commit":"1111111111111111111111111111111111111111","pr_url":null}}}}}}

///|
test "verification requires this stream, this slug, all required checks and current inputs" {
  let view : @app.DeliveryView = {
    revision: 3,
    slug: "fix-reminders",
    stream: "work-reminder-r3",
    published: true,
    outcome: "published",
    verification: "unknown",
    merge: None,
    checks: [
      { name: "test", revision: None, evidence: None, result: "unknown", },
    ],
  }
  let id = @factory.ChangeId(view.stream)
  let bytes = @utf8.encode(recorded_reminder_stream + "\n")
  guard @factory_reader.decode_jsonl_bytes_to_identified(id, bytes)
    is Ok(events) else {
    fail("recorded stream")
  }
  guard @factory.validate_change_stream(events) is Ok(state) else {
    fail("factory admission")
  }
  let inputs = @factory.CurrentInputs([
    (
      @factory.CheckName("test"),
      @factory.InputDigest("sha256:" + "2".repeat(64)),
    ),
  ])
  let result = project_work_evidence(view, state, inputs)
  assert_eq(result.verification, "verified")
  assert_eq(result.checks[0].evidence, Some("ev-test"))
  assert_eq(result.merge, Some("1".repeat(40)))
  let unknown = @factory.CurrentInputs::empty()
  assert_eq(project_work_evidence(view, state, unknown).verification, "unknown")
  assert_eq(project_work_evidence({ ..view, slug: "other", }, state, inputs), {
    ..view,
    slug: "other",
  })
  assert_eq(
    project_work_evidence({ ..view, stream: "other", }, state, inputs).verification,
    "unknown",
  )
  assert_eq(
    project_work_evidence({ ..view, checks: [], }, state, inputs).verification,
    "unknown",
  )
  let two = recorded_reminder_stream.replace(
    old="[\"test\"]",
    new="[\"test\",\"lint\"]",
  )
  guard @factory_reader.decode_jsonl_bytes_to_identified(
      id,
      @utf8.encode(two + "\n"),
    )
    is Ok(both) &&
    @factory.validate_change_stream(both) is Ok(missing_lint) else {
    fail("two checks")
  }
  let duplicate = { ..view, checks: [view.checks[0], view.checks[0]], }
  assert_eq(
    project_work_evidence(duplicate, missing_lint, inputs).verification,
    "unknown",
  )
  let stale = @factory.CurrentInputs([
    (
      @factory.CheckName("test"),
      @factory.InputDigest("sha256:" + "3".repeat(64)),
    ),
  ])
  assert_eq(project_work_evidence(view, state, stale).checks[0].result, "stale")
  let failed = recorded_reminder_stream.replace(
    old="\"Passed\"",
    new="{\"Failed\":{\"detail\":\"failure\"}}",
  )
  guard @factory_reader.decode_jsonl_bytes_to_identified(
      id,
      @utf8.encode(failed + "\n"),
    )
    is Ok(failures) else {
    fail("failed test stream")
  }
  guard @factory.validate_change_stream(failures) is Ok(failed_state) else {
    fail("failed test admission")
  }
  assert_eq(
    project_work_evidence(view, failed_state, inputs).verification,
    "failed",
  )
}

///|
test "Windows Git and filesystem root spellings agree" {
  let git = @core.FolderPath("C:/Projects/Calendar", Windows)
  let path = @core.FolderPath("c:\\Projects\\Calendar", Windows)
  assert_true(git.same_folder(path))
}
