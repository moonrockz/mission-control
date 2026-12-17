// Property-based laws for Group 2 workflow ledger links, observations,
// release outcomes, corrections, and live-run execution parent preservation
// (`add-workflow-ledger` Task 2.1) across all four MoonBit targets
// (`wasm`, `wasm-gc`, `js`, `native`).

///|
fn gen_effort_kind(dice : Dice) -> @workflow_ledger.EffortKind {
  let pool : ReadOnlyArray[@workflow_ledger.EffortKind] = [
    Epic,
    Sprint,
    Spree,
    Workstream,
    Campaign,
  ]
  dice.pick(pool)
}

///|
/// A kind that a stored record can have: a built-in kind, a kind that a project
/// declares, or a kind of a later version.
fn gen_recorded_effort_kind(dice : Dice) -> @workflow_ledger.EffortKind {
  let hex = gen_hex(dice, 6)
  let kind : @app.WireEffortKind = match dice.roll(5) {
    0 | 1 => return gen_effort_kind(dice)
    // A kind of earlier versions, which the ledger only reads.
    4 => FeaturePush
    2 =>
      Declared(
        @app.DeclaredEffortKind(
          iri="https://acme.example/terms#\{hex}",
          label="Kind \{hex}",
          ancestor=dice.pick(@app.EffortKindAncestor::all()),
        ),
      ) catch {
        _ => panic()
      }
    _ => {
      let later : Json = if dice.roll(2) == 0 {
        Json::string("Later \{hex}")
      } else {
        Json::object({
          "Later": Json::object({
            "z": Json::string(hex),
            "a": Json::number(dice.roll(9).to_double()),
          }),
        })
      }
      @json.from_json(later) catch {
        _ => panic()
      }
    }
  }
  @workflow_ledger.EffortKind::of_wire(kind)
}

///|
/// An entity of a stored record, whose effort can have each recorded kind.
fn gen_recorded_entity_ref(
  dice : Dice,
  project : @app.ProjectId,
) -> @workflow_ledger.LedgerEntityRef {
  match gen_entity_ref(dice, project) {
    Effort(project~, effort_id~, ..) =>
      Effort(project~, effort_id~, kind=gen_recorded_effort_kind(dice))
    Artifact(..) as artifact =>
      if dice.roll(2) == 0 {
        Milestone(project~, milestone_id=gen_milestone_id(dice))
      } else {
        artifact
      }
    other => other
  }
}

///|
fn gen_milestone_id(dice : Dice) -> @workflow_ledger.MilestoneId {
  @workflow_ledger.MilestoneId("m-\{gen_hex(dice, 6)}") catch {
    _ => panic()
  }
}

///|
fn gen_effort_id(dice : Dice, prefix : String) -> @workflow_ledger.EffortId {
  let hex = gen_hex(dice, 6)
  @workflow_ledger.EffortId("\{prefix}-\{hex}") catch {
    _ => panic()
  }
}

///|
fn gen_work_item_key(dice : Dice) -> @workflow_ledger.WorkItemKey {
  let hex = gen_hex(dice, 6)
  @workflow_ledger.WorkItemKey("bead-\{hex}") catch {
    _ => panic()
  }
}

///|
fn gen_live_run_id(dice : Dice, prefix : String) -> @app.LiveRunId {
  let hex = gen_hex(dice, 6)
  @app.LiveRunId("\{prefix}-\{hex}") catch {
    _ => panic()
  }
}

///|
fn gen_forge_host(dice : Dice) -> @workflow_ledger.ForgeHost {
  let pool : ReadOnlyArray[String] = [
    "github.com", "gitlab.com", "codeberg.org",
  ]
  @workflow_ledger.ForgeHost(dice.pick(pool)) catch {
    _ => panic()
  }
}

///|
fn gen_repo_slug(dice : Dice) -> @workflow_ledger.RepositorySlug {
  let owners : ReadOnlyArray[String] = ["acme", "moonrockz", "ops"]
  let repos : ReadOnlyArray[String] = [
    "search-lib", "search-cli", "mobile-app", "indexer",
  ]
  @workflow_ledger.RepositorySlug("\{dice.pick(owners)}/\{dice.pick(repos)}") catch {
    _ => panic()
  }
}

///|
fn gen_pr_number(dice : Dice) -> @workflow_ledger.PullRequestNumber {
  let n = dice.roll(500) + 1
  @workflow_ledger.PullRequestNumber(n) catch {
    _ => panic()
  }
}

///|
fn gen_release_tag(dice : Dice) -> @workflow_ledger.ReleaseTag {
  let major = dice.roll(5)
  let minor = dice.roll(20)
  let patch = dice.roll(10)
  @workflow_ledger.ReleaseTag("v\{major}.\{minor}.\{patch}") catch {
    _ => panic()
  }
}

///|
fn gen_link_id(dice : Dice, prefix : String) -> @workflow_ledger.LinkId {
  let hex = gen_hex(dice, 6)
  @workflow_ledger.LinkId("\{prefix}-\{hex}") catch {
    _ => panic()
  }
}

///|
fn gen_provenance(dice : Dice) -> @workflow_ledger.ObservationProvenance {
  let sources : ReadOnlyArray[String] = [
    "github.com", "mission-control", "agent-note", "ci-runner",
  ]
  let source = @workflow_ledger.SourceAuthorityId(dice.pick(sources)) catch {
    _ => panic()
  }
  let source_revision = @workflow_ledger.SourceRevision(
    "rev-\{gen_hex(dice, 6)}",
  ) catch {
    _ => panic()
  }
  let observed_at = gen_millis(dice, dice.roll(10))
  let effective_at : @app.UnixMillis? = if dice.roll(2) == 0 {
    None
  } else {
    Some(observed_at)
  }
  @workflow_ledger.ObservationProvenance(
    producer=gen_producer(dice),
    source~,
    source_revision~,
    observed_at~,
    effective_at~,
    rationale=gen_rationale(dice),
  )
}

///|
fn gen_entity_ref(
  dice : Dice,
  project : @app.ProjectId,
) -> @workflow_ledger.LedgerEntityRef {
  match dice.roll(7) {
    0 =>
      Effort(
        project~,
        effort_id=gen_effort_id(dice, "eff"),
        kind=gen_effort_kind(dice),
      )
    1 => WorkItem(project~, work_item_id=gen_work_item_key(dice))
    2 => LiveRun(project~, run_id=gen_live_run_id(dice, "run"))
    3 =>
      PullRequest(
        project~,
        forge=gen_forge_host(dice),
        repository=gen_repo_slug(dice),
        number=gen_pr_number(dice),
      )
    4 =>
      Release(
        project~,
        forge=gen_forge_host(dice),
        repository=gen_repo_slug(dice),
        tag=gen_release_tag(dice),
      )
    5 =>
      DiscoveryRevision(
        project~,
        discovery_id=gen_discovery_id(dice),
        revision=@workflow_ledger.RevisionNumber(dice.roll(10) + 1) catch {
          _ => panic()
        },
      )
    _ =>
      Artifact(
        project~,
        source=@workflow_ledger.SourceAuthorityId("ci-runner") catch {
          _ => panic()
        },
        source_ref=gen_source_ref(dice),
      )
  }
}

///|
fn apply_link_cmd(
  state : @workflow_ledger.LedgerLinkState,
  cmd : @workflow_ledger.LedgerLinkCommand,
  ts : @app.UnixMillis,
) -> (
  @workflow_ledger.LedgerLinkState,
  ReadOnlyArray[@workflow_ledger.LedgerLinkEvent],
)? {
  match @workflow_ledger.decide_links(state, cmd) {
    Err(_) => None
    Ok(events) => {
      let mut cur = state
      let mut seq = state.last_sequence()
      for ev in events {
        seq += 1L
        let stored = @workflow_ledger.StoredLinkEvent(
          sequence=seq,
          recorded_at=ts,
          event=ev,
        ) catch {
          _ => panic()
        }
        cur = cur.apply_checked(stored) catch { _ => panic() }
      }
      Some((cur, events))
    }
  }
}

///|
fn gen_link_event(
  dice : Dice,
  project : @app.ProjectId,
) -> @workflow_ledger.LedgerLinkEvent {
  let prov = gen_provenance(dice)
  match dice.roll(5) {
    0 =>
      EffortRegistered(
        fact_id=gen_fact_id(dice, "eff"),
        project~,
        effort_id=gen_effort_id(dice, "eff"),
        kind=gen_recorded_effort_kind(dice),
        title=gen_title(dice),
        provenance=prov,
      )
    1 => {
      let rels : ReadOnlyArray[@workflow_ledger.LinkRelation] = [
        ContributesTo,
        DeliversRevision,
        ExecutesFor,
        ProducesArtifact,
        FeedbackFrom,
        Corrects,
      ]
      LinkAdded(
        fact_id=gen_fact_id(dice, "lnk"),
        link_id=gen_link_id(dice, "l"),
        from_ref=gen_recorded_entity_ref(dice, project),
        to_ref=gen_recorded_entity_ref(dice, project),
        relation=dice.pick(rels),
        provenance=prov,
      )
    }
    2 =>
      LinkRemoved(
        fact_id=gen_fact_id(dice, "rm"),
        link_id=gen_link_id(dice, "l"),
        provenance=prov,
      )
    3 => {
      let pr = @workflow_ledger.PullRequestRef(
        project~,
        forge=gen_forge_host(dice),
        repository=gen_repo_slug(dice),
        number=gen_pr_number(dice),
      )
      let rel = @workflow_ledger.ReleaseRef(
        project~,
        forge=gen_forge_host(dice),
        repository=gen_repo_slug(dice),
        tag=gen_release_tag(dice),
      )
      let obs : @workflow_ledger.LedgerObservationPayload = match dice.roll(5) {
        0 => {
          let states : ReadOnlyArray[@workflow_ledger.PullRequestObservedState] = [
            Open,
            Merged,
            ClosedUnmerged,
          ]
          PullRequestStateObserved(
            pr~,
            state=dice.pick(states),
            authoritative=dice.roll(2) == 0,
          )
        }
        1 => {
          let outs : ReadOnlyArray[@workflow_ledger.RunObservedOutcome] = [
            Running,
            Succeeded,
            Failed,
            Cancelled,
            Unknown,
          ]
          RunOutcomeObserved(
            run=@workflow_ledger.LiveRunRef(
              project~,
              run_id=gen_live_run_id(dice, "run"),
            ),
            outcome=dice.pick(outs),
          )
        }
        2 => {
          let delivered_revision : @workflow_ledger.DiscoveryRevisionRef? = if dice.roll(
              2,
            ) ==
            0 {
            None
          } else {
            Some(
              @workflow_ledger.DiscoveryRevisionRef(
                project~,
                discovery_id=gen_discovery_id(dice),
                revision=@workflow_ledger.RevisionNumber::first(),
              ),
            )
          }
          ReleasePublished(release=rel, delivered_revision~)
        }
        3 => {
          let gs : ReadOnlyArray[@workflow_ledger.GoalOutcomeStatus] = [
            Unknown,
            Achieved,
            PartiallyAchieved,
            NotAchieved,
          ]
          OutcomeAssessed(
            subject=if dice.roll(2) == 0 {
              rel.to_entity_ref()
            } else {
              gen_recorded_entity_ref(dice, project)
            },
            status=dice.pick(gs),
            summary=gen_rationale(dice),
          )
        }
        _ =>
          ReleaseFeedbackRecorded(
            release=rel,
            origin_discovery=gen_discovery_id(dice),
            origin_revision=@workflow_ledger.RevisionNumber::first(),
            followup_discovery=gen_discovery_id(dice),
            summary=gen_rationale(dice),
          )
      }
      ObservationRecorded(
        fact_id=gen_fact_id(dice, "obs"),
        observation=obs,
        provenance=prov,
      )
    }
    _ => {
      let res : @workflow_ledger.CorrectionResolution = match dice.roll(4) {
        0 => Superseded
        1 => Retracted
        2 => Disputed(authoritative_fact=None)
        _ => Disputed(authoritative_fact=Some(gen_fact_id(dice, "auth")))
      }
      FactCorrected(
        fact_id=gen_fact_id(dice, "cor"),
        corrects_fact=gen_fact_id(dice, "old"),
        resolution=res,
        provenance=prov,
      )
    }
  }
}

///|
test "law: distinct counts hold across overlapping groups and distinct repositories" {
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ seeds.b ^ seeds.c)
      let proj = gen_project_id(dice)
      let ts = gen_millis(dice, 1)
      let prov = gen_provenance(dice)
      let mut state = @workflow_ledger.LedgerLinkState::initial(proj)

      let push_id = @workflow_ledger.EffortId("push-root") catch {
        _ => panic()
      }
      let epic_id = @workflow_ledger.EffortId("epic-a") catch { _ => panic() }
      let sprint_id = @workflow_ledger.EffortId("sprint-b") catch {
        _ => panic()
      }
      let camp_id = @workflow_ledger.EffortId("camp-shared") catch {
        _ => panic()
      }
      let push_ref = @workflow_ledger.LedgerEntityRef::Effort(
        project=proj,
        effort_id=push_id,
        kind=Workstream,
      )
      let epic_ref = @workflow_ledger.LedgerEntityRef::Effort(
        project=proj,
        effort_id=epic_id,
        kind=Epic,
      )
      let sprint_ref = @workflow_ledger.LedgerEntityRef::Effort(
        project=proj,
        effort_id=sprint_id,
        kind=Sprint,
      )
      let camp_ref = @workflow_ledger.LedgerEntityRef::Effort(
        project=proj,
        effort_id=camp_id,
        kind=Campaign,
      )
      let run_ref = @workflow_ledger.LedgerEntityRef::LiveRun(
        project=proj,
        run_id=gen_live_run_id(dice, "run"),
      )
      let wi_ref = @workflow_ledger.LedgerEntityRef::WorkItem(
        project=proj,
        work_item_id=gen_work_item_key(dice),
      )
      // Same PR number in TWO distinct repositories!
      let shared_pr_num = gen_pr_number(dice)
      let forge = gen_forge_host(dice)
      let repo_a = @workflow_ledger.RepositorySlug("acme/search-lib") catch {
        _ => panic()
      }
      let repo_b = @workflow_ledger.RepositorySlug("acme/search-cli") catch {
        _ => panic()
      }
      let pr_a_ref = @workflow_ledger.PullRequestRef(
        project=proj,
        forge~,
        repository=repo_a,
        number=shared_pr_num,
      )
      let pr_a = pr_a_ref.to_entity_ref()
      let pr_b = @workflow_ledger.LedgerEntityRef::PullRequest(
        project=proj,
        forge~,
        repository=repo_b,
        number=shared_pr_num,
      )

      let cmds : Array[@workflow_ledger.LedgerLinkCommand] = [
        RegisterEffort(
          fact_id=gen_fact_id(dice, "fe1"),
          project=proj,
          effort_id=push_id,
          kind=Workstream,
          title=gen_title(dice),
          provenance=prov,
        ),
        RegisterEffort(
          fact_id=gen_fact_id(dice, "fe2"),
          project=proj,
          effort_id=epic_id,
          kind=Epic,
          title=gen_title(dice),
          provenance=prov,
        ),
        RegisterEffort(
          fact_id=gen_fact_id(dice, "fe3"),
          project=proj,
          effort_id=sprint_id,
          kind=Sprint,
          title=gen_title(dice),
          provenance=prov,
        ),
        RegisterEffort(
          fact_id=gen_fact_id(dice, "fe4"),
          project=proj,
          effort_id=camp_id,
          kind=Campaign,
          title=gen_title(dice),
          provenance=prov,
        ),
        // Diamond paths: camp -> epic -> push AND camp -> sprint -> push AND camp -> push
        AddLink(
          fact_id=gen_fact_id(dice, "fl1"),
          link_id=gen_link_id(dice, "l1"),
          from_ref=camp_ref,
          to_ref=epic_ref,
          relation=ContributesTo,
          provenance=prov,
        ),
        AddLink(
          fact_id=gen_fact_id(dice, "fl2"),
          link_id=gen_link_id(dice, "l2"),
          from_ref=camp_ref,
          to_ref=sprint_ref,
          relation=ContributesTo,
          provenance=prov,
        ),
        AddLink(
          fact_id=gen_fact_id(dice, "fl3"),
          link_id=gen_link_id(dice, "l3"),
          from_ref=epic_ref,
          to_ref=push_ref,
          relation=ContributesTo,
          provenance=prov,
        ),
        AddLink(
          fact_id=gen_fact_id(dice, "fl4"),
          link_id=gen_link_id(dice, "l4"),
          from_ref=sprint_ref,
          to_ref=push_ref,
          relation=ContributesTo,
          provenance=prov,
        ),
        AddLink(
          fact_id=gen_fact_id(dice, "fl5"),
          link_id=gen_link_id(dice, "l5"),
          from_ref=camp_ref,
          to_ref=push_ref,
          relation=ContributesTo,
          provenance=prov,
        ),
        AddLink(
          fact_id=gen_fact_id(dice, "fl6"),
          link_id=gen_link_id(dice, "l6"),
          from_ref=wi_ref,
          to_ref=camp_ref,
          relation=ContributesTo,
          provenance=prov,
        ),
        AddLink(
          fact_id=gen_fact_id(dice, "fl7"),
          link_id=gen_link_id(dice, "l7"),
          from_ref=run_ref,
          to_ref=camp_ref,
          relation=ExecutesFor,
          provenance=prov,
        ),
        AddLink(
          fact_id=gen_fact_id(dice, "fl8"),
          link_id=gen_link_id(dice, "l8"),
          from_ref=run_ref,
          to_ref=pr_a,
          relation=ProducesArtifact,
          provenance=prov,
        ),
        AddLink(
          fact_id=gen_fact_id(dice, "fl9"),
          link_id=gen_link_id(dice, "l9"),
          from_ref=run_ref,
          to_ref=pr_b,
          relation=ProducesArtifact,
          provenance=prov,
        ),
        // Overlapping path to pr_a from wi_ref as well.
        AddLink(
          fact_id=gen_fact_id(dice, "fl10"),
          link_id=gen_link_id(dice, "l10"),
          from_ref=wi_ref,
          to_ref=pr_a,
          relation=ProducesArtifact,
          provenance=prov,
        ),
        RecordObservation(
          fact_id=gen_fact_id(dice, "fm1"),
          observation=PullRequestStateObserved(
            pr=pr_a_ref,
            state=Merged,
            authoritative=true,
          ),
          provenance=prov,
        ),
      ]
      for cmd in cmds {
        guard apply_link_cmd(state, cmd, ts) is Some((next, _)) else {
          fail("expected valid link command")
        }
        state = next
      }
      @expect.expect_all(s => {
        s
        .expect(state.distinct_work_items_for_effort(push_id).length())
        .to_equal(1)
        s.expect(state.distinct_runs_for_effort(push_id).length()).to_equal(1)
        s
        .expect(state.distinct_pull_requests_for_effort(push_id).length())
        .to_equal(2)
        s
        .expect(state.distinct_merged_prs_for_effort(push_id).length())
        .to_equal(1)
      })
    },
    count=120,
    max_size=24,
    max_shrinks=50,
    seed=7201,
  )
}

///|
test "law: cross-project references are always refused with zero events" {
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ seeds.b ^ seeds.c)
      let proj_a = gen_project_id(dice)
      let mut proj_b = gen_project_id(dice)
      if proj_b == proj_a {
        proj_b = @app.ProjectId("urn:mc:proj:other-ffffffff") catch {
          _ => panic()
        }
      }
      let state = @workflow_ledger.LedgerLinkState::initial(proj_a)
      let prov = gen_provenance(dice)
      let local_ref = gen_entity_ref(dice, proj_a)
      let foreign_ref = gen_entity_ref(dice, proj_b)
      let link_res = @workflow_ledger.decide_links(
        state,
        AddLink(
          fact_id=gen_fact_id(dice, "fx"),
          link_id=gen_link_id(dice, "lx"),
          from_ref=local_ref,
          to_ref=foreign_ref,
          relation=ContributesTo,
          provenance=prov,
        ),
      )
      let effort_res = @workflow_ledger.decide_links(
        state,
        RegisterEffort(
          fact_id=gen_fact_id(dice, "fe"),
          project=proj_b,
          effort_id=gen_effort_id(dice, "eff"),
          kind=gen_effort_kind(dice),
          title=gen_title(dice),
          provenance=prov,
        ),
      )
      let obs_res = @workflow_ledger.decide_links(
        state,
        RecordObservation(
          fact_id=gen_fact_id(dice, "fo"),
          observation=OutcomeAssessed(
            subject=foreign_ref,
            status=Achieved,
            summary=gen_rationale(dice),
          ),
          provenance=prov,
        ),
      )
      let run_obs_res = @workflow_ledger.decide_links(
        state,
        RecordObservation(
          fact_id=gen_fact_id(dice, "frun"),
          observation=RunOutcomeObserved(
            run=@workflow_ledger.LiveRunRef(
              project=proj_b,
              run_id=gen_live_run_id(dice, "run"),
            ),
            outcome=Succeeded,
          ),
          provenance=prov,
        ),
      )
      @expect.expect_all(s => {
        s.expect(link_res is Err(CrossProjectBoundary(..))).to_be_true()
        s.expect(effort_res is Err(CrossProjectBoundary(..))).to_be_true()
        s.expect(obs_res is Err(CrossProjectBoundary(..))).to_be_true()
        s.expect(run_obs_res is Err(CrossProjectBoundary(..))).to_be_true()
      })
    },
    count=120,
    max_size=24,
    max_shrinks=50,
    seed=7202,
  )
}

///|
test "law: duplicate links and duplicate observations are idempotent no-ops" {
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ seeds.b ^ seeds.c)
      let proj = gen_project_id(dice)
      let ts = gen_millis(dice, 2)
      let prov = gen_provenance(dice)
      let state0 = @workflow_ledger.LedgerLinkState::initial(proj)
      let a = gen_entity_ref(dice, proj)
      let b = gen_entity_ref(dice, proj)
      let pr = @workflow_ledger.PullRequestRef(
        project=proj,
        forge=gen_forge_host(dice),
        repository=gen_repo_slug(dice),
        number=gen_pr_number(dice),
      )
      guard apply_link_cmd(
          state0,
          AddLink(
            fact_id=gen_fact_id(dice, "f1"),
            link_id=gen_link_id(dice, "l1"),
            from_ref=a,
            to_ref=b,
            relation=ContributesTo,
            provenance=prov,
          ),
          ts,
        )
        is Some((s1, ev1)) else {
        fail("expected initial link accepted")
      }
      guard apply_link_cmd(
          s1,
          AddLink(
            fact_id=gen_fact_id(dice, "f2"),
            link_id=gen_link_id(dice, "l2"),
            from_ref=a,
            to_ref=b,
            relation=ContributesTo,
            provenance=prov,
          ),
          ts,
        )
        is Some((s2, ev2)) else {
        fail("expected duplicate link no-op")
      }
      guard apply_link_cmd(
          s2,
          RecordObservation(
            fact_id=gen_fact_id(dice, "fm1"),
            observation=PullRequestStateObserved(
              pr~,
              state=Merged,
              authoritative=true,
            ),
            provenance=prov,
          ),
          ts,
        )
        is Some((s3, ev3)) else {
        fail("expected first merge observation accepted")
      }
      guard apply_link_cmd(
          s3,
          RecordObservation(
            fact_id=gen_fact_id(dice, "fm2"),
            observation=PullRequestStateObserved(
              pr~,
              state=Merged,
              authoritative=true,
            ),
            provenance=prov,
          ),
          ts,
        )
        is Some((s4, ev4)) else {
        fail("expected duplicate merge observation no-op")
      }
      @expect.expect_all(s => {
        s.expect(ev1.length()).to_equal(1)
        s.expect(ev2.length()).to_equal(0)
        s.expect(s2).to_equal(s1)
        s.expect(ev3.length()).to_equal(1)
        s.expect(ev4.length()).to_equal(0)
        s.expect(s4).to_equal(s3)
      })
    },
    count=120,
    max_size=24,
    max_shrinks=50,
    seed=7203,
  )
}

///|
test "law: link removal preserves history while excluding removed membership from counts" {
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ seeds.b ^ seeds.c)
      let proj = gen_project_id(dice)
      let ts = gen_millis(dice, 3)
      let prov = gen_provenance(dice)
      let state0 = @workflow_ledger.LedgerLinkState::initial(proj)
      let eff_id = gen_effort_id(dice, "eff")
      let eff_kind = gen_effort_kind(dice)
      let eff_ref = @workflow_ledger.LedgerEntityRef::Effort(
        project=proj,
        effort_id=eff_id,
        kind=eff_kind,
      )
      let wi_ref = @workflow_ledger.LedgerEntityRef::WorkItem(
        project=proj,
        work_item_id=gen_work_item_key(dice),
      )
      let lid = gen_link_id(dice, "lnk")
      guard apply_link_cmd(
          state0,
          RegisterEffort(
            fact_id=gen_fact_id(dice, "fe"),
            project=proj,
            effort_id=eff_id,
            kind=eff_kind,
            title=gen_title(dice),
            provenance=prov,
          ),
          ts,
        )
        is Some((s1, _)) else {
        fail("expected effort registered")
      }
      guard apply_link_cmd(
          s1,
          AddLink(
            fact_id=gen_fact_id(dice, "fa"),
            link_id=lid,
            from_ref=wi_ref,
            to_ref=eff_ref,
            relation=ContributesTo,
            provenance=prov,
          ),
          ts,
        )
        is Some((s2, _)) else {
        fail("expected link added")
      }
      guard apply_link_cmd(
          s2,
          RemoveLink(
            fact_id=gen_fact_id(dice, "fr"),
            link_id=lid,
            provenance=prov,
          ),
          ts,
        )
        is Some((s3, ev_rm)) else {
        fail("expected link removed")
      }
      let second_rm = @workflow_ledger.decide_links(
        s3,
        RemoveLink(
          fact_id=gen_fact_id(dice, "fr2"),
          link_id=lid,
          provenance=prov,
        ),
      )
      let preserved = s3
        .links()
        .iter()
        .any(l => l.link_id() == lid && l.lifecycle() is Removed(..))
      @expect.expect_all(s => {
        s.expect(ev_rm.length()).to_equal(1)
        s.expect(s2.distinct_work_items_for_effort(eff_id).length()).to_equal(1)
        s.expect(s3.distinct_work_items_for_effort(eff_id).length()).to_equal(0)
        s.expect(s3.active_links().length()).to_equal(0)
        s.expect(preserved).to_be_true()
        s.expect(second_rm is Err(LinkAlreadyRemoved(..))).to_be_true()
      })
    },
    count=120,
    max_size=24,
    max_shrinks=50,
    seed=7204,
  )
}

///|
test "law: linking a live run to overlapping efforts leaves live run execution parent unchanged" {
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ seeds.b ^ seeds.c)
      let proj = gen_project_id(dice)
      let ts = gen_millis(dice, 4)
      let prov = gen_provenance(dice)
      let parent_id = gen_live_run_id(dice, "parent")
      let child_id = gen_live_run_id(dice, "child")
      let wf = @app.WireWorkflowName("standard") catch { _ => panic() }
      let digest = @app.WorkflowDigest(
        "sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
      ) catch {
        _ => panic()
      }
      let stage = @app.WireStageId("implement") catch { _ => panic() }
      let binding = @app.LiveRunBinding(
        level=SubWorkflow,
        parent_run_id=parent_id,
        parent_stage_id=stage,
      ) catch {
        _ => panic()
      }
      let child_live_before = @runs.fold_live_run_events([
        RunStarted(
          project=proj,
          run_id=child_id,
          binding~,
          workflow=wf,
          workflow_digest=digest,
          initial_triggers=[],
          stage~,
          step=None,
          policy=None,
          started_at=ts,
        ),
      ])
      // Link the child run into all 5 overlapping planning effort kinds in the ledger.
      let mut link_state = @workflow_ledger.LedgerLinkState::initial(proj)
      let child_ref = @workflow_ledger.LedgerEntityRef::LiveRun(
        project=proj,
        run_id=child_id,
      )
      let kinds : ReadOnlyArray[@workflow_ledger.EffortKind] = [
        Epic,
        Sprint,
        Spree,
        Workstream,
        Campaign,
      ]
      for idx in 0..<kinds.length() {
        let eid = gen_effort_id(dice, "e\{idx}")
        let kind = kinds[idx]
        guard apply_link_cmd(
            link_state,
            RegisterEffort(
              fact_id=gen_fact_id(dice, "fe\{idx}"),
              project=proj,
              effort_id=eid,
              kind~,
              title=gen_title(dice),
              provenance=prov,
            ),
            ts,
          )
          is Some((s_eff, _)) else {
          fail("expected effort registered")
        }
        guard apply_link_cmd(
            s_eff,
            AddLink(
              fact_id=gen_fact_id(dice, "fl\{idx}"),
              link_id=gen_link_id(dice, "l\{idx}"),
              from_ref=child_ref,
              to_ref=Effort(project=proj, effort_id=eid, kind~),
              relation=ExecutesFor,
              provenance=prov,
            ),
            ts,
          )
          is Some((s_lnk, _)) else {
          fail("expected run link added")
        }
        link_state = s_lnk
      }
      let parent_after = child_live_before
        .binding()
        .bind(b => b.parent_run_id())
      @expect.expect_all(s => {
        s
        .expect(link_state.groups_for_entity(child_ref).length())
        .to_equal(kinds.length())
        s.expect(parent_after).to_equal(Some(parent_id))
      })
    },
    count=80,
    max_size=24,
    max_shrinks=50,
    seed=7205,
  )
}

///|
test "law: releases stay unknown until assessed and disputes never authorize gates" {
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ seeds.b ^ seeds.c)
      let proj = gen_project_id(dice)
      let ts = gen_millis(dice, 5)
      let prov = gen_provenance(dice)
      let state0 = @workflow_ledger.LedgerLinkState::initial(proj)
      let pr = @workflow_ledger.PullRequestRef(
        project=proj,
        forge=gen_forge_host(dice),
        repository=gen_repo_slug(dice),
        number=gen_pr_number(dice),
      )
      let rel = @workflow_ledger.ReleaseRef(
        project=proj,
        forge=gen_forge_host(dice),
        repository=gen_repo_slug(dice),
        tag=gen_release_tag(dice),
      )
      let claim_fid = gen_fact_id(dice, "claim")
      let bad_auth_fid = gen_fact_id(dice, "badauth")
      guard apply_link_cmd(
          state0,
          RecordObservation(
            fact_id=gen_fact_id(dice, "rel"),
            observation=ReleasePublished(release=rel, delivered_revision=None),
            provenance=prov,
          ),
          ts,
        )
        is Some((s1, _)) else {
        fail("expected release published")
      }
      guard apply_link_cmd(
          s1,
          RecordObservation(
            fact_id=gen_fact_id(dice, "forge"),
            observation=PullRequestStateObserved(
              pr~,
              state=Open,
              authoritative=true,
            ),
            provenance=prov,
          ),
          ts,
        )
        is Some((s2, _)) else {
        fail("expected forge state observed")
      }
      guard apply_link_cmd(
          s2,
          RecordObservation(
            fact_id=bad_auth_fid,
            observation=PullRequestStateObserved(
              pr~,
              state=Merged,
              authoritative=true,
            ),
            provenance=prov,
          ),
          ts,
        )
        is Some((s2b, _)) else {
        fail("expected mistaken authoritative merged")
      }
      guard apply_link_cmd(
          s2b,
          CorrectFact(
            fact_id=gen_fact_id(dice, "ret"),
            corrects_fact=bad_auth_fid,
            resolution=Retracted,
            provenance=prov,
          ),
          ts,
        )
        is Some((s2c, _)) else {
        fail("expected retract of mistaken authoritative merged")
      }
      guard apply_link_cmd(
          s2c,
          RecordObservation(
            fact_id=claim_fid,
            observation=PullRequestStateObserved(
              pr~,
              state=Merged,
              authoritative=false,
            ),
            provenance=prov,
          ),
          ts,
        )
        is Some((s3, _)) else {
        fail("expected claim recorded")
      }
      let discs = s3.discrepancies()
      let claim_ev = @workflow_ledger.EvidenceRef(claim_fid.as_str()) catch {
        _ => panic()
      }
      @expect.expect_all(s => {
        s
        .expect(s3.goal_outcome_for(rel.to_entity_ref()))
        .to_equal(@workflow_ledger.GoalOutcomeStatus::Unknown)
        s.expect(s3.is_pull_request_merged_undisputed(pr)).to_be_false()
        s.expect(discs.length()).to_equal(1)
        s.expect(discs[0].can_authorize_gate()).to_be_false()
        s
        .expect(s3.references_disputed_fact(claim_ev))
        .to_equal(Some(claim_fid))
      })
    },
    count=120,
    max_size=24,
    max_shrinks=50,
    seed=7206,
  )
}

///|
test "law: link event JSON codec round-trips with zero kind or type keys" {
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ seeds.b ^ seeds.c)
      let proj = gen_project_id(dice)
      let ev = gen_link_event(dice, proj)
      let encoded = @workflow_ledger.encode_link_event_json(ev)
      let decoded = @workflow_ledger.decode_link_event_json(encoded)
      @expect.expect_all(s => {
        s.expect(decoded).to_equal(ev)
        s.expect(has_forbidden_discriminator(encoded)).to_be_false()
      })
    },
    count=200,
    max_size=24,
    max_shrinks=50,
    seed=7207,
  )
}
