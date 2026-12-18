// An unknown name in a stored record is not the same fault as a wrong value
// (`repair-ledger-records` FND-1).

///|
/// A record with fixed JSON, and each of its names with the place that has it.
priv struct NamedRecord {
  read : (Json) -> Unit raise @workflow_ledger.LedgerCodecError
  text : String
  names : Array[(String, String)]
}

///|
let name_project = "\"project\":\"urn:mc:proj:search-11223344\""

///|
let name_source = "\"producer\":\"pm:alex\",\"rationale\":\"A record of the test\",\"recorded_at\":\"1700000000000\""

///|
let name_provenance = "\"provenance\":{\"producer\":\"pm:alex\",\"source\":\"github.com\",\"source_revision\":\"rev-1\",\"observed_at\":\"1700000000000\",\"rationale\":\"A record of the test\"}"

///|
fn discovery_record(
  body : String,
  names : Array[(String, String)],
) -> NamedRecord {
  {
    read: json => ignore(@workflow_ledger.decode_event_json(json)),
    text: "{\"schema_version\":1,\"event\":\{body}}",
    names,
  }
}

///|
fn link_record(body : String, names : Array[(String, String)]) -> NamedRecord {
  {
    read: json => ignore(@workflow_ledger.decode_link_event_json(json)),
    text: "{\"schema_version\":1,\"event\":\{body}}",
    names,
  }
}

///|
fn retention_record(
  body : String,
  names : Array[(String, String)],
) -> NamedRecord {
  {
    read: json => ignore(@workflow_ledger.decode_retention_event(json)),
    text: "{\"schema_version\":1,\"event\":\{body}}",
    names,
  }
}

///|
fn shared_record(body : String, names : Array[(String, String)]) -> NamedRecord {
  {
    read: json => {
      ignore(
        @workflow_ledger.decode_shareable_fact_bytes(
          @utf8.encode(json.stringify()),
        ),
      )
    },
    text: "{\"schema_version\":1,\"fact\":\{body}}",
    names,
  }
}

///|
/// Records that together have each name that the decoders of the ledger know.
fn records_with_each_name() -> Array[NamedRecord] {
  let records : Array[NamedRecord] = []
  let digest = "sha256:" + "a".repeat(64)
  let uri = "mc-intent:urn:mc:product:search/offline-search?path=kb%2Foffline-search.md"

  // The records of a discovery, private and shared.
  let recorded = "{\"fact_id\":\"f-1\",\{name_project},\"discovery_id\":\"offline-search\",\"title\":\"Offline search\",\"source_ref\":\"notes/a.md\",\{name_source}}"
  let revision = "\"fact_id\":\"f-2\",\"revision\":1,\"source_ref\":\"kb/a.md\",\"source_digest\":\"\{digest}\",\{name_source}"
  let decision = "{\"fact_id\":\"f-3\",\{name_source}}"
  let handoff = "{\"fact_id\":\"f-4\",\"revision\":1,\"intent_uri\":\"\{uri}\",\"source_digest\":\"\{digest}\",\"workflow\":\"product-lifecycle\",\"workflow_digest\":\"\{digest}\",\"gate\":\"ready\",\"evidence_refs\":[],\{name_source}}"
  for
    row in [
      ("DiscoveryRecorded", "DiscoveryPublished", recorded),
      ("DiscoveryDeferred", "DiscoveryDeferredPublished", decision),
      ("DiscoveryWithdrawn", "DiscoveryWithdrawnPublished", decision),
      ("IntentHandoffRecorded", "IntentHandoffPublished", handoff),
    ] {
    let (private_name, shared_name, body) = row
    records.push(
      discovery_record("{\"\{private_name}\":\{body}}", [
        ("event", private_name),
      ]),
    )
    records.push(
      shared_record("{\"\{shared_name}\":\{body}}", [
        ("exported fact", shared_name),
      ]),
    )
  }
  for status in ["Draft", "Ready"] {
    records.push(
      discovery_record(
        "{\"RevisionRecorded\":{\{revision},\"status\":\"\{status}\"}}",
        [("event", "RevisionRecorded"), ("revision status", status)],
      ),
    )
  }
  records.push(
    shared_record("{\"ReadyRevisionPublished\":{\{revision}}}", [
      ("exported fact", "ReadyRevisionPublished"),
    ]),
  )

  // The records of the links, private and shared.
  let effort = "\{name_project},\"effort_id\":\"push-q3\",\"effort_kind\":\"Epic\""
  let pull_request = "\{name_project},\"forge\":\"github.com\",\"repository\":\"acme/search\",\"number\":7"
  let release = "\{name_project},\"forge\":\"github.com\",\"repository\":\"acme/search\",\"tag\":\"v1.0.0\""
  let work = "{\"WorkItem\":{\{name_project},\"work_item_id\":\"bead-1\"}}"
  let add_links = (
    private_name : String,
    shared_name : String,
    body : String,
    names : Array[(String, String)],
  ) => {
    let body = "{\"fact_id\":\"f-5\",\{body},\{name_provenance}}"
    records.push(
      link_record(
        "{\"\{private_name}\":\{body}}",
        [("link event", private_name), ..names],
      ),
    )
    records.push(
      shared_record(
        "{\"\{shared_name}\":\{body}}",
        [("exported fact", shared_name), ..names],
      ),
    )
  }
  add_links(
    "EffortRegistered",
    "EffortPublished",
    "\{effort},\"title\":\"Push\"",
    [],
  )
  for
    entity in [
      ("Effort", effort),
      (
        "DiscoveryRevision",
        "\{name_project},\"discovery_id\":\"offline-search\",\"revision\":1",
      ),
      ("LiveRun", "\{name_project},\"run_id\":\"run-1\""),
      ("PullRequest", pull_request),
      ("Release", release),
      ("Artifact", "\{name_project},\"source\":\"ci\",\"source_ref\":\"a/b\""),
      ("Milestone", "\{name_project},\"milestone_id\":\"beta\""),
    ] {
    let (name, fields) = entity
    add_links(
      "LinkAdded",
      "LinkAddedPublished",
      "\"link_id\":\"l-1\",\"from_ref\":\{work},\"to_ref\":{\"\{name}\":{\{fields}}},\"relation\":\"ContributesTo\"",
      [("entity reference", "WorkItem"), ("entity reference", name)],
    )
  }
  for
    relation in [
      "ContributesTo", "DeliversRevision", "ExecutesFor", "ProducesArtifact", "FeedbackFrom",
      "Corrects",
    ] {
    add_links(
      "LinkAdded",
      "LinkAddedPublished",
      "\"link_id\":\"l-1\",\"from_ref\":\{work},\"to_ref\":\{work},\"relation\":\"\{relation}\"",
      [("link relation", relation)],
    )
  }
  add_links("LinkRemoved", "LinkRemovedPublished", "\"link_id\":\"l-1\"", [])
  let add_observation = (
    name : String,
    fields : String,
    names : Array[(String, String)],
  ) => {
    add_links(
      "ObservationRecorded",
      "ObservationPublished",
      "\"observation\":{\"\{name}\":{\{fields}}}",
      [("observation", name), ..names],
    )
  }
  for state in ["Open", "Merged", "ClosedUnmerged"] {
    add_observation(
      "PullRequestStateObserved",
      "\"pr\":{\{pull_request}},\"state\":\"\{state}\",\"authoritative\":true",
      [("pull request state", state)],
    )
  }
  for outcome in ["Running", "Succeeded", "Failed", "Cancelled", "Unknown"] {
    add_observation(
      "RunOutcomeObserved",
      "\"run\":{\{name_project},\"run_id\":\"run-1\"},\"outcome\":\"\{outcome}\"",
      [("run outcome", outcome)],
    )
  }
  add_observation("ReleasePublished", "\"release\":{\{release}}", [])
  for status in ["Unknown", "Achieved", "PartiallyAchieved", "NotAchieved"] {
    add_observation(
      "OutcomeAssessed",
      "\"subject\":\{work},\"status\":\"\{status}\",\"summary\":\"Each condition is true\"",
      [("goal outcome", status), ("entity reference", "WorkItem")],
    )
  }
  add_observation(
    "ReleaseFeedbackRecorded",
    "\"release\":{\{release}},\"origin_discovery\":\"a\",\"origin_revision\":1,\"followup_discovery\":\"b\",\"summary\":\"Slow\"",
    [],
  )
  for
    resolution in [
      ("Superseded", "\"Superseded\""),
      ("Retracted", "\"Retracted\""),
      ("Disputed", "{\"Disputed\":{\"authoritative_fact\":\"f-1\"}}"),
    ] {
    let (name, value) = resolution
    add_links(
      "FactCorrected",
      "FactCorrectedPublished",
      "\"corrects_fact\":\"f-1\",\"resolution\":\{value}",
      [("correction resolution", name)],
    )
  }

  // The records of the archived runs. They are only private.
  let subject = "\"subject\":{\"Discovery\":{\"discovery_id\":\"offline-search\"}}"
  let journal = "{\"GitJournal\":{\"branch\":\"mission-control-ledger\",\"commit_id\":\"\{"c".repeat(40)}\",\"stream_id\":\"links\",\"version\":\"1\",\"digest\":\"\{digest}\"}}"
  let copy = "{\"RetainedArchiveCopy\":{\"location\":\"archive/a\",\"digest\":\"\{digest}\",\"verified_at\":\"1700000000000\"}}"
  for
    disposition in [
      "Delivered", "Withdrawn", "Deferred", "Cancelled", "Superseded",
    ] {
    records.push(
      retention_record(
        "{\"CompletionRecorded\":{\"fact_id\":\"f-6\",\{subject},\"disposition\":\"\{disposition}\",\{name_source}}}",
        [
          ("retention event", "CompletionRecorded"),
          ("retention subject", "Discovery"),
          ("disposition", disposition),
        ],
      ),
    )
  }
  for name in ["RetentionHoldPlaced", "RetentionHoldReleased"] {
    records.push(
      retention_record(
        "{\"\{name}\":{\"fact_id\":\"f-7\",\"hold_id\":\"h-1\",\"subject\":{\"Effort\":{\"effort_id\":\"push-q3\"}},\{name_source}}}",
        [("retention event", name), ("retention subject", "Effort")],
      ),
    )
  }
  for detail in ["SummaryOnly", "LocalAttemptDetail", "LocalDetailMirror"] {
    records.push(
      retention_record(
        "{\"LocalDetailCompacted\":{\"fact_id\":\"f-8\",\"archive_id\":\"a-1\",\{subject},\"detail_class\":\"\{detail}\",\"removed_items\":[],\"verified_sources\":[\{journal},\{copy}],\"compacted_at\":\"1700000000000\"}}",
        [
          ("retention event", "LocalDetailCompacted"),
          ("detail class", detail),
          ("retained source", "GitJournal"),
          ("retained source", "RetainedArchiveCopy"),
        ],
      ),
    )
  }
  records.push(
    retention_record(
      "{\"LocalDetailRestored\":{\"fact_id\":\"f-9\",\"archive_id\":\"a-1\",\{subject},\"restored_attempts_count\":0,\"verified_source\":\{copy},\"restored_at\":\"1700000000000\"}}",
      [
        ("retention event", "LocalDetailRestored"),
        ("retained source", "RetainedArchiveCopy"),
      ],
    ),
  )
  for
    labels in [
      (
        "Private", "Archived", "Achieved", "{\"LocalStream\":{\"stream\":\"g_links\",\"sequence\":\"3\"}}",
        "LocalStream",
      ),
      (
        "Published", "LocallyCompacted", "NotAchieved", "{\"PublishedStream\":{\"stream_id\":\"wf/links\",\"version\":\"2\",\"digest\":\"sha256:0000000000000000000000000000000000000000000000000000000000000000\"}}",
        "PublishedStream",
      ),
    ] {
    let (scope, stage, status, prefix_json, prefix_name) = labels
    let outcome = "{\"fact_id\":\"f-1\",\"status\":\"\{status}\",\"summary\":\"Good\",\"producer\":\"pm:alex\",\"observed_at\":\"1700000000000\"}"
    records.push(
      retention_record(
        "{\"WorkArchived\":{\"fact_id\":\"f-10\",\"summary\":{\"archive_schema_version\":1,\"archive_id\":\"a-1\",\{name_project},\{subject},\"scope\":\"\{scope}\",\"stage\":\"\{stage}\",\"disposition\":\"Delivered\",\"title\":\"Offline search\",\"rationale\":\"Done\",\"source_refs\":[],\"revision_links\":[],\"workflow_digests\":[],\"evidence_refs\":[],\"decision_fact_ids\":[],\"distinct_pull_requests\":[],\"distinct_runs\":[],\"distinct_work_items\":[],\"distinct_releases\":[],\"outcomes\":[\{outcome}],\"missing_evidence\":[],\"distinct_work_count\":0,\"distinct_artifact_count\":0,\"covered_prefixes\":[\{prefix_json}],\"projection_schema_version\":1,\"retained_sources\":[\{journal}],\"summary_digest\":\"\{digest}\",\"sealed_at\":\"1700000000000\"}}}",
        [
          ("retention event", "WorkArchived"),
          ("retention subject", "Discovery"),
          ("report scope", scope),
          ("retention stage", stage),
          ("disposition", "Delivered"),
          ("goal outcome", status),
          ("stream progress", prefix_name),
          ("retained source", "GitJournal"),
        ],
      ),
    )
  }
  records
}

///|
/// The fault of a record, or `None` when the record is good.
fn NamedRecord::fault(
  self : NamedRecord,
  text : String,
) -> @workflow_ledger.LedgerCodecError? raise {
  let json = @json.parse(text)
  (self.read)(json) catch {
    err => return Some(err)
  }
  None
}

///|
test "each record with the names of this version is readable" {
  for record in records_with_each_name() {
    if record.fault(record.text) is Some(fault) {
      fail("\{fault.message()}\n\{record.text}")
    }
  }
}

///|
test "an unknown name is possibly of a newer version, and a wrong value is damage" {
  for record in records_with_each_name() {
    for entry in record.names {
      let (what, name) = entry
      let old = "\"\{name}\""
      assert_true(record.text.contains(old), msg=name)

      // Nobody can know if a newer version wrote a name or if a letter is
      // damaged. The safe answer is the same for each name.
      for other in ["\{name}Too", name.to_lower(), "Sprint Goal"] {
        let newer = record.text.replace(old~, new="\"\{other}\"")
        assert_eq(record.fault(newer), Some(UnknownName(what~, name=other)))
      }

      // A case with content has its name as a key, and a label is a value.
      let wrong_values : Array[(String, String)] = if record.text.contains(
          "\{old}:",
        ) {
        [(old, "\"\""), ("\{old}:", "\{old}:7,\"other\":")]
      } else {
        [(old, "\"\""), (old, "7"), (old, "null"), (old, "[\{old}]")]
      }
      for wrong in wrong_values {
        let damaged = record.text.replace(old=wrong.0, new=wrong.1)
        let fault = record.fault(damaged)
        assert_true(fault is Some(MalformedEnvelope(..)), msg=damaged)
      }
    }
  }
}

///|
test "the name of a new event comes before its content" {
  let events : ReadOnlyArray[String] = [
    "{\"SprintGoalRecorded\":{\"goal\":\"ship\"}}", "{\"SprintGoalRecorded\":7}",
    "\"SprintGoalRecorded\"",
  ]
  let readers : ReadOnlyArray[
    (String, (Json) -> Unit raise @workflow_ledger.LedgerCodecError),
  ] = [
    ("event", json => ignore(@workflow_ledger.decode_event_json(json))),
    (
      "link event",
      json => ignore(@workflow_ledger.decode_link_event_json(json)),
    ),
    (
      "retention event",
      json => ignore(@workflow_ledger.decode_retention_event(json)),
    ),
  ]
  for reader in readers {
    let (what, read) = reader
    for event in events {
      let record = NamedRecord::{ read, text: "", names: [], }
      assert_eq(
        record.fault("{\"schema_version\":1,\"event\":\{event}}"),
        Some(UnknownName(what~, name="SprintGoalRecorded")),
      )
    }
  }
}

///|
test "a version below 1 is damage and not a newer version" {
  for record in records_with_each_name() {
    let newer = record.text.replace(
      old="\"schema_version\":1",
      new="\"schema_version\":2",
    )
    assert_eq(
      record.fault(newer),
      Some(UnsupportedSchemaVersion(found=2, supported=1)),
    )
    for wrong in ["0", "-1", "1.5", "null", "\"1\""] {
      let damaged = record.text.replace(
        old="\"schema_version\":1",
        new="\"schema_version\":\{wrong}",
      )
      assert_true(
        record.fault(damaged) is Some(MalformedEnvelope(..)),
        msg=damaged,
      )
    }
  }
}

///|
test "a known name with no content is damage" {
  let readers : ReadOnlyArray[
    (String, (Json) -> Unit raise @workflow_ledger.LedgerCodecError),
  ] = [
    (
      "DiscoveryRecorded",
      json => ignore(@workflow_ledger.decode_event_json(json)),
    ),
    ("LinkAdded", json => ignore(@workflow_ledger.decode_link_event_json(json))),
    (
      "WorkArchived",
      json => ignore(@workflow_ledger.decode_retention_event(json)),
    ),
  ]
  for reader in readers {
    let (name, read) = reader
    for event in ["\"\{name}\"", "{\"\{name}\":7}", "{\"\{name}\":{}}"] {
      let record = NamedRecord::{ read, text: "", names: [], }
      let fault = record.fault("{\"schema_version\":1,\"event\":\{event}}")
      assert_true(fault is Some(MalformedEnvelope(..)), msg=event)
    }
  }
}
