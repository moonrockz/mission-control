// The facts of the counterparts and their reads (`map-github-milestones`, tasks
// 3.1 to 3.5). Most tests use a second platform with its own word and its own
// addresses, so a rule only for GitHub fails.

///|
/// A platform for tests. Its counterparts are in memory.
priv struct TestVersions {
  versions : Map[
    String,
    Result[@core.CounterpartSnapshot, @core.CounterpartFailure],
  ]
  mut reads : Int32
}

///|
fn TestVersions::new() -> TestVersions {
  { versions: Map([]), reads: 0, }
}

///|
fn version_address(number : Int32) -> String {
  "https://tracker.example/versions/\{number}"
}

///|
fn TestVersions::answer_with(
  self : TestVersions,
  number : Int32,
  items~ : Array[@core.CounterpartItem],
  state~ : @app.CounterpartState = Open,
) -> Unit {
  let issues = items.filter(item => item is WorkItem(_)).length()
  let address = @planning.MappedAddress::parse(version_address(number)).unwrap()
  self.versions[address.to_string()] = Ok({
    title: "Version \{number}",
    address: @core.CounterpartAddress::standard(address),
    state,
    totals: {
      work_items: issues,
      closed_work_items: 0,
      pull_requests: items.length() - issues,
      merged_pull_requests: items
      .filter(item => item is PullRequest(merged=true, ..))
      .length(),
    },
    items: All(ReadOnlyArray::from_array(items)),
  })
}

///|
fn TestVersions::fail_with(
  self : TestVersions,
  number : Int32,
  reason : String,
) -> Unit {
  self.versions[version_address(number)] = Err({ reason, })
}

///|
impl @core.CounterpartSource for TestVersions with fn label(_) {
  "Test version"
}

///|
impl @core.CounterpartSource for TestVersions with fn address(_, address) {
  let text = address.to_string().to_lower()
  guard text.has_prefix("https://tracker.example/versions/") else {
    return None
  }
  @planning.MappedAddress::parse(
    text.strip_suffix("/").map(rest => rest.to_owned()).unwrap_or(text),
  ).map(@core.CounterpartAddress::standard)
}

///|
impl @core.CounterpartSource for TestVersions with fn read(self, _, address) {
  self.reads += 1
  Done(
    self.versions
    .get(address.to_string())
    .unwrap_or(Err({ reason: "The tracker has no such version.", })),
  )
}

///|
impl @core.CounterpartSource for TestVersions with fn choices(self, _, from) {
  guard from.unwrap_or("billing") is ("billing" as place) else {
    return Done(Err({ reason: "The tracker has no such place.", }))
  }
  let choices : Array[@app.CounterpartChoice] = []
  for address, version in self.versions {
    if version is Ok({ title, state: Open, .. }) {
      choices.push({ address, title, due: None, })
    }
  }
  Done(Ok({ place, choices: ReadOnlyArray::from_array(choices), more: false, }))
}

///|
impl @core.CounterpartSource for TestVersions with fn work_item(
  _,
  _workspace,
  item,
) {
  Some(@app.WorkItemRef("tracked-\{item.to_string()}")) catch {
    _ => None
  }
}

///|
/// The real machine, except that `gh` gives a fixed answer and each call of it
/// counts.
priv struct FakeGitHub {
  inner : &Machine
  reply : (@core.ToolCall) -> @core.ToolAnswer
  calls : Array[@core.ToolCall]
}

///|
impl Machine for FakeGitHub with fn run(self, call) {
  guard call.program == @core.ToolName::gh() else {
    return self.inner.run(call)
  }
  self.calls.push(call)
  (self.reply)(call)
}

///|
impl Machine for FakeGitHub with fn look(self, path) {
  self.inner.look(path)
}

///|
impl Machine for FakeGitHub with fn names(self, path) {
  self.inner.names(path)
}

///|
impl Machine for FakeGitHub with fn read_file(self, path, limit) {
  self.inner.read_file(path, limit)
}

///|
impl Machine for FakeGitHub with fn real_path(self, path) {
  self.inner.real_path(path)
}

///|
priv struct CounterpartCase {
  app : App
  workspace : @app.WorkspaceRef
  folder : String
  /// The folder of the configuration of the user.
  user_folder : String
  versions : TestVersions
  github : FakeGitHub
  now : Ref[Int64]
}

///|
fn milestone_text(title : String, id : String, fields~ : String = "") -> String {
  "---\ntype: Milestone\ntitle: \{title}\nid: \{id}\ndescription: Text.\n\{fields}---\n\n## Conditions\n\n- One.\n"
}

///|
async fn put_text(path : String, text : String) -> Unit {
  @fs.write_file(path, @utf8.encode(text), create_mode=CreateOrTruncate)
}

///|
async fn with_counterparts(
  documents : Array[(String, String)],
  run : async (CounterpartCase) -> Unit,
  reply~ : (@core.ToolCall) -> @core.ToolAnswer = _ => NotInstalled,
  demo~ : Bool = false,
) -> Unit {
  with_case(async fn(case) {
    let folder = case.make("counterparts")
    let user_folder = case.make("counterparts-user")
    @fs.mkdir("\{folder}/kb")
    let index = StringBuilder()
    index.write_string("---\nokf_version: \"0.3\"\ntitle: Plans\n---\n")
    for document in documents {
      index.write_string("* [\{document.0}](\{document.0}) - Text.\n")
      put_text("\{folder}/kb/\{document.0}", document.1)
    }
    put_text("\{folder}/kb/index.md", index.to_string())
    let path = @core.FolderPath(folder, test_platform())
    let (projects, admission, _) = @core.ProjectList::empty().admit(
      PlainFolder(@core.ValidatedFolder::of_path(path)),
      title=@app.ProjectTitle("counterparts"),
      caption=None,
      millis(1000L),
    )
    let project = match admission {
      Added(entry, _) | Existing(entry, _) => entry.id
    }
    @async.with_task_group(async fn(group) {
      let versions = TestVersions::new()
      let github = FakeGitHub::{
        inner: RealMachine::RealMachine(group) as &Machine,
        reply,
        calls: [],
      }
      let now = Ref(1_765_000_000_000L)
      let app = App(
        case.app.folder,
        case.app.version,
        projects,
        states=FolderStates(group, check=folder_state),
        machine=github as &Machine,
        demo_area?=if demo { path.parent() } else { None },
        host_env={
          platform: test_platform(),
          system_config_dir: None,
          user_config_dir: Some(@core.FolderPath(user_folder, test_platform())),
          env_vars: [],
        },
        work_sources=WorkSources(
          counterparts=@core.CounterpartSources([
            @core.GitHubMilestones(),
            versions,
          ]),
        ),
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
        now=() => @app.UnixMillis(now.val) catch { _ => abort("a time") },
      )
      run({
        app,
        workspace: { project, workspace: @core.workspace_id_of(path), },
        folder,
        user_folder,
        versions,
        github,
        now,
      })
    })
  })
}

///|
async fn CounterpartCase::plan(self : CounterpartCase) -> @app.PlanningReport {
  match
    self.app.list_planning({
      attached: true,
      workspace: self.workspace,
      scope: Private,
    }) {
    Available(report) => report
    Unavailable(reason) => fail(reason)
  }
}

///|
async fn CounterpartCase::milestone(
  self : CounterpartCase,
  name : String,
) -> @app.PlanningMilestone {
  match
    self.plan().milestones.iter().find_first(item => item.document.name == name) {
    Some(milestone) => milestone
    None => fail("the plan has no \{name}")
  }
}

///|
async fn CounterpartCase::refresh(
  self : CounterpartCase,
  which~ : @app.CounterpartRefresh = Every,
) -> Unit {
  assert_eq(
    self.app.refresh_counterparts({ workspace: self.workspace, which, }),
    Done,
  )
}

///|
/// The work items, the pull requests and the merged ones.
fn counted(milestone : @app.PlanningMilestone) -> (Int32, Int32, Int32) raise {
  match milestone.work {
    Counted(work) =>
      (work.work_items, work.pull_requests, work.merged_pull_requests)
    Unknown(reason) => fail(reason)
  }
}

///|
fn outside_item(id : String) -> @core.CounterpartItem {
  WorkItem(@core.OutsideWorkItem::parse(id).unwrap())
}

///|
fn outside_pull(
  number : Int32,
  merged~ : Bool = false,
) -> @core.CounterpartItem raise {
  PullRequest(
    forge=@app.WireForgeHost("github.com"),
    repository=@app.WireRepositorySlug("acme/billing"),
    number=@app.WirePullRequestNumber(number),
    merged~,
  )
}

///|
async test "a plan with no counterpart starts no reader and has the JSON of before" {
  with_counterparts([("beta.md", milestone_text("Beta", "beta"))], async fn(
    case,
  ) {
    let before = case.plan().to_json().stringify()
    case.refresh()
    case.refresh(which=Old)
    let after = case.plan().to_json().stringify()
    assert_eq(after, before)
    assert_false(after.contains("counterparts\""))
    assert_eq(case.github.calls.length(), 0)
    assert_eq(case.versions.reads, 0)
  })
}

///|
async test "a refresh shows the facts and counts the items of a second platform" {
  let files = [
    (
      "beta.md",
      milestone_text(
        "Beta",
        "beta",
        fields="maps_to: [\"https://tracker.example/versions/1\", \"https://tracker.example/versions/2/\", \"https://TRACKER.example/versions/2\"]\n",
      ),
    ),
    (
      "gate.md", "---\ntype: Release Gate\ntitle: Gate\nid: gate\ndescription: Text.\nmaps_to: https://tracker.example/versions/2\n---\n\n## Conditions\n\n- One.\n",
    ),
  ]
  with_counterparts(files, async fn(case) {
    @fs.mkdir("\{case.folder}/.mission-control")
    @fs.mkdir("\{case.folder}/.mission-control/dictionary")
    put_text(
      "\{case.folder}/.mission-control/dictionary/local.ttl",
      "@prefix mc: <urn:mc:vocab#> .\n@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .\n@prefix skos: <http://www.w3.org/2004/02/skos/core#> .\n<urn:acme:ReleaseGate> a rdfs:Class ; rdfs:subClassOf mc:Milestone ; skos:prefLabel \"Release Gate\"@en .\n",
    )
    case.versions.answer_with(1, items=[
      outside_item("A"),
      outside_item("B"),
      outside_pull(1, merged=true),
    ])
    case.versions.answer_with(
      2,
      items=[outside_item("B"), outside_pull(1), outside_pull(2)],
      state=Closed,
    )
    let first = case.milestone("kb:/beta.md")
    assert_eq(counted(first), (0, 0, 0))
    // Two forms of one address are one counterpart.
    assert_eq(first.counterparts.length(), 2)
    assert_eq(first.counterparts[1].address, version_address(2))
    assert_eq(
      case.preview("kb:/beta.md", add=[version_address(2)], remove=[
        version_address(2) + "/",
      ]).1,
      Unchanged,
    )
    for counterpart in first.counterparts {
      assert_eq(counterpart.platform, Some("Test version"))
      assert_eq(counterpart.reading, NotReadYet)
    }
    case.refresh()
    let beta = case.milestone("kb:/beta.md")
    // Issue B and pull request 1 are in both counterparts.
    assert_eq(counted(beta), (2, 2, 1))
    assert_eq(beta.attached.length(), 4)
    assert_eq(beta.attached.filter(item => item.status is Merged).length(), 1)
    assert_eq(
      beta.attached
      .filter(item => !item.pull_request && item.status is Unknown)
      .length(),
      2,
    )
    assert_eq(beta.counterparts.map(item => item.label()), [
      "Version 1", "Version 2",
    ])
    guard beta.counterparts[1].reading is Read(facts) else { fail("no facts") }
    assert_eq(facts.state, Closed)
    assert_eq(facts.read_at.to_int64(), case.now.val)
    // A closed counterpart never reaches a milestone.
    assert_eq(beta.status, Open)
    assert_eq(counted(case.milestone("kb:/gate.md")), (1, 2, 0))
    assert_eq(case.versions.reads, 2)
    assert_eq(case.github.calls.length(), 0)
  })
}

///|
async test "the newest facts win in either order when an issue moves between milestones" {
  let documents = [("a.md", "a", 1, 2), ("b.md", "b", 2, 1)].map(info => {
    let (file, id, first, second) = info
    (
      file,
      milestone_text(
        id,
        id,
        fields="maps_to: [\"\{version_address(first)}\", \"\{version_address(second)}\"]\n",
      ),
    )
  })
  with_counterparts(documents, async fn(case) {
    let old : @app.AttachedWork = {
      title: "Old",
      status: Open,
      pull_request: false,
      source: "Test version",
      reference: "A",
      url: None,
    }
    let fresh = { ..old, title: "New", status: Closed, }
    case.versions.answer_with(1, items=[Described(outside_item("A"), old)])
    case.versions.answer_with(2, items=[])
    case.refresh()
    case.now.val += 1000L
    case.versions.fail_with(1, "Offline")
    case.versions.answer_with(2, items=[Described(outside_item("A"), fresh)])
    case.refresh()
    for name in ["kb:/a.md", "kb:/b.md"] {
      assert_eq(case.milestone(name).attached, [fresh])
    }
  })
}

///|
async test "a failure keeps the earlier facts and names the reason" {
  let files = [
    (
      "beta.md",
      milestone_text(
        "Beta",
        "beta",
        fields="maps_to: https://tracker.example/versions/1\n",
      ),
    ),
    (
      "later.md",
      milestone_text(
        "Later",
        "later",
        fields="maps_to: [\"https://tracker.example/versions/9\", \"https://other.example/1\"]\n",
      ),
    ),
  ]
  with_counterparts(files, async fn(case) {
    case.versions.answer_with(1, items=[outside_item("A")])
    case.refresh()
    let later = case.milestone("kb:/later.md")
    assert_eq(counted(later), (0, 0, 0))
    assert_eq(
      later.counterparts[0].reading,
      NotRead("The tracker has no such version."),
    )
    assert_eq(later.counterparts[1].reading, NoReader)
    let read_at = case.now.val
    case.versions.fail_with(1, "The tracker is closed for the night.")
    // Facts of the last minute are not old.
    case.now.val = read_at + 59_999L
    case.refresh(which=Old)
    guard case.milestone("kb:/beta.md").counterparts[0].reading
      is Read({ problem: None, .. }) else {
      fail("the facts are old after 59 seconds")
    }
    case.now.val = read_at + 60_000L
    case.refresh(which=Old)
    let beta = case.milestone("kb:/beta.md")
    guard beta.counterparts[0].reading is Read(facts) else {
      fail("the earlier facts are gone")
    }
    assert_eq(facts.read_at.to_int64(), read_at)
    assert_eq(facts.problem, Some("The tracker is closed for the night."))
    assert_eq(counted(beta), (1, 0, 0))
    // After a failure, the next open of the view reads again.
    case.versions.answer_with(1, items=[outside_item("A"), outside_item("B")])
    case.refresh(which=Old)
    assert_eq(counted(case.milestone("kb:/beta.md")), (2, 0, 0))
  })
}

///|
async test "a GitHub milestone is read with its fixed query" {
  let reply =
    #|{"data":{"repository":{"nameWithOwner":"acme/billing","milestone":{"number":7,"title":"Corrections","state":"CLOSED","closedItems":{"totalCount":1},"items":{"totalCount":1,"pageInfo":{"hasNextPage":false,"endCursor":"YQ=="},"nodes":[{"id":"I_1"}]},"mergedPulls":{"totalCount":1},"pulls":{"totalCount":1,"pageInfo":{"hasNextPage":false,"endCursor":"YQ=="},"nodes":[{"number":3,"merged":true}]}}}}}
  let files = [
    (
      "beta.md",
      milestone_text(
        "Beta",
        "beta",
        fields="maps_to: https://github.com/acme/billing/milestone/7\n",
      ),
    ),
  ]
  with_counterparts(
    files,
    async fn(case) {
      case.refresh()
      let beta = case.milestone("kb:/beta.md")
      assert_eq(counted(beta), (1, 1, 1))
      assert_eq(beta.counterparts[0].platform, Some("GitHub milestone"))
      // Each issue and each pull request is complete, and nobody recorded it.
      assert_eq(beta.status, Open)
      assert_eq(beta.outcome, None)
      guard case.github.calls is [call] else { fail("not one call") }
      assert_eq(tool_refusal(call), None)
      assert_true(tool_refusal({ ..call, stdin: "x", }) is Some(_))
      assert_true(tool_refusal({ ..call, output: RawBytes, }) is Some(_))
    },
    reply=_ => Exited(code=0, stdout=reply, stderr=""),
  )
}

///|
fn outside_issue(id : String) -> @workflow_ledger.LedgerEntityRef raise {
  WorkItem(
    project=plan_project(),
    work_item_id=@workflow_ledger.WorkItemKey(id),
  )
}

///|
fn ledger_pull(
  number : Int32,
  repository : String,
) -> @workflow_ledger.LedgerEntityRef raise {
  PullRequest(
    project=plan_project(),
    forge=@workflow_ledger.ForgeHost("github.com"),
    repository=@workflow_ledger.RepositorySlug(repository),
    number=@workflow_ledger.PullRequestNumber(number),
  )
}

///|
fn contribution(
  id : String,
  from_ref : @workflow_ledger.LedgerEntityRef,
  to_ref : @workflow_ledger.LedgerEntityRef,
) -> @workflow_ledger.LedgerLinkEvent raise {
  LinkAdded(
    fact_id=@workflow_ledger.FactId("f-\{id}"),
    link_id=@workflow_ledger.LinkId(id),
    from_ref~,
    to_ref~,
    relation=ContributesTo,
    provenance=plan_provenance("pm:alex"),
  )
}

///|
test "an item counts one time by each name that the ledger has for it" {
  let first = outside_issue("issue-in-a")
  let second = outside_issue("issue-in-b")
  let facts = plan_facts([
    // A person linked the issue as the second workspace knows it.
    contribution("a", second, plan_entity()),
    // Work for the issue, recorded in the first workspace.
    contribution("b", ledger_pull(1, "acme/billing"), first),
    contribution("c", ledger_pull(2, "Acme/Billing"), plan_entity()),
    // A circle.
    contribution("d", first, ledger_pull(1, "acme/billing")),
  ])
  guard facts is Ok(facts) else { fail("no facts") }
  let outside = [
    @workflow_ledger.OutsideWork(first, others=[second]),
    @workflow_ledger.OutsideWork(ledger_pull(2, "acme/billing"), merged=true),
    @workflow_ledger.OutsideWork(first, others=[second]),
  ]
  let root = plan_entity()
  let count = (outside : ReadOnlyArray[@workflow_ledger.OutsideWork]) => {
    let work = facts.state.contributing_work_with([(root, outside)])[0]
    (
      work.work_items.length(),
      work.pull_requests.length(),
      work.merged_pull_requests.length(),
    )
  }
  assert_eq(count([]), (1, 1, 0))
  assert_eq(count(ReadOnlyArray::from_array(outside)), (1, 2, 1))
  assert_eq(count(ReadOnlyArray::from_array(outside.rev())), (1, 2, 1))
}

///|
test "an unreadable ledger keeps the work unknown and the facts of the counterpart" {
  let counterpart = @app.PlanningCounterpart::{
    address: version_address(1),
    platform: Some("Test version"),
    reading: NotRead("No answer."),
  }
  let item = @workflow_ledger.OutsideWork(outside_issue("issue-1"))
  let report = planning_report(
    {
      attached: true,
      workspace: {
        project: plan_project(),
        workspace: @app.WorkspaceId("urn:mc:ws:plans-11223344"),
      },
      scope: Private,
    },
    {
      roadmaps: [],
      milestones: [plan_milestone(None)],
      workstreams: [],
      subtypes: [],
      problems: [],
    },
    Err((Damaged, "A record is damaged.")),
    today="2027-01-01",
    counterparts=_ => { shown: [counterpart], work: [item], details: Map([]), },
  )
  assert_eq(report.milestones[0].work, Unknown("A record is damaged."))
  assert_eq(report.milestones[0].counterparts, [counterpart])
}

///|
fn snapshot_of(title : String) -> @core.CounterpartSnapshot {
  {
    title,
    address: @core.CounterpartAddress::standard(
      @planning.MappedAddress::parse(version_address(1)).unwrap(),
    ),
    state: Open,
    totals: {
      work_items: 0,
      closed_work_items: 0,
      pull_requests: 0,
      merged_pull_requests: 0,
    },
    items: All([]),
  }
}

///|
async test "the server runs four reads at one time and joins the requests that wait" {
  @async.with_task_group(async fn(group) {
    let store = CounterpartStore()
    let running = Ref(0)
    let most = Ref(0)
    let reads : Map[String, Int32] = Map([])
    let items = Array::makei(10, i => {
      let key = "v\{i}"
      CounterpartToRead::{
        key,
        read: () => {
          reads[key] = reads.get(key).unwrap_or(0) + 1
          running.val += 1
          most.val = @cmp.maximum(most.val, running.val)
          @async.sleep(20)
          running.val -= 1
          Ok(snapshot_of(key))
        },
      }
    })
    let at = millis(1000L)
    @async.with_task_group(requests => {
      for _ in 0..<3 {
        requests.spawn_bg(() => {
          store.refresh(
            items[:],
            which=Every,
            spawn=run => group.spawn_bg(run, no_wait=true),
            now=() => at,
          )
        })
      }
    })
    assert_eq(most.val, 4)
    // The three requests came before the first read started.
    assert_eq(reads.values().collect(), Array::make(10, 1))
  })
}

///|
async test "a request during a read gets a read that starts after it" {
  @async.with_task_group(async fn(group) {
    let store = CounterpartStore()
    let title = Ref("before")
    let started = Ref(false)
    let go_on = Ref(false)
    let reads = Ref(0)
    let item = CounterpartToRead::{
      key: "v",
      read: () => {
        let seen = title.val
        reads.val += 1
        started.val = true
        while !go_on.val {
          @async.sleep(5)
        }
        Ok(snapshot_of(seen))
      },
    }
    let at = millis(1000L)
    let refresh = async fn() -> Unit {
      store.refresh(
        [item][:],
        which=Every,
        spawn=run => group.spawn_bg(run, no_wait=true),
        now=() => at,
      )
    }
    @async.with_task_group(requests => {
      requests.spawn_bg(refresh)
      while !started.val {
        @async.sleep(5)
      }
      title.val = "after"
      requests.spawn_bg(refresh)
      requests.spawn_bg(refresh)
      @async.sleep(20)
      go_on.val = true
    })
    assert_eq(reads.val, 2)
    guard store.reading("v") is Read(facts) else { fail("no facts") }
    assert_eq(facts.title, "after")
  })
}

///|
async test "two refreshes read 60 counterparts and the first one names the rest" {
  @async.with_task_group(async fn(group) {
    let store = CounterpartStore()
    let reads : Map[String, Int32] = Map([])
    let now = Ref(1000L)
    let items = Array::makei(60, i => {
      let key = "v\{i}"
      CounterpartToRead::{
        key,
        read: () => {
          reads[key] = reads.get(key).unwrap_or(0) + 1
          Ok(snapshot_of(key))
        },
      }
    })
    let refresh = async fn() -> Unit {
      store.refresh(
        items[:],
        which=Every,
        spawn=run => group.spawn_bg(run, no_wait=true),
        now=() => @app.UnixMillis(now.val) catch { _ => abort("a time") },
      )
    }
    refresh()
    assert_eq(reads.length(), 50)
    let named = items.filter(item => {
      store.reading(item.key) is NotRead(reason) &&
      reason.contains("at most 50")
    })
    assert_eq(named.length(), 10)
    now.val = 2000L
    refresh()
    assert_eq(reads.length(), 60)
    assert_true(items.iter().all(item => store.reading(item.key) is Read(_)))
  })
}

///|
async test "a queued read expires while all slots are occupied" {
  @async.with_task_group(async fn(group) {
    let store = CounterpartStore(budget=Duration(100))
    let go_on = Ref(false)
    let started = Ref(0)
    let at = millis(1000L)
    let items = ["a", "b", "c", "d", "e"].map(key => CounterpartToRead::{
      key,
      read: () => {
        started.val += 1
        while !go_on.val {
          @async.sleep(5)
        }
        Ok(snapshot_of(key))
      },
    })
    store.refresh(
      items[:],
      which=Every,
      spawn=run => group.spawn_bg(run, no_wait=true),
      now=() => at,
    )
    go_on.val = true
    while items.iter().any(i => store.entry(i.key).active) {
      @async.sleep(5)
    }
    assert_eq(started.val, 4)
    assert_true(store.reading("e") is NotRead(_))
  })
}

///|
async test "a refresh ends at its limit and a late answer still counts" {
  @async.with_task_group(async fn(group) {
    let store = CounterpartStore(budget=Duration(50))
    let go_on = Ref(false)
    let item = CounterpartToRead::{
      key: "v",
      read: () => {
        while !go_on.val {
          @async.sleep(5)
        }
        Ok(snapshot_of("late"))
      },
    }
    let at = millis(1000L)
    store.refresh(
      [item][:],
      which=Every,
      spawn=run => group.spawn_bg(run, no_wait=true),
      now=() => at,
    )
    guard store.reading("v") is NotRead(reason) else { fail("an answer") }
    assert_true(reason.contains("did not answer in time"))
    go_on.val = true
    while !(store.reading("v") is Read(_)) {
      @async.sleep(5)
    }
  })
}

///|
async test "the example project reads no outside platform" {
  let files = [
    (
      "beta.md",
      milestone_text(
        "Beta",
        "beta",
        fields="maps_to: [\"https://tracker.example/versions/1\", \"https://github.com/acme/billing/milestone/7\"]\n",
      ),
    ),
  ]
  with_counterparts(
    files,
    async fn(case) {
      case.versions.answer_with(1, items=[outside_item("A")])
      case.refresh()
      let beta = case.milestone("kb:/beta.md")
      assert_eq(counted(beta), (0, 0, 0))
      assert_eq(beta.counterparts.length(), 2)
      for counterpart in beta.counterparts {
        assert_eq(counterpart.reading, NotRead(demo_counterpart_reason))
      }
      assert_eq(case.versions.reads, 0)
      assert_eq(case.github.calls.length(), 0)
    },
    demo=true,
  )
}
