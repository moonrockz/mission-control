///|
fn version(text : String) -> @output.RecordVersion {
  @output.RecordVersion::RecordVersion(text) catch {
    _ => panic()
  }
}

///|
fn refusal(text : String) -> @output.LineError? {
  try @output.Line::parse(text) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
}

///|
fn sample_finding() -> @output.Record {
  Finding({
    severity: Error,
    rule: @knowledge.RuleName::RuleName("decision-needs-owner") catch {
      _ => panic()
    },
    subject: Document(
      @okf.BundleLabel::BundleLabel("design") catch {
        _ => panic()
      },
      @okf.BundlePath::BundlePath("/decisions/0001.md") catch {
        _ => panic()
      },
    ),
    line: Some(1),
    message: "The decision has no owner.",
    hint: None,
  })
}

///|
test "a line writes v first, then the record key" {
  let line = @output.Line::Line(sample_finding())
  inspect(
    line.to_text(),
    content=(
      #|{"v":"0.1.0","finding":{"severity":"error","rule":"decision-needs-owner","subject":"document","bundle":"design","path":"/decisions/0001.md","line":1,"message":"The decision has no owner."}}
    ),
  )
  let summary = @output.Line::Line(
    Summary({
      errors: count(1),
      warnings: count(0),
      info: count(2),
      fails: true,
      checked: count(4),
    }),
  )
  inspect(
    summary.to_text(),
    content=(
      #|{"v":"0.1.0","summary":{"errors":1,"warnings":0,"info":2,"fails":true,"checked":4}}
    ),
  )
}

///|
fn address() -> @core.ServerAddress {
  @core.ServerAddress("http://127.0.0.1:3093") catch {
    _ => panic()
  }
}

///|
test "a record refuses an address that no server has" {
  for
    record in [
      "{\"v\":\"0.1.0\",\"web.ready\":{\"instance\":\"dev\",\"version\":\"0.5.0\",\"address\":\"\",\"link\":\"x\"}}",
      "{\"v\":\"0.1.0\",\"desktop.started\":{\"instance\":\"dev\",\"version\":\"0.5.0\",\"address\":\"http://example.com\"}}",
      "{\"v\":\"0.1.0\",\"server.status\":{\"instance\":\"dev\",\"version\":\"0.5.0\",\"address\":\"127.0.0.1:3093\",\"views\":2}}",
    ] {
    guard refusal(record) is Some(InvalidField(_, "address", problem)) else {
      fail("no refusal of the address: \{record}")
    }
    assert_true(problem.has_suffix("is not the address of a server"))
  }
}

///|
fn ready(project? : @app.ProjectId) -> @output.Record {
  WebReady({
    instance: @app.InstanceName::dev(),
    version: @contracts.Version::Version("0.5.0") catch {
      _ => panic()
    },
    address: address(),
    link: "http://127.0.0.1:3093/?access_token=x",
    project,
  })
}

///|
let sample_project_urn : String = "urn:mc:proj:docs-01234567"

///|
let sample_workspace_urn : String = "urn:mc:ws:docs-89abcdef"

///|
fn project_id() -> @app.ProjectId {
  @app.ProjectId(sample_project_urn) catch {
    _ => panic()
  }
}

///|
fn workspace_id() -> @app.WorkspaceId {
  @app.WorkspaceId(sample_workspace_urn) catch {
    _ => panic()
  }
}

///|
test "the lines of the launch commands" {
  let dev = @app.InstanceName::dev()
  let version = @contracts.Version::Version("0.5.0")
  let text = record => @output.Line(record).to_text()
  inspect(
    text(ready(project=project_id())),
    content=(
      #|{"v":"0.1.0","web.ready":{"instance":"dev","version":"0.5.0","address":"http://127.0.0.1:3093","link":"http://127.0.0.1:3093/?access_token=x","project":"urn:mc:proj:docs-01234567"}}
    ),
  )
  inspect(
    text(ready()),
    content=(
      #|{"v":"0.1.0","web.ready":{"instance":"dev","version":"0.5.0","address":"http://127.0.0.1:3093","link":"http://127.0.0.1:3093/?access_token=x"}}
    ),
  )
  inspect(
    text(
      DesktopStarted({
        instance: dev,
        version,
        address: address(),
        project: Some(project_id()),
      }),
    ),
    content=(
      #|{"v":"0.1.0","desktop.started":{"instance":"dev","version":"0.5.0","address":"http://127.0.0.1:3093","project":"urn:mc:proj:docs-01234567"}}
    ),
  )
  inspect(
    text(
      DesktopStarted({
        instance: dev,
        version,
        address: address(),
        project: None,
      }),
    ),
    content=(
      #|{"v":"0.1.0","desktop.started":{"instance":"dev","version":"0.5.0","address":"http://127.0.0.1:3093"}}
    ),
  )
  inspect(
    text(
      DesktopInstalled({
        instance: dev,
        version: Some(version),
        program: "/apps/dev/mission-control",
        changed: true,
        replaced: Some(@contracts.Version::Version("0.4.0")),
      }),
    ),
    content=(
      #|{"v":"0.1.0","desktop.installed":{"instance":"dev","version":"0.5.0","program":"/apps/dev/mission-control","changed":true,"replaced":"0.4.0"}}
    ),
  )
  inspect(
    text(
      DesktopInstalled({
        instance: dev,
        version: None,
        program: "/apps/dev/mission-control",
        changed: false,
        replaced: None,
      }),
    ),
    content=(
      #|{"v":"0.1.0","desktop.installed":{"instance":"dev","program":"/apps/dev/mission-control","changed":false}}
    ),
  )
  inspect(
    text(
      ServerStatus({
        instance: dev,
        version,
        address: address(),
        views: count(2),
      }),
    ),
    content=(
      #|{"v":"0.1.0","server.status":{"instance":"dev","version":"0.5.0","address":"http://127.0.0.1:3093","views":2}}
    ),
  )
  inspect(
    text(ServerStopped({ instance: dev, was_running: false, })),
    content=(
      #|{"v":"0.1.0","server.stopped":{"instance":"dev","was_running":false}}
    ),
  )
}

///|
test "a launch line with a value that breaks a rule is refused" {
  for
    item in [
      (
        (
          #|{"v":"0.1.0","server.stopped":{"instance":"../x","was_running":true}}
        ),
        "instance",
      ),
      (
        (
          #|{"v":"0.1.0","server.status":{"instance":"dev","version":"0.5","address":"http://127.0.0.1:3093","views":0}}
        ),
        "version",
      ),
      (
        (
          #|{"v":"0.1.0","server.status":{"instance":"dev","version":"0.5.0","address":"http://127.0.0.1:3093","views":-1}}
        ),
        "views",
      ),
      (
        (
          #|{"v":"0.1.0","web.ready":{"instance":"dev","version":"0.5.0","address":"http://127.0.0.1:3093","link":"b","project":"bad"}}
        ),
        "project",
      ),
      (
        (
          #|{"v":"0.1.0","desktop.started":{"instance":"Dev","version":"0.5.0","address":"http://127.0.0.1:3093"}}
        ),
        "instance",
      ),
      (
        (
          #|{"v":"0.1.0","desktop.started":{"instance":"dev","version":"0.5.0","address":"http://127.0.0.1:3093","project":"bad"}}
        ),
        "project",
      ),
      (
        (
          #|{"v":"0.1.0","desktop.installed":{"instance":"dev","version":"0.5","program":"/a","changed":true}}
        ),
        "version",
      ),
      (
        (
          #|{"v":"0.1.0","desktop.installed":{"instance":"dev","program":"/a","changed":true,"replaced":"x"}}
        ),
        "replaced",
      ),
    ] {
    let (text, field) = item
    guard refusal(text) is Some(InvalidField(_, name, _)) else {
      fail("no refusal: \{text}")
    }
    assert_eq(name, field)
  }
}

///|
fn project_record(opened? : Int64) -> @output.Record {
  let time = millis => @app.UnixMillis(millis) catch { _ => panic() }
  Project({
    id: project_id(),
    title: @app.ProjectTitle("Docs") catch {
      _ => panic()
    },
    caption: if opened is None {
      None
    } else {
      Some(@app.ProjectCaption("Team docs") catch { _ => panic() })
    },
    name: "docs",
    backend: @app.BackendId::folder(),
    path: "C:\\work\\docs",
    folder: if opened is None {
      Missing
    } else {
      Present
    },
    added: time(1764756672345L),
    opened: opened.map(time),
  })
}

///|
test "the lines of the project and workspace commands" {
  let text = record => @output.Line(record).to_text()
  inspect(
    text(project_record(opened=1764756673000L)),
    content=(
      #|{"v":"0.2.0","project":{"id":"urn:mc:proj:docs-01234567","title":"Docs","caption":"Team docs","name":"docs","backend":"folder","path":"C:\\work\\docs","folder":"Present","added":"2025-12-03T10:11:12.345Z","opened":"2025-12-03T10:11:13.000Z"}}
    ),
  )
  inspect(
    text(project_record()),
    content=(
      #|{"v":"0.2.0","project":{"id":"urn:mc:proj:docs-01234567","title":"Docs","name":"docs","backend":"folder","path":"C:\\work\\docs","folder":"Missing","added":"2025-12-03T10:11:12.345Z"}}
    ),
  )
  inspect(
    text(
      ProjectRemoved({ id: project_id(), name: "docs", path: "/work/docs", }),
    ),
    content=(
      #|{"v":"0.1.0","project.removed":{"id":"urn:mc:proj:docs-01234567","name":"docs","path":"/work/docs"}}
    ),
  )
  let ws : @output.Record = Workspace({
    id: workspace_id(),
    project: project_id(),
    name: @app.WorkspaceName("docs"),
    backend: @app.BackendId::git(),
    folder: Present,
    position: OnLine(
      line=@app.LineName("main"),
      revision=@app.RevisionId("0123456789abcdef0123456789abcdef01234567"),
    ),
    path: "/work/docs",
    opened: Some(@app.UnixMillis(1764756673000L)),
    is_default: true,
  })
  inspect(
    text(ws),
    content=(
      #|{"v":"0.2.0","workspace":{"id":"urn:mc:ws:docs-89abcdef","project":"urn:mc:proj:docs-01234567","name":"docs","backend":"git","folder":"Present","position":{"OnLine":{"line":"main","revision":"0123456789abcdef0123456789abcdef01234567"}},"path":"/work/docs","opened":"2025-12-03T10:11:13.000Z","default":true}}
    ),
  )
  assert_eq(@output.Line::parse(text(ws)).record(), ws)
}

///|
test "a project or workspace line with a value that breaks a rule is refused" {
  for
    item in [
      (
        (
          #|{"v":"0.2.0","project":{"id":"bad","title":"A","name":"a","backend":"folder","path":"/a","folder":"Present","added":"2025-12-03T10:11:12Z"}}
        ),
        "id",
      ),
      (
        (
          #|{"v":"0.2.0","project":{"id":"urn:mc:proj:a-01234567","title":"   ","name":"a","backend":"folder","path":"/a","folder":"Present","added":"2025-12-03T10:11:12Z"}}
        ),
        "title",
      ),
      (
        (
          #|{"v":"0.2.0","project":{"id":"urn:mc:proj:a-01234567","title":"A","name":"a","backend":"folder","path":"/a","folder":"gone","added":"2025-12-03T10:11:12Z"}}
        ),
        "folder",
      ),
      (
        (
          #|{"v":"0.2.0","project":{"id":"urn:mc:proj:a-01234567","title":"A","name":"a","backend":"folder","path":"/a","folder":"present","added":"2025-12-03T10:11:12Z"}}
        ),
        "folder",
      ),
      (
        (
          #|{"v":"0.2.0","project":{"id":"urn:mc:proj:a-01234567","title":"A","name":"a","backend":"folder","path":"/a","folder":"Present"}}
        ),
        "added",
      ),
      (
        (
          #|{"v":"0.2.0","project":{"id":"urn:mc:proj:a-01234567","title":"A","name":"a","backend":"folder","path":"/a","folder":"Present","added":"1969-12-31T23:59:59Z"}}
        ),
        "added",
      ),
      (
        (
          #|{"v":"0.2.0","project":{"id":"urn:mc:proj:a-01234567","title":"A","name":"a","backend":"folder","path":"/a","folder":"Present","added":"2025-12-03T10:11:12Z","opened":"now"}}
        ),
        "opened",
      ),
      (
        (
          #|{"v":"0.1.0","project.removed":{"id":"bad","name":"a","path":"/a"}}
        ),
        "id",
      ),
      (
        (
          #|{"v":"0.2.0","workspace":{"id":"bad","project":"urn:mc:proj:a-01234567","name":"a","backend":"folder","folder":"Present","position":"Unversioned","path":"/a","default":true}}
        ),
        "id",
      ),
      (
        (
          #|{"v":"0.2.0","workspace":{"id":"urn:mc:ws:a-01234567","project":"urn:mc:proj:a-01234567","name":"a","backend":"folder","folder":"Present","position":{"kind":"unversioned"},"path":"/a","default":true}}
        ),
        "position",
      ),
      (
        (
          #|{"v":"0.2.0","workspace":{"id":"urn:mc:ws:a-01234567","project":"urn:mc:proj:a-01234567","name":"a","backend":"folder","folder":"Present","position":{"kind":"nope"},"path":"/a","default":true}}
        ),
        "position",
      ),
    ] {
    let (text, field) = item
    guard refusal(text) is Some(InvalidField(_, name, _)) else {
      fail("no refusal: \{text}")
    }
    assert_eq(name, field)
  }
  assert_eq(
    refusal(
      (
        #|{"v":"0.1.0","project":{"id":"urn:mc:proj:a-01234567","title":"A","name":"a","backend":"folder","path":"/a","folder":"present","added":"2025-12-03T10:11:12Z"}}
      ),
    ),
    Some(UnsupportedVersion(ProjectType, version("0.1.0"))),
  )
  assert_eq(
    refusal(
      (
        #|{"v":"0.1.0","workspace":{"id":"urn:mc:ws:a-01234567","project":"urn:mc:proj:a-01234567","name":"a","backend":"folder","folder":"present","position":{"kind":"unversioned"},"path":"/a","default":true}}
      ),
    ),
    Some(UnsupportedVersion(WorkspaceType, version("0.1.0"))),
  )
}

///|
/// Release v0.14.0 writes these record types on the line 0.1 (design REC-10).
/// The reader refuses a line of that line in the old form and in the wrapper
/// form, before it reads a field.
test "a delivery or product line of the line 0.1 is refused" {
  // Each case that the reader does not refuse with the expected error.
  let wrong : Array[(String, @output.LineError?)] = []
  for
    item in [
      (
        (
          #|{"v":"0.1.0","delivery.run":{"project":"urn:mc:proj:docs-01234567","name":"extensions-wave-a","kind":"campaign","health":"off_plan","branch":"campaign/extensions-wave-a","tasks":[{"change":"add-a","ticked":4,"total":100},{"change":"add-b","ticked":3,"total":28}],"size":{"commits":12,"requirement_lines":400,"delivery_lines":900,"commits_after_delivery":6,"requirement_lines_after_delivery":237},"last_commit_at":"2025-12-03T10:11:12.345Z","pull_request":{"state":"open","number":121,"title":"Extensions wave A","draft":true,"url":"https://github.com/acme/payments/pull/121"}}}
        ),
        @output.RecordType::DeliveryRunType,
      ),
      (
        (
          #|{"v":"0.1.0","delivery.run":{"project":"urn:mc:proj:docs-01234567","name":"add-factory-situation-ledger","kind":"Change","health":"Stuck","tasks":[{"change":"add-factory-situation-ledger","ticked":13,"total":13}],"last_commit_at":"2025-12-03T10:11:12.345Z","pull_request":{"Unknown":"gh is not installed"}}}
        ),
        DeliveryRunType,
      ),
      (
        (
          #|{"v":"0.1.0","delivery.parked_run":{"project":"urn:mc:proj:docs-01234567","name":"feat/old","branch":"feat/old","last_commit_at":"2026-11-27T10:00:00.000Z","reason":"merged","merged_pull_request":96}}
        ),
        DeliveryParkedRunType,
      ),
      (
        (
          #|{"v":"0.1.0","delivery.parked_run":{"project":"urn:mc:proj:docs-01234567","name":"feat/old","branch":"feat/old","last_commit_at":"2026-11-27T10:00:00.000Z","reason":{"Merged":96}}}
        ),
        DeliveryParkedRunType,
      ),
      (
        (
          #|{"v":"0.1.0","product":{"project":"urn:mc:proj:demo-01234567","workspace":"urn:mc:ws:demo-01234567","kind":"component","title":"payments-api","description":"","bundle_label":"kb/pay","document_path":"/component.md","member_products":[],"attributes":[],"charter":{"status":"missing"},"requirements":[],"connections":[],"components":[],"problem_count":0}}
        ),
        ProductType,
      ),
      (
        (
          #|{"v":"0.1.0","product":{"project":"urn:mc:proj:demo-01234567","workspace":"urn:mc:ws:demo-01234567","kind":"Component","title":"payments-api","description":"","bundle_label":"kb/pay","document_path":"/component.md","member_products":[],"attributes":[],"charter":"Missing","requirements":[],"connections":[],"components":[],"problem_count":0}}
        ),
        ProductType,
      ),
    ] {
    let (text, record_type) = item
    let got = refusal(text)
    if got != Some(UnsupportedVersion(record_type, version("0.1.0"))) {
      wrong.push((text, got))
    }
  }
  assert_eq(wrong, [])
}

///|
test "the text of a time is RFC 3339 in UTC" {
  for
    item in [
      (0L, "1970-01-01T00:00:00.000Z"),
      (951827696007L, "2000-02-29T12:34:56.007Z"),
      (4102444799999L, "2099-12-31T23:59:59.999Z"),
    ] {
    assert_eq(@output.time_text(@app.UnixMillis(item.0)), item.1)
  }
}

///|
test "a written line reads back as the same line" {
  let line = @output.Line::Line(sample_finding())
  assert_eq(@output.Line::parse(line.to_text()), line)
  assert_eq(
    @output.Line::parse(line.to_text()).record().document() is Some(_),
    true,
  )
}

///|
test "every record type is at its version" {
  for t in @output.record_types {
    let expected = match t {
      PlanningMilestoneType => "0.1.1"
      ProjectType
      | WorkspaceType
      | DeliveryRunType
      | DeliveryParkedRunType
      | ProductType
      | ProductCapabilityType
      | ProductPolicyBaselineType => "0.2.0"
      WorkspaceSourceType | WorkspaceSourceProblemType => "0.3.0"
      _ => "0.1.0"
    }
    inspect(t.version(), content=expected)
    assert_eq(@output.RecordType::of_key(t.key()), Some(t))
  }
  assert_true(@output.RecordType::of_key("nope") is None)
}

///|
test "no record type uses a reserved key" {
  for t in @output.record_types {
    assert_false(@output.reserved_keys.contains(t.key()))
  }
}

///|
test "compatibility: same major part, and before 1.0.0 the same minor part" {
  let v010 = version("0.1.0")
  assert_eq(v010.reads(version("0.1.0")), Compatible)
  assert_eq(v010.reads(version("0.1.3")), Compatible)
  assert_eq(v010.reads(version("0.2.0")), Incompatible)
  assert_eq(v010.reads(version("0.0.9")), Incompatible)
  assert_eq(v010.reads(version("1.0.0")), Incompatible)
  let v100 = version("1.0.0")
  assert_eq(v100.reads(version("1.4.2")), Compatible)
  assert_eq(v100.reads(version("2.0.0")), Incompatible)
  assert_eq(v100.reads(version("0.9.0")), Incompatible)
  inspect(v010.line_name(), content="0.1")
  inspect(version("2.3.4").line_name(), content="2")
}

///|
test "a newer patch reads and ignores unknown fields and reserved keys" {
  let line = @output.Line::parse(
    (
      #|{"v":"0.1.3","seq":7,"src":"kb.validate","error":{"message":"m","column":3}}
    ),
  )
  inspect(line.version(), content="0.1.3")
  assert_eq(
    line.record(),
    Error({ message: "m", path: None, partial_sync_failure: None, }),
  )
}

///|
test "line errors" {
  assert_true(refusal("not json") is Some(NotJson(_)))
  assert_eq(refusal("[1]"), Some(NotObject))
  assert_eq(refusal("{\"v\":\"0.1.0\",\"seq\":1}"), Some(NoRecordKey))
  assert_eq(
    refusal("{\"v\":\"0.1.0\",\"finding\":{},\"summary\":{}}"),
    Some(SeveralRecordKeys(["finding", "summary"])),
  )
  assert_eq(
    refusal("{\"v\":\"0.1.0\",\"nope\":{}}"),
    Some(UnknownRecordType("nope")),
  )
  assert_eq(refusal("{\"error\":{\"message\":\"m\"}}"), Some(MissingVersion))
  assert_eq(
    refusal("{\"v\":\"1\",\"error\":{\"message\":\"m\"}}"),
    Some(InvalidVersion("1")),
  )
  assert_eq(
    refusal("{\"v\":\"0.2.0\",\"error\":{\"message\":\"m\"}}"),
    Some(UnsupportedVersion(ErrorType, version("0.2.0"))),
  )
  assert_eq(
    refusal("{\"v\":\"0.1.0\",\"error\":[]}"),
    Some(InvalidField(ErrorType, "error", "is not an object")),
  )
  assert_eq(
    refusal("{\"v\":\"0.1.0\",\"error\":{}}"),
    Some(InvalidField(ErrorType, "message", "is missing")),
  )
  assert_eq(
    refusal(
      "{\"v\":\"0.1.0\",\"summary\":{\"errors\":1.5,\"warnings\":0,\"info\":0,\"fails\":true,\"checked\":1}}",
    ),
    Some(InvalidField(SummaryType, "errors", "is not an integer")),
  )
  assert_eq(
    refusal(
      "{\"v\":\"0.1.0\",\"finding\":{\"severity\":\"loud\",\"rule\":\"r\",\"subject\":\"config\",\"message\":\"m\"}}",
    ),
    Some(
      InvalidField(FindingType, "severity", "`loud` is not error, warn or info"),
    ),
  )
  assert_eq(
    refusal(
      "{\"v\":\"0.1.0\",\"finding\":{\"severity\":\"warn\",\"rule\":\"Bad_Name\",\"subject\":\"config\",\"message\":\"m\"}}",
    ),
    Some(InvalidField(FindingType, "rule", "`Bad_Name` is not a rule name")),
  )
}

///|
test "test records pass only without missing and unexpected findings" {
  let expected : @output.ExpectedFinding = {
    rule: @knowledge.RuleName::RuleName("decision-needs-owner") catch {
      _ => panic()
    },
    path: @okf.BundlePath::BundlePath("/d.md") catch {
      _ => panic()
    },
    line: None,
  }
  let passing : @output.TestRecord = {
    pack: "p.yaml",
    fixture: "f",
    missing: [],
    unexpected: [],
    error: None,
  }
  assert_true(passing.passed())
  let failing = { ..passing, unexpected: [expected], }
  assert_false(failing.passed())
  let line = @output.Line::Line(Test(failing))
  assert_true(line.to_text().contains("\"passed\":false"))
  assert_eq(@output.Line::parse(line.to_text()), line)
}

///|
fn count(n : Int32) -> @output.Count {
  @output.Count::Count(n) catch {
    _ => panic()
  }
}

///|
test "a count is 0 or more" {
  assert_eq(count(0).to_int(), 0)
  let refused = try @output.Count::Count(-1) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(refused, Some(NegativeCount(-1)))
  assert_eq(
    refusal(
      "{\"v\":\"0.1.0\",\"summary\":{\"errors\":-1,\"warnings\":0,\"info\":0,\"fails\":true,\"checked\":1}}",
    ),
    Some(InvalidField(SummaryType, "errors", "is less than 0")),
  )
}

///|
test "a discovery limit record uses wrapper form and refuses legacy encodings" {
  assert_eq(
    refusal(
      (
        #|{"v":"0.2.0","workspace.source.problem":{"workspace":"urn:mc:ws:payments-a1b2c3d4","kind":"discovery_limit_reached","strategy":"okf-scan","container":"workspace","limit":32,"limit_kind":"depth"}}
      ),
    ),
    Some(UnsupportedVersion(WorkspaceSourceProblemType, version("0.2.0"))),
  )
  let legacy_flat = refusal(
    (
      #|{"v":"0.3.0","workspace.source.problem":{"workspace":"urn:mc:ws:payments-a1b2c3d4","kind":"discovery_limit_reached","strategy":"okf-scan","container":"workspace","limit":32,"limit_kind":"depth"}}
    ),
  )
  assert_true(legacy_flat is Some(InvalidField(_, "problem", _)))
  let missing_limit = refusal(
    (
      #|{"v":"0.3.0","workspace.source.problem":{"workspace":"urn:mc:ws:payments-a1b2c3d4","problem":{"DiscoveryLimitReached":{"strategy":"okf-scan","container":"Workspace"}}}}
    ),
  )
  assert_true(missing_limit is Some(InvalidField(_, "problem", _)))
  let unknown_limit = refusal(
    (
      #|{"v":"0.3.0","workspace.source.problem":{"workspace":"urn:mc:ws:payments-a1b2c3d4","problem":{"DiscoveryLimitReached":{"strategy":"okf-scan","container":"Workspace","limit":{"Files":32}}}}}
    ),
  )
  assert_true(unknown_limit is Some(InvalidField(_, "problem", _)))
  let legacy_limit = refusal(
    (
      #|{"v":"0.3.0","workspace.source.problem":{"workspace":"urn:mc:ws:payments-a1b2c3d4","problem":{"DiscoveryLimitReached":{"strategy":"okf-scan","container":"Workspace","limit":32,"limit_kind":"depth"}}}}
    ),
  )
  assert_true(legacy_limit is Some(InvalidField(_, "problem", _)))
  let line = @output.Line::parse(
    (
      #|{"v":"0.3.0","workspace.source.problem":{"workspace":"urn:mc:ws:payments-a1b2c3d4","problem":{"DiscoveryLimitReached":{"strategy":"okf-scan","container":"Workspace","limit":{"Depth":32}}}}}
    ),
  )
  guard line.record() is WorkspaceSourceProblem({ problem, .. }) else {
    fail("expected a workspace.source.problem record")
  }
  assert_eq(
    problem,
    DiscoveryLimitReached(
      strategy=@app.StrategyId::okf_scan(),
      container=Workspace,
      limit=Depth(32),
    ),
  )
}

///|
/// A campaign run on a branch, with its pull request when `pull_request` is
/// true.
fn campaign_run(pull_request~ : Bool) -> @app.Run raise {
  let branch = @app.LineName("campaign/extensions-wave-a")
  @app.Run(
    name=@app.RunName("extensions-wave-a"),
    kind=Campaign,
    branch=Some(branch),
    changes=[
      @app.ChangeTasks(@app.ChangeName("add-a"), ticked=4, total=100),
      @app.ChangeTasks(@app.ChangeName("add-b"), ticked=3, total=28),
    ],
    size=Some(
      @app.RunSize(
        commits=12,
        requirement_lines=400,
        delivery_lines=900,
        commits_after_delivery=6,
        requirement_lines_after_delivery=237,
      ),
    ),
    last_commit_at=@app.UnixMillis(1764756672345L),
    pull_request=if pull_request {
      Some({
        number: @app.PullRequestNumber(121),
        title: "Extensions wave A",
        draft: true,
        url: "https://github.com/acme/payments/pull/121",
        head_branch: branch,
      })
    } else {
      None
    },
    health=OffPlan,
  )
}

///|
test "the lines of the run list command" {
  let text = record => @output.Line(record).to_text()
  let open : @output.Record = DeliveryRun({
    project: project_id(),
    run: campaign_run(pull_request=true),
    pull_requests: Known(GhCli),
  })
  inspect(
    text(open),
    content=(
      #|{"v":"0.2.0","delivery.run":{"project":"urn:mc:proj:docs-01234567","name":"extensions-wave-a","kind":"Campaign","health":"OffPlan","branch":"campaign/extensions-wave-a","tasks":[{"change":"add-a","ticked":4,"total":100},{"change":"add-b","ticked":3,"total":28}],"size":{"commits":12,"requirement_lines":400,"delivery_lines":900,"commits_after_delivery":6,"requirement_lines_after_delivery":237},"last_commit_at":"2025-12-03T10:11:12.345Z","pull_request":{"Open":{"number":121,"title":"Extensions wave A","draft":true,"url":"https://github.com/acme/payments/pull/121"}}}}
    ),
  )
  let change : @output.Record = DeliveryRun({
    project: project_id(),
    run: @app.Run(
      name=@app.RunName("add-factory-situation-ledger"),
      kind=Change,
      branch=None,
      changes=[
        @app.ChangeTasks(
          @app.ChangeName("add-factory-situation-ledger"),
          ticked=13,
          total=13,
        ),
      ],
      size=None,
      last_commit_at=@app.UnixMillis(1764756672345L),
      pull_request=None,
      health=Stuck,
    ),
    pull_requests: Unknown("gh is not installed"),
  })
  inspect(
    text(change),
    content=(
      #|{"v":"0.2.0","delivery.run":{"project":"urn:mc:proj:docs-01234567","name":"add-factory-situation-ledger","kind":"Change","health":"Stuck","tasks":[{"change":"add-factory-situation-ledger","ticked":13,"total":13}],"last_commit_at":"2025-12-03T10:11:12.345Z","pull_request":{"Unknown":"gh is not installed"}}}
    ),
  )
  let none : @output.Record = DeliveryRun({
    project: project_id(),
    run: campaign_run(pull_request=false),
    pull_requests: Known(GhCli),
  })
  inspect(
    text(none),
    content=(
      #|{"v":"0.2.0","delivery.run":{"project":"urn:mc:proj:docs-01234567","name":"extensions-wave-a","kind":"Campaign","health":"OffPlan","branch":"campaign/extensions-wave-a","tasks":[{"change":"add-a","ticked":4,"total":100},{"change":"add-b","ticked":3,"total":28}],"size":{"commits":12,"requirement_lines":400,"delivery_lines":900,"commits_after_delivery":6,"requirement_lines_after_delivery":237},"last_commit_at":"2025-12-03T10:11:12.345Z","pull_request":"NotOpen"}}
    ),
  )
  for record in [open, change, none] {
    assert_eq(@output.Line::parse(text(record)).record(), record)
    assert_false(text(record).contains("head_branch"))
  }
}

///|
test "the record of a run with unknown pull requests gives no open pull request" {
  // The reply cannot give this value, but the record type can hold it. The
  // reason has precedence, and the pull request of the run is not written.
  let record : @output.Record = DeliveryRun({
    project: project_id(),
    run: campaign_run(pull_request=true),
    pull_requests: Unknown("gh is not installed"),
  })
  let text = @output.Line(record).to_text()
  assert_true(
    text.contains("\"pull_request\":{\"Unknown\":\"gh is not installed\"}"),
  )
  assert_false(text.contains("Open"))
  assert_false(text.contains("\"number\""))
  assert_eq(
    @output.Line::parse(text).record(),
    DeliveryRun({
      project: project_id(),
      run: campaign_run(pull_request=false),
      pull_requests: Unknown("gh is not installed"),
    }),
  )
}

///|
test "the lines of the parked runs of the run list command" {
  let text = record => @output.Line(record).to_text()
  let merged : @output.Record = DeliveryParkedRun({
    project: project_id(),
    parked: @app.ParkedRun(
      subject=Branch(@app.LineName("feat/old")),
      last_commit_at=@app.UnixMillis(1795773600000L),
      reason=Merged(@app.PullRequestNumber(96)),
    ),
  })
  inspect(
    text(merged),
    content=(
      #|{"v":"0.2.0","delivery.parked_run":{"project":"urn:mc:proj:docs-01234567","name":"feat/old","branch":"feat/old","last_commit_at":"2026-11-27T10:00:00.000Z","reason":{"Merged":96}}}
    ),
  )
  let idle : @output.Record = DeliveryParkedRun({
    project: project_id(),
    parked: @app.ParkedRun(
      subject=BaseChange(@app.ChangeName("add-docx-format-adapter")),
      last_commit_at=@app.UnixMillis(1795600800000L),
      reason=Idle,
    ),
  })
  inspect(
    text(idle),
    content=(
      #|{"v":"0.2.0","delivery.parked_run":{"project":"urn:mc:proj:docs-01234567","name":"add-docx-format-adapter","last_commit_at":"2026-11-25T10:00:00.000Z","reason":"Idle"}}
    ),
  )
  for record in [merged, idle] {
    assert_eq(@output.Line::parse(text(record)).record(), record)
    assert_false(text(record).contains("merged_pull_request"))
  }
}

///|
test "the record key of a run is delivery.run, which is not reserved" {
  inspect(@output.RecordType::DeliveryRunType.key(), content="delivery.run")
  assert_false(
    @output.reserved_keys.contains(@output.RecordType::DeliveryRunType.key()),
  )
  assert_eq(@output.RecordType::of_key("delivery.run"), Some(DeliveryRunType))
  // A line with the reserved key `run` holds no record.
  assert_eq(refusal("{\"v\":\"0.1.0\",\"run\":{}}"), Some(NoRecordKey))
}

///|
/// The union fields of a `delivery.run` line, and its branch and size, as JSON
/// text. `branch` and `size` are empty or start with a comma.
fn run_fields(
  kind~ : String,
  health~ : String,
  branch~ : String,
  size~ : String,
  pull_request~ : String,
) -> String {
  "\"kind\":\{kind},\"health\":\{health}\{branch}\{size},\"pull_request\":\{pull_request}"
}

///|
test "a delivery.run line with a value that breaks a rule is refused" {
  let base = "\"project\":\"urn:mc:proj:a-01234567\",\"name\":\"a\",\"tasks\":[],\"last_commit_at\":\"2025-12-03T10:11:12Z\""
  let size = "\"size\":{\"commits\":0,\"requirement_lines\":0,\"delivery_lines\":0,\"commits_after_delivery\":0,\"requirement_lines_after_delivery\":0}"
  let open = "{\"Open\":{\"number\":1,\"title\":\"t\",\"draft\":false,\"url\":\"u\"}}"
  // Each line has the new form in each field except the field of its case.
  let branch = ",\"branch\":\"a\""
  let with_size = ",\{size}"
  for
    item in [
      (
        run_fields(
          kind="\"wave\"",
          health="\"Idle\"",
          branch~,
          size=with_size,
          pull_request="\"NotOpen\"",
        ),
        "kind",
      ),
      (
        run_fields(
          kind="\"campaign\"",
          health="\"Idle\"",
          branch~,
          size=with_size,
          pull_request="\"NotOpen\"",
        ),
        "kind",
      ),
      (
        run_fields(
          kind="\"Branch\"",
          health="\"late\"",
          branch~,
          size=with_size,
          pull_request="\"NotOpen\"",
        ),
        "health",
      ),
      (
        run_fields(
          kind="\"Branch\"",
          health="\"off_plan\"",
          branch~,
          size=with_size,
          pull_request="\"NotOpen\"",
        ),
        "health",
      ),
      (
        run_fields(
          kind="\"Branch\"",
          health="\"Idle\"",
          branch~,
          size=with_size.replace(old="\"commits\":0", new="\"commits\":-1"),
          pull_request="\"NotOpen\"",
        ),
        "size",
      ),
      (
        run_fields(
          kind="\"Branch\"",
          health="\"Idle\"",
          branch~,
          size=with_size,
          pull_request="{\"state\":\"merged\"}",
        ),
        "pull_request",
      ),
      (
        run_fields(
          kind="\"Branch\"",
          health="\"Idle\"",
          branch~,
          size=with_size,
          pull_request="{\"state\":\"none\"}",
        ),
        "pull_request",
      ),
      (
        run_fields(
          kind="\"Branch\"",
          health="\"Idle\"",
          branch~,
          size=with_size,
          pull_request="{\"state\":\"open\",\"number\":121,\"title\":\"t\",\"draft\":false,\"url\":\"u\"}",
        ),
        "pull_request",
      ),
      (
        run_fields(
          kind="\"Branch\"",
          health="\"Idle\"",
          branch~,
          size=with_size,
          pull_request="{\"Unknown\":\"x\",\"Open\":{}}",
        ),
        "pull_request",
      ),
      // The number of a pull request is an integer.
      (
        run_fields(
          kind="\"Branch\"",
          health="\"Idle\"",
          branch~,
          size=with_size,
          pull_request="{\"Open\":{\"number\":121.5,\"title\":\"t\",\"draft\":false,\"url\":\"u\"}}",
        ),
        "pull_request",
      ),
      // An open pull request needs the branch of the run.
      (
        run_fields(
          kind="\"Change\"",
          health="\"Idle\"",
          branch="",
          size="",
          pull_request=open,
        ),
        "pull_request",
      ),
      // A branch run needs a size.
      (
        run_fields(
          kind="\"Branch\"",
          health="\"Idle\"",
          branch~,
          size="",
          pull_request="\"NotOpen\"",
        ),
        "name",
      ),
    ] {
    let (fields, field) = item
    let text = "{\"v\":\"0.2.0\",\"delivery.run\":{\{base},\{fields}}}"
    guard refusal(text) is Some(InvalidField(DeliveryRunType, name, _)) else {
      fail("no refusal: \{text}")
    }
    assert_eq(name, field)
  }
  // The same fields with no fault give a run.
  let good_fields = run_fields(
    kind="\"Branch\"",
    health="\"Idle\"",
    branch~,
    size=with_size,
    pull_request=open,
  )
  let good = "{\"v\":\"0.2.0\",\"delivery.run\":{\{base},\{good_fields}}}"
  guard @output.Line::parse(good).record() is DeliveryRun(record) else {
    fail("not a delivery.run record")
  }
  assert_eq(
    record.run.pull_request.map(pr => pr.head_branch.to_string()),
    Some("a"),
  )
}

///|
test "the record key of a parked run is delivery.parked_run, which is not reserved" {
  inspect(
    @output.RecordType::DeliveryParkedRunType.key(),
    content="delivery.parked_run",
  )
  assert_false(
    @output.reserved_keys.contains(
      @output.RecordType::DeliveryParkedRunType.key(),
    ),
  )
  assert_eq(
    @output.RecordType::of_key("delivery.parked_run"),
    Some(DeliveryParkedRunType),
  )
}

///|
test "a delivery.parked_run line with a value that breaks a rule is refused" {
  let base = "\"project\":\"urn:mc:proj:docs-01234567\",\"last_commit_at\":\"2025-12-03T10:11:12.345Z\""
  for
    item in [
      // A change on the base cannot be merged.
      ("\"name\":\"add-x\",\"reason\":{\"Merged\":5}", "reason"),
      (
        "\"name\":\"feat/old\",\"branch\":\"feat/old\",\"reason\":\"merged\",\"merged_pull_request\":96",
        "reason",
      ),
      ("\"name\":\"add-x\",\"reason\":\"idle\"", "reason"),
      // The number of a pull request is an integer.
      (
        "\"name\":\"feat/old\",\"branch\":\"feat/old\",\"reason\":{\"Merged\":96.5}",
        "reason",
      ),
      (
        "\"name\":\"feat/old\",\"branch\":\"feat/old\",\"reason\":{\"Merged\":0}",
        "reason",
      ),
    ] {
    let (fields, field) = item
    let text = "{\"v\":\"0.2.0\",\"delivery.parked_run\":{\{base},\{fields}}}"
    guard refusal(text) is Some(InvalidField(DeliveryParkedRunType, name, _)) else {
      fail("no refusal: \{text}")
    }
    assert_eq(name, field)
  }
}

///|
/// A `product` line in the new form. `extra` is empty or starts with a comma,
/// and goes after `document_path`.
fn product_line(
  kind~ : String = "\"Product\"",
  extra~ : String = "",
  members~ : String = "[]",
  charter~ : String = "\"Missing\"",
  connections~ : String = "[]",
  components~ : String = "[]",
) -> String {
  "{\"v\":\"0.2.0\",\"product\":{\"project\":\"urn:mc:proj:demo-01234567\",\"workspace\":\"urn:mc:ws:demo-01234567\",\"kind\":\{kind},\"title\":\"t\",\"description\":\"\",\"bundle_label\":\"kb/x\",\"document_path\":\"/p.md\"\{extra},\"member_products\":\{members},\"attributes\":[],\"charter\":\{charter},\"requirements\":[],\"connections\":\{connections},\"components\":\{components},\"problem_count\":0}}"
}

///|
test "the product record writes the kind, the charter and the target kind in the wrapper form" {
  let project = @app.ProjectId("urn:mc:proj:demo-01234567")
  let workspace = @app.WorkspaceId("urn:mc:ws:demo-01234567")
  let product : @output.Record = Product(
    @output.ProductRecord::declared(
      project~,
      workspace~,
      kind=Product,
      title="Billing",
      description="",
      bundle_label="kb/billing",
      document_path="/product.md",
      version=None,
      versioning_strategy=None,
      lifecycle=None,
      owner=None,
      suite=Some({
        title: "Office",
        bundle_label: "kb/office",
        document_path: "/suite.md",
      }),
      member_products=[],
      attributes=[],
      charter=Present({
        source: LinkedDocument(
          bundle_label="kb/billing",
          document_path="/charter.md",
        ),
        title: "Billing charter",
        preamble: "Invoices.",
        body: "Invoices.",
        why_it_exists: None,
        who_it_serves: None,
        what_it_does_not_do: None,
      }),
      requirements=[],
      connections=[],
      components=[],
      problem_count=@output.Count::Count(0),
    ),
  )
  let suite : @output.Record = Product(
    @output.ProductRecord::declared(
      project~,
      workspace~,
      kind=Suite,
      title="Office",
      description="",
      bundle_label="kb/office",
      document_path="/suite.md",
      version=None,
      versioning_strategy=None,
      lifecycle=None,
      owner=None,
      suite=None,
      member_products=[
        { title: "Word", bundle_label: "kb/office", document_path: "/word.md", },
      ],
      attributes=[],
      charter=Present({
        source: InlineSection,
        title: "Office",
        preamble: "Charter body.",
        body: "Charter body.",
        why_it_exists: None,
        who_it_serves: None,
        what_it_does_not_do: None,
      }),
      requirements=[],
      connections=[],
      components=[],
      problem_count=@output.Count::Count(0),
    ),
  )
  let connection = (title : String, kind : @app.ConnectionTargetKind) => {
    let c : @app.ResourceConnection = {
      target_title: title,
      target_bundle: "kb/pay",
      target_path: "/\{title}.md",
      target_kind: kind,
      relation: "depends_on",
      protocol: None,
      description: None,
      from_depends_on: false,
    }
    c
  }
  let component : @output.Record = Product(
    @output.ProductRecord::standalone_component(
      project~,
      workspace~,
      title="payments-api",
      description="",
      bundle_label="kb/pay",
      document_path="/component.md",
      version=None,
      versioning_strategy=None,
      lifecycle=None,
      owner=None,
      attributes=[],
      charter=Missing,
      requirements=[],
      connections=[
        connection("billing", Product),
        connection("ledger", Component),
        connection("nowhere", Unresolved),
      ],
      problem_count=@output.Count::Count(1),
    ),
  )
  assert_eq(
    @output.Line::Line(product).to_text(),
    (
      #|{"v":"0.2.0","product":{"project":"urn:mc:proj:demo-01234567","workspace":"urn:mc:ws:demo-01234567","kind":"Product","title":"Billing","description":"","bundle_label":"kb/billing","document_path":"/product.md","suite":{"title":"Office","bundle_label":"kb/office","document_path":"/suite.md"},"member_products":[],"attributes":[],"charter":{"Present":{"source":{"LinkedDocument":{"bundle_label":"kb/billing","document_path":"/charter.md"}},"title":"Billing charter","preamble":"Invoices.","body":"Invoices."}},"requirements":[],"connections":[],"components":[],"problem_count":0}}
    ),
  )
  assert_eq(
    @output.Line::Line(suite).to_text(),
    (
      #|{"v":"0.2.0","product":{"project":"urn:mc:proj:demo-01234567","workspace":"urn:mc:ws:demo-01234567","kind":"Suite","title":"Office","description":"","bundle_label":"kb/office","document_path":"/suite.md","member_products":[{"title":"Word","bundle_label":"kb/office","document_path":"/word.md"}],"attributes":[],"charter":{"Present":{"source":"InlineSection","title":"Office","preamble":"Charter body.","body":"Charter body."}},"requirements":[],"connections":[],"components":[],"problem_count":0}}
    ),
  )
  assert_eq(
    @output.Line::Line(component).to_text(),
    (
      #|{"v":"0.2.0","product":{"project":"urn:mc:proj:demo-01234567","workspace":"urn:mc:ws:demo-01234567","kind":"Component","title":"payments-api","description":"","bundle_label":"kb/pay","document_path":"/component.md","member_products":[],"attributes":[],"charter":"Missing","requirements":[],"connections":[{"target_title":"billing","target_bundle":"kb/pay","target_path":"/billing.md","target_kind":"Product","relation":"depends_on"},{"target_title":"ledger","target_bundle":"kb/pay","target_path":"/ledger.md","target_kind":"Component","relation":"depends_on"},{"target_title":"nowhere","target_bundle":"kb/pay","target_path":"/nowhere.md","target_kind":"Unresolved","relation":"depends_on"}],"components":[],"problem_count":1}}
    ),
  )
  for record in [product, suite, component] {
    let line = @output.Line::Line(record)
    assert_eq(@output.Line::parse(line.to_text()), line)
  }
}

///|
test "a product line with an old form is refused" {
  let item = "{\"title\":\"c\",\"description\":\"\",\"bundle_label\":\"kb/x\",\"document_path\":\"/c.md\",\"problem_count\":0"
  let suite = ",\"suite\":{\"title\":\"s\",\"bundle_label\":\"kb/x\",\"document_path\":\"/s.md\"}"
  let one_member = "[{\"title\":\"m\",\"bundle_label\":\"kb/x\",\"document_path\":\"/m.md\"}]"
  let present = "\"title\":\"t\",\"body\":\"b\""
  for
    case in [
      (product_line(kind="\"product\""), "kind"),
      (product_line(kind="\"suite\""), "kind"),
      (product_line(kind="\"component\""), "kind"),
      (product_line(charter="{\"status\":\"missing\"}"), "charter"),
      (
        product_line(
          charter="{\"status\":\"present\",\"source\":\"inline\",\{present}}",
        ),
        "charter",
      ),
      (
        product_line(
          charter="{\"Present\":{\"source\":\"linked\",\"bundle_label\":\"kb/x\",\"document_path\":\"/c.md\",\{present}}}",
        ),
        "charter",
      ),
      (
        product_line(extra=",\"versioning_strategy\":\"semver\""),
        "versioning_strategy",
      ),
      (
        product_line(extra=",\"versioning_strategy\":\"yearly\""),
        "versioning_strategy",
      ),
      (
        product_line(extra=",\"versioning_strategy\":{\"Custom\":\" \"}"),
        "versioning_strategy",
      ),
      (product_line(extra=",\"lifecycle\":\"active\""), "lifecycle"),
      (product_line(extra=",\"lifecycle\":\"beta\""), "lifecycle"),
      (
        product_line(
          connections="[{\"target_title\":\"a\",\"target_bundle\":\"kb/x\",\"target_path\":\"a\",\"target_kind\":\"unresolved\",\"relation\":\"depends_on\"}]",
        ),
        "connections",
      ),
      (
        product_line(components="[\{item},\"lifecycle\":\"active\"}]"),
        "components",
      ),
      (
        product_line(components="[\{item},\"versioning_strategy\":\"semver\"}]"),
        "components",
      ),
      // A standalone component has no suite, no member products and no
      // components.
      (product_line(kind="\"Component\"", extra=suite), "suite"),
      (
        product_line(kind="\"Component\"", members=one_member),
        "member_products",
      ),
      (
        product_line(kind="\"Component\"", components="[\{item}}]"),
        "components",
      ),
    ] {
    let (text, field) = case
    guard refusal(text) is Some(InvalidField(ProductType, name, _)) else {
      fail("no refusal: \{text}")
    }
    assert_eq(name, field)
  }
  // The same fields with no fault give a record.
  for
    text in [
      product_line(kind="\"Suite\"", extra=suite, members=one_member),
      product_line(components="[\{item}}]"),
      product_line(kind="\"Component\""),
    ] {
    guard refusal(text) is None else { fail("refused: \{text}") }
  }
}

///|
test "the error of a connection names the target kind only when it is wrong" {
  let connection = (target_kind : String) => {
    product_line(
      connections="[{\"target_title\":\"a\",\"target_bundle\":\"kb/x\",\"target_path\":\"a\",\"target_kind\":\{target_kind}}]",
    )
  }
  // No relation, with a correct target kind.
  guard refusal(connection("\"Product\""))
    is Some(InvalidField(ProductType, "connections", problem)) else {
    fail("no refusal on connections")
  }
  assert_false(problem.contains("target_kind"))
  assert_true(problem.contains("relation"))
  guard refusal(connection("\"product\""))
    is Some(InvalidField(ProductType, "connections", problem)) else {
    fail("no refusal on connections")
  }
  assert_true(problem.contains("target_kind"))
}

///|
test "a product line with no or null versioning strategy and lifecycle has no value for them" {
  let text = product_line(
    extra=",\"lifecycle\":null",
    components="[{\"title\":\"c\",\"description\":\"\",\"bundle_label\":\"kb/x\",\"document_path\":\"/c.md\",\"problem_count\":0,\"lifecycle\":null}]",
  )
  guard @output.Line::parse(text).record() is Product(p) else {
    fail("not a product record")
  }
  assert_true(p.versioning_strategy() is None)
  assert_true(p.lifecycle() is None)
  assert_true(p.components()[0].versioning_strategy is None)
  assert_true(p.components()[0].lifecycle is None)
}

///|
test "Task 5.2: product record key is not reserved and round-trips through JSONL" {
  assert_eq(@output.RecordType::ProductType.key(), "product")
  assert_false(@output.reserved_keys.contains("product"))
  assert_eq(@output.RecordType::of_key("product"), Some(ProductType))
  let proj = @app.ProjectId("urn:mc:proj:demo-01234567")
  let ws = @app.WorkspaceId("urn:mc:ws:demo-01234567")
  let rec : @output.Record = Product(
    @output.ProductRecord::declared(
      project=proj,
      workspace=ws,
      kind=Suite,
      title="Office",
      description="Suite",
      bundle_label="kb/office",
      document_path="/suite.md",
      version=Some("365"),
      versioning_strategy=Some(Custom("yearly")),
      lifecycle=Some(Active),
      owner=Some("it"),
      suite=None,
      member_products=[
        { title: "Word", bundle_label: "kb/office", document_path: "/word.md", },
      ],
      attributes=[{ key: "x-tier", value: "enterprise", is_scalar: true, }],
      charter=Present({
        source: InlineSection,
        title: "Office",
        body: "Charter body.",
        preamble: "Charter body.",
        why_it_exists: Some("Reason"),
        who_it_serves: None,
        what_it_does_not_do: None,
      }),
      requirements=[
        {
          title: "v1",
          bundle_label: "kb/office",
          document_path: "/reqs/v1.md",
          version: Some("1.0.0"),
          date: Some("2026-12-09"),
          status: Some("stable"),
          declared_type: None,
        },
      ],
      connections=[
        {
          target_title: "Auth",
          target_bundle: "kb/auth",
          target_path: "/product.md",
          target_kind: Product,
          relation: "calls",
          protocol: Some("HTTPS"),
          description: None,
          from_depends_on: false,
        },
      ],
      components=[
        {
          title: "Editor",
          description: "UI",
          bundle_label: "kb/office",
          document_path: "/editor.md",
          kind: Some("ui"),
          version: None,
          versioning_strategy: None,
          lifecycle: Some(Active),
          owner: None,
          attributes: [],
          source_paths: [],
          policy_summary: None,
          problem_count: @output.Count::Count(0),
          declared_type: None,
        },
      ],
      problem_count=@output.Count::Count(1),
    ),
  )
  let line = @output.Line::Line(rec)
  assert_eq(line.version().to_string(), "0.2.0")
  // The worked example of design REC-7.
  assert_eq(
    line.to_text(),
    (
      #|{"v":"0.2.0","product":{"project":"urn:mc:proj:demo-01234567","workspace":"urn:mc:ws:demo-01234567","kind":"Suite","title":"Office","description":"Suite","bundle_label":"kb/office","document_path":"/suite.md","version":"365","versioning_strategy":{"Custom":"yearly"},"lifecycle":"Active","owner":"it","member_products":[{"title":"Word","bundle_label":"kb/office","document_path":"/word.md"}],"attributes":[{"key":"x-tier","value":"enterprise"}],"charter":{"Present":{"source":"InlineSection","title":"Office","preamble":"Charter body.","body":"Charter body.","why_it_exists":"Reason"}},"requirements":[{"title":"v1","bundle_label":"kb/office","document_path":"/reqs/v1.md","version":"1.0.0","date":"2026-12-09","status":"stable"}],"connections":[{"target_title":"Auth","target_bundle":"kb/auth","target_path":"/product.md","target_kind":"Product","relation":"calls","protocol":"HTTPS"}],"components":[{"title":"Editor","description":"UI","bundle_label":"kb/office","document_path":"/editor.md","problem_count":0,"kind":"ui","lifecycle":"Active"}],"problem_count":1}}
    ),
  )
  assert_eq(@output.Line::parse(line.to_text()), line)
}

///|
test "the product record writes each versioning strategy and lifecycle in the wrapper form" {
  let cases : Array[
    (@app.VersioningStrategy?, @app.ProductLifecycle?, String, String),
  ] = [
    (Some(SemVer), Some(Experimental), "\"SemVer\"", "\"Experimental\""),
    (Some(CalVer), Some(Active), "\"CalVer\"", "\"Active\""),
    (Some(DateBased), Some(Deprecated), "\"DateBased\"", "\"Deprecated\""),
    (
      Some(Custom("yearly")),
      Some(Custom("beta")),
      "{\"Custom\":\"yearly\"}",
      "{\"Custom\":\"beta\"}",
    ),
  ]
  for case in cases {
    let (versioning_strategy, lifecycle, strategy_json, lifecycle_json) = case
    let rec : @output.Record = Product(
      @output.ProductRecord::declared(
        project=@app.ProjectId("urn:mc:proj:demo-01234567"),
        workspace=@app.WorkspaceId("urn:mc:ws:demo-01234567"),
        kind=Product,
        title="t",
        description="",
        bundle_label="kb/x",
        document_path="/p.md",
        version=None,
        versioning_strategy~,
        lifecycle~,
        owner=None,
        suite=None,
        member_products=[],
        attributes=[],
        charter=Missing,
        requirements=[],
        connections=[],
        components=[
          {
            title: "c",
            description: "",
            bundle_label: "kb/x",
            document_path: "/c.md",
            kind: None,
            version: None,
            versioning_strategy,
            lifecycle,
            owner: None,
            attributes: [],
            source_paths: [],
            policy_summary: None,
            problem_count: @output.Count::Count(0),
            declared_type: None,
          },
        ],
        problem_count=@output.Count::Count(0),
      ),
    )
    let line = @output.Line::Line(rec)
    let fields = "\"versioning_strategy\":\{strategy_json},\"lifecycle\":\{lifecycle_json}"
    assert_eq(
      line.to_text(),
      product_line(
        extra="," + fields,
        components="[{\"title\":\"c\",\"description\":\"\",\"bundle_label\":\"kb/x\",\"document_path\":\"/c.md\",\"problem_count\":0,\{fields}}]",
      ),
    )
    assert_eq(@output.Line::parse(line.to_text()), line)
  }
}

///|
test "ProductRecord smart constructor and decoder enforce standalone component invariants" {
  let proj = @app.ProjectId("urn:mc:proj:demo-01234567")
  let ws = @app.WorkspaceId("urn:mc:ws:demo-01234567")
  let valid_component = @output.ProductRecord::standalone_component(
    project=proj,
    workspace=ws,
    title="payments-api",
    description="API",
    bundle_label="kb/payments",
    document_path="/component.md",
    version=None,
    versioning_strategy=None,
    lifecycle=Some(Active),
    owner=Some("payments"),
    attributes=[],
    charter=Missing,
    requirements=[],
    connections=[],
    problem_count=@output.Count::Count(0),
  )
  assert_eq(valid_component.kind(), Component)
  assert_eq(valid_component.suite(), None)
  assert_eq(valid_component.member_products(), [])
  assert_eq(valid_component.components(), [])
  let comp_line = @output.Line::Line(Product(valid_component))
  assert_eq(@output.Line::parse(comp_line.to_text()), comp_line)

  let suite_ref : @app.ProductRef = {
    title: "Core Suite",
    bundle_label: "kb/core",
    document_path: "/suite.md",
  }
  let nested_comp : @output.ProductComponentSummary = {
    title: "Sub",
    description: "Nested",
    bundle_label: "kb/payments",
    document_path: "/sub.md",
    kind: None,
    version: None,
    versioning_strategy: None,
    lifecycle: None,
    owner: None,
    attributes: [],
    source_paths: [],
    policy_summary: None,
    problem_count: @output.Count::Count(0),
    declared_type: None,
  }

  let zero = @output.Count::Count(0)
  let with_suite : Result[@output.ProductRecord, @output.ProductRecordError] = Ok(
    @output.ProductRecord::ProductRecord(
      project=proj,
      workspace=ws,
      kind=Component,
      title="payments-api",
      description="",
      bundle_label="kb/payments",
      document_path="/component.md",
      version=None,
      versioning_strategy=None,
      lifecycle=None,
      owner=None,
      suite=Some(suite_ref),
      member_products=[],
      attributes=[],
      charter=Missing,
      requirements=[],
      connections=[],
      components=[],
      problem_count=zero,
    ),
  ) catch {
    err => Err(err)
  }
  assert_eq(with_suite, Err(ComponentWithSuite(suite_ref)))

  let with_members : Result[@output.ProductRecord, @output.ProductRecordError] = Ok(
    @output.ProductRecord::ProductRecord(
      project=proj,
      workspace=ws,
      kind=Component,
      title="payments-api",
      description="",
      bundle_label="kb/payments",
      document_path="/component.md",
      version=None,
      versioning_strategy=None,
      lifecycle=None,
      owner=None,
      suite=None,
      member_products=[suite_ref],
      attributes=[],
      charter=Missing,
      requirements=[],
      connections=[],
      components=[],
      problem_count=zero,
    ),
  ) catch {
    err => Err(err)
  }
  assert_eq(with_members, Err(ComponentWithMemberProducts(1)))

  let with_nested : Result[@output.ProductRecord, @output.ProductRecordError] = Ok(
    @output.ProductRecord::ProductRecord(
      project=proj,
      workspace=ws,
      kind=Component,
      title="payments-api",
      description="",
      bundle_label="kb/payments",
      document_path="/component.md",
      version=None,
      versioning_strategy=None,
      lifecycle=None,
      owner=None,
      suite=None,
      member_products=[],
      attributes=[],
      charter=Missing,
      requirements=[],
      connections=[],
      components=[nested_comp],
      problem_count=zero,
    ),
  ) catch {
    err => Err(err)
  }
  assert_eq(with_nested, Err(ComponentWithNestedComponents(1)))

  // Positive boundary test: smart constructor accepts Component with empty
  // suite, member_products, and components.
  let constructed_component = @output.ProductRecord::ProductRecord(
    project=proj,
    workspace=ws,
    kind=Component,
    title="payments-api",
    description="API",
    bundle_label="kb/payments",
    document_path="/component.md",
    version=None,
    versioning_strategy=None,
    lifecycle=Some(Active),
    owner=Some("payments"),
    suite=None,
    member_products=[],
    attributes=[],
    charter=Missing,
    requirements=[],
    connections=[],
    components=[],
    problem_count=zero,
  )
  assert_eq(constructed_component, valid_component)

  // Decoder also rejects invalid standalone component JSONL lines with exact
  // typed `InvalidField` errors naming the violating field.
  let base_json = comp_line.to_text()
  let bad_suite_json = base_json.replace(
    old="\"member_products\":[]",
    new="\"suite\":{\"title\":\"Core\",\"bundle_label\":\"kb/core\",\"document_path\":\"/suite.md\"},\"member_products\":[]",
  )
  let bad_members_json = base_json.replace(
    old="\"member_products\":[]",
    new="\"member_products\":[{\"title\":\"Word\",\"bundle_label\":\"kb/office\",\"document_path\":\"/word.md\"}]",
  )
  let bad_components_json = base_json.replace(
    old="\"components\":[]",
    new="\"components\":[{\"title\":\"Sub\",\"description\":\"Nested\",\"bundle_label\":\"kb/payments\",\"document_path\":\"/sub.md\",\"problem_count\":0}]",
  )
  for
    sample in [
      ("suite", bad_suite_json),
      ("member_products", bad_members_json),
      ("components", bad_components_json),
    ] {
    let (expected_field, mutated_json) = sample
    assert_not_eq(mutated_json, base_json, msg=expected_field)
    let parsed : Result[@output.Line, @output.LineError] = Ok(
      @output.Line::parse(mutated_json),
    ) catch {
      err => Err(err)
    }
    match parsed {
      Err(InvalidField(ProductType, field, _)) =>
        assert_eq(field, expected_field)
      other =>
        fail(
          "expected InvalidField(ProductType, \{expected_field}, _), got \{@debug.to_string(other)}",
        )
    }
  }
}

///|
test "workflow JSONL record types register keys, versions, and round-trip" {
  assert_eq(@output.RecordType::WorkflowPackType.key(), "workflow.pack")
  assert_eq(
    @output.RecordType::WorkflowEffectiveType.key(),
    "workflow.effective",
  )
  assert_eq(@output.RecordType::WorkflowFindingType.key(), "workflow.finding")
  assert_eq(
    @output.RecordType::WorkflowValidationType.key(),
    "workflow.validation",
  )
  assert_eq(@output.RecordType::of_key("workflow.pack"), Some(WorkflowPackType))
  assert_eq(
    @output.RecordType::of_key("workflow.effective"),
    Some(WorkflowEffectiveType),
  )
  assert_eq(
    @output.RecordType::of_key("workflow.finding"),
    Some(WorkflowFindingType),
  )
  assert_eq(
    @output.RecordType::of_key("workflow.validation"),
    Some(WorkflowValidationType),
  )
  let ws = @app.WorkspaceId("urn:mc:ws:demo-11223344")
  let pl = @app.WireWorkflowName::WireWorkflowName("product-lifecycle-v1")
  let summary_line = @output.Line::Line(
    WorkflowPack({
      workspace: ws,
      name: pl,
      title: "Product Lifecycle v1",
      description: None,
      kind: Definition,
      extends: None,
      layer: Preset,
      source: BuiltIn(pl),
      active: true,
      shape: Summary(
        stage_count=@output.Count::Count(6),
        nested_count=@output.Count::Count(4),
      ),
    }),
  )
  assert_eq(@output.Line::parse(summary_line.to_text()), summary_line)
  let finding_line = @output.Line::Line(
    WorkflowFinding({
      pack: Some("cycle-a"),
      stage: Some("run"),
      code: "workflow-nested-cycle",
      message: "cycle detected",
      source: Some(PackFile(".mission-control/workflows/a.yaml")),
    }),
  )
  assert_eq(@output.Line::parse(finding_line.to_text()), finding_line)
  let val_line = @output.Line::Line(
    WorkflowValidation({
      workspace: ws,
      packs_checked: @output.Count::Count(2),
      findings: @output.Count::Count(1),
      valid: false,
    }),
  )
  assert_eq(@output.Line::parse(val_line.to_text()), val_line)
}

///|
test "work.actions distinguishes a preview reference from a saved identity" {
  let row : @output.ActionsRecord = {
    id: None,
    actions: {
      url: "https://github.com/example/calendar/actions/runs/9001/attempts/1",
      repository_id: "12",
      run_id: "9001",
      attempt: "1",
      workflow_id: "8",
      name: "Calendar",
      head_sha: "a".repeat(40),
      status: "completed",
      conclusion: "failure",
      confirmation: Some("b".repeat(64)),
    },
    observed_at: @app.UnixMillis(42L),
    promotion: None,
    delivery: None,
  }
  let saved = {
    ..row,
    id: Some(@app.WorkItemRef("work-actions-" + "c".repeat(64))),
    actions: { ..row.actions, confirmation: None, },
  }
  for good in [row, saved] {
    let line = @output.Line::Line(WorkActions(good))
    assert_eq(@output.Line::parse(line.to_text()), line)
  }
  for
    bad in [
      { ..saved, id: Some(@app.WorkItemRef("work-issue")), },
      { ..saved, id: Some(@app.WorkItemRef("work-actions-" + "f".repeat(63))), },
      { ..saved, id: None, },
      { ..row, id: saved.id, },
    ] {
    assert_true(
      refusal(@output.Line::Line(WorkActions(bad)).to_text()) is Some(_),
    )
  }
}
