///|
fn[T : ToJson + @json.FromJson + Eq + @debug.Debug] assert_round_trip(
  value : T,
) -> Unit raise {
  let back : T = @json.from_json(
    @json.parse(ToJson::to_json(value).stringify()),
  )
  assert_eq(back, value)
}

///|
fn counterpart_facts(
  uncounted? : String,
  problem? : String,
) -> @app.CounterpartFacts raise {
  {
    title: "Corrections",
    address: "https://tracker.example/versions/7",
    state: Open,
    totals: {
      work_items: 14,
      closed_work_items: 9,
      pull_requests: 5,
      merged_pull_requests: 4,
    },
    read_at: @app.UnixMillis(1000L),
    uncounted,
    problem,
  }
}

///|
test "each state of a counterpart survives its JSON" {
  let readings : Array[@app.CounterpartReading] = [
    Read(counterpart_facts()),
    Read(counterpart_facts(uncounted="Too many.", problem="No answer.")),
    NotRead("No login."),
    NotReadYet,
    NoReader,
  ]
  for reading in readings {
    assert_round_trip(@app.PlanningCounterpart::{
      address: "https://tracker.example/versions/7",
      platform: Some("Test version"),
      reading,
    })
  }
  assert_round_trip(@app.PlanningCounterpart::{
    address: "https://tracker.example/versions/7",
    platform: None,
    reading: NoReader,
  })
}

///|
test "a person sees each reason why work is not counted" {
  fn of(reading : @app.CounterpartReading) -> @app.PlanningCounterpart {
    { address: "https://tracker.example/versions/7", platform: None, reading, }
  }
  let complete = of(Read(counterpart_facts()))
  assert_eq(complete.notice(), None)
  assert_true(complete.is_counted())
  assert_eq(complete.label(), "Corrections")
  let earlier = of(Read(counterpart_facts(problem="No answer.")))
  assert_true(earlier.is_counted())
  assert_eq(
    earlier.notice(),
    Some(
      "No answer. These facts are from the earlier read at \{counterpart_facts().read_at.iso8601()}.",
    ),
  )
  let large = of(Read(counterpart_facts(uncounted="Too many.")))
  assert_false(large.is_counted())
  assert_eq(large.notice(), Some("Too many."))
  for
    reading in (
      [NotRead("No login."), NotReadYet, NoReader] :
      Array[@app.CounterpartReading]) {
    let counterpart = of(reading)
    assert_false(counterpart.is_counted())
    assert_true(counterpart.notice() is Some(_))
    assert_eq(counterpart.label(), "https://tracker.example/versions/7")
  }
}

///|
test "the commands for a mapping survive their JSON" {
  let workspace = @app.WorkspaceRef::{
    project: docs_id(),
    workspace: main_ws_id(),
  }
  for which in ([Every, Old] : Array[@app.CounterpartRefresh]) {
    assert_round_trip(@app.RefreshCounterpartsRequest::{ workspace, which, })
  }
  assert_round_trip(@app.CounterpartsRefreshed::Done)
  assert_round_trip(@app.CounterpartsRefreshed::Unavailable("No plan."))
  for from in [None, Some("acme/billing")] {
    assert_round_trip(@app.ListCounterpartChoicesRequest::{ workspace, from, })
  }
  assert_round_trip(
    @app.CounterpartChoices::Platforms([
      {
        platform: "Test version",
        offer: Offered(
          place="billing",
          choices=[
            {
              address: "https://tracker.example/versions/7",
              title: "Corrections",
              due: Some("2027-03-31"),
            },
            {
              address: "https://tracker.example/versions/8",
              title: "Later",
              due: None,
            },
          ],
          more=true,
        ),
      },
      { platform: "GitHub milestone", offer: NotOffered("No login."), },
    ]),
  )
  assert_round_trip(@app.CounterpartChoices::Unavailable("No project."))
  let change = @app.MilestoneMappingRequest::{
    workspace,
    milestone: "kb:/plans/self-corrections.md",
    add: ["https://tracker.example/versions/7"],
    remove: [],
  }
  assert_round_trip(change)
  assert_round_trip(@app.SaveMilestoneMappingRequest::{
    change,
    expected_fingerprint: "sha256-1",
  })
  let ready = @app.MilestoneMapping::Ready({
    file: "kb/plans/self-corrections.md",
    fingerprint: "sha256-1",
    before: [],
    after: ["maps_to: [\"https://tracker.example/versions/7\"]"],
    added: [
      {
        address: "https://tracker.example/versions/7",
        platform: Some("Test version"),
        check: Found(title="Corrections", state=Closed),
      },
      {
        address: "https://other.example/1",
        platform: None,
        check: NotChecked("No reader."),
      },
    ],
  })
  for
    reply in [
      ready,
      Unchanged,
      ReadOnly(reason="A mount.", lines=["maps_to: []"]),
      Refused("No such milestone."),
    ] {
    assert_round_trip(reply)
    assert_round_trip(@app.MilestoneMappingSaved::NotSaved(reply))
  }
  assert_round_trip(
    @app.MilestoneMappingSaved::Saved("kb/plans/self-corrections.md"),
  )
}
