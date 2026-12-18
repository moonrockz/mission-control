// Pure four-target portable report folds and lineage verification for
// `add-workflow-ledger` Group 4 (`IDX-1` & `workflow-history/spec.md`):
// - Handoff & Ready backlog report (`build_handoffs_report`)
// - Effort progress report with cross-group deduplication and multi-path
//   attribution (`build_progress_report`)
// - Release & effort outcome report preserving Unknown outcomes with explicit
//   missing evidence (`build_outcomes_report`)
// - Full historical provenance report (`build_history_report`)
// - Pure same-version / prefix-replacement lineage detection
//   (`detect_prefix_lineage_mismatch`)
//
// Zero I/O, zero SQLite, zero ambient clocks — executes identically on wasm,
// wasm-gc, js, and native.

///|
/// Current projection schema version committed into SQLite index metadata and
/// exposed on every `WireReportFreshness`. Bumping this value triggers a clean
/// verified rebuild of any cached SQLite index (`IDX-1`).
pub let workflow_ledger_report_schema_version : Int32 = 1

///|
/// Strictly separated source inputs for `Private` vs `Published` reports so
/// published views can never observe private outside-Git drafts or unpublished
/// local records (`IDX-1`).
pub(all) enum ReportSourceBundle {
  PrivateSources(
    project~ : @app.ProjectId,
    discoveries~ : ReadOnlyArray[
      (DiscoveryId, ReadOnlyArray[StoredLedgerEvent]),
    ],
    links~ : ReadOnlyArray[StoredLinkEvent],
    published_commit_id~ : @app.WireGitCommitId?,
    published_history~ : @journal.History?,
    pending_conflicts~ : ReadOnlyArray[@journal.Conflict],
    repair_state~ : PrivateRepairState,
  )
  PublishedSources(
    project~ : @app.ProjectId,
    journal_configured~ : Bool,
    published_commit_id~ : @app.WireGitCommitId?,
    published_history~ : @journal.History?,
    pending_conflicts~ : ReadOnlyArray[@journal.Conflict],
    missing_reason~ : String?,
  )
}

///|
/// Returns the owning project URN of this report source bundle.
pub fn ReportSourceBundle::project(self : ReportSourceBundle) -> @app.ProjectId {
  match self {
    PrivateSources(project~, ..) | PublishedSources(project~, ..) => project
  }
}

///|
/// Returns the access scope (`Private` or `Published`) of this report source bundle.
pub fn ReportSourceBundle::scope(
  self : ReportSourceBundle,
) -> @app.WireReportScope {
  match self {
    PrivateSources(..) => Private
    PublishedSources(..) => Published
  }
}

///|
fn normalize_entity_project(
  entity : LedgerEntityRef,
  project : @app.ProjectId,
) -> LedgerEntityRef {
  match entity {
    Effort(effort_id~, kind~, ..) => Effort(project~, effort_id~, kind~)
    DiscoveryRevision(discovery_id~, revision~, ..) =>
      DiscoveryRevision(project~, discovery_id~, revision~)
    WorkItem(work_item_id~, ..) => WorkItem(project~, work_item_id~)
    LiveRun(run_id~, ..) => LiveRun(project~, run_id~)
    PullRequest(forge~, repository~, number~, ..) =>
      PullRequest(project~, forge~, repository~, number~)
    Release(forge~, repository~, tag~, ..) =>
      Release(project~, forge~, repository~, tag~)
    Artifact(source~, source_ref~, ..) =>
      Artifact(project~, source~, source_ref~)
    Milestone(milestone_id~, ..) => Milestone(project~, milestone_id~)
  }
}

///|
fn normalize_observation_project(
  obs : LedgerObservationPayload,
  project : @app.ProjectId,
) -> LedgerObservationPayload {
  match obs {
    PullRequestStateObserved(pr~, state~, authoritative~) =>
      PullRequestStateObserved(
        pr=PullRequestRef(
          project~,
          forge=pr.forge(),
          repository=pr.repository(),
          number=pr.number(),
        ),
        state~,
        authoritative~,
      )
    RunOutcomeObserved(run~, outcome~) =>
      RunOutcomeObserved(
        run=LiveRunRef(project~, run_id=run.run_id()),
        outcome~,
      )
    ReleasePublished(release~, delivered_revision~) =>
      ReleasePublished(
        release=ReleaseRef(
          project~,
          forge=release.forge(),
          repository=release.repository(),
          tag=release.tag(),
        ),
        delivered_revision=delivered_revision.map(dr => {
          DiscoveryRevisionRef(
            project~,
            discovery_id=dr.discovery_id(),
            revision=dr.revision(),
          )
        }),
      )
    OutcomeAssessed(subject~, status~, summary~) =>
      OutcomeAssessed(
        subject=normalize_entity_project(subject, project),
        status~,
        summary~,
      )
    ReleaseFeedbackRecorded(
      release~,
      origin_discovery~,
      origin_revision~,
      followup_discovery~,
      summary~,
    ) =>
      ReleaseFeedbackRecorded(
        release=ReleaseRef(
          project~,
          forge=release.forge(),
          repository=release.repository(),
          tag=release.tag(),
        ),
        origin_discovery~,
        origin_revision~,
        followup_discovery~,
        summary~,
      )
  }
}

///|
fn published_stream_discovery_id(sid : @eventing.StreamId) -> DiscoveryId? {
  let raw = sid.as_string()
  guard raw.has_prefix("wf/d/") else { return None }
  let tail = raw[5:].to_owned()
  Some(DiscoveryId(tail)) catch {
    _ => None
  }
}

///|
/// Reconstructed folded state over either `PrivateSources` or `PublishedSources`,
/// carrying exact source progress clocks and any missing/corrupt coverage gaps.
priv struct FoldedReportInput {
  project : @app.ProjectId
  scope : @app.WireReportScope
  discoveries : ReadOnlyArray[(DiscoveryId, WorkflowLedgerState)]
  discovery_events : ReadOnlyArray[
    (DiscoveryId, ReadOnlyArray[StoredLedgerEvent]),
  ]
  links_state : LedgerLinkState
  link_events : ReadOnlyArray[StoredLinkEvent]
  published_commit_id : @app.WireGitCommitId?
  stream_progress : ReadOnlyArray[@app.WireStreamSourceProgress]
  pending_conflicts : ReadOnlyArray[@journal.Conflict]
  missing_sources : ReadOnlyArray[String]
  set_aside_records : Int32
  set_aside_discoveries : Int32
}

///|
fn make_local_stream_progress(
  stream : String,
  sequence : Int64,
) -> @app.WireStreamSourceProgress {
  let key = @app.WireStreamKey(stream) catch {
    _ => abort("internal local stream key must be valid: \{stream}")
  }
  let pos = @app.WireStreamPosition(if sequence < 0L { 0L } else { sequence }) catch {
    _ => abort("non-negative stream sequence must be valid")
  }
  LocalStream(stream=key, sequence=pos)
}

///|
fn make_published_stream_progress(
  stream_id : String,
  version : Int64,
  digest : String,
) -> @app.WireStreamSourceProgress {
  let key = @app.WireStreamKey(stream_id) catch {
    _ => abort("internal published stream id must be valid: \{stream_id}")
  }
  let pos = @app.WireStreamPosition(if version < 0L { 0L } else { version }) catch {
    _ => abort("non-negative published stream version must be valid")
  }
  let dig = @app.WireStreamDigest(digest) catch {
    _ => abort("internal published stream digest must be valid: \{digest}")
  }
  PublishedStream(stream_id=key, version=pos, digest=dig)
}

///|
fn fold_report_sources(sources : ReportSourceBundle) -> FoldedReportInput {
  match sources {
    PrivateSources(
      project~,
      discoveries~,
      links~,
      published_commit_id~,
      published_history~,
      pending_conflicts~,
      repair_state~,
    ) => {
      let sorted_disc = discoveries.iter().collect()
      sorted_disc.sort_by((a, b) => a.0.as_str().compare(b.0.as_str()))
      let disc_states : Array[(DiscoveryId, WorkflowLedgerState)] = []
      let progress : Array[@app.WireStreamSourceProgress] = []
      let mut set_aside_records : Int32 = repair_state.retention_set_aside_records()
      for pair in sorted_disc {
        let (disc_id, events) = pair
        let st = WorkflowLedgerState::fold(events[:])
        set_aside_records += st.set_aside_markers().length()
        disc_states.push((disc_id, st))
        let last_seq = if events.is_empty() {
          0L
        } else {
          events[events.length() - 1].sequence()
        }
        progress.push(
          make_local_stream_progress(discovery_stream_name(disc_id), last_seq),
        )
      }
      let links_last_seq = if links.is_empty() {
        0L
      } else {
        links[links.length() - 1].sequence()
      }
      if !links.is_empty() {
        progress.push(
          make_local_stream_progress(project_links_stream_name, links_last_seq),
        )
      }
      if published_history is Some(hist) {
        let sids = hist.streams().iter().collect()
        sids.sort_by((a, b) => a.as_string().compare(b.as_string()))
        for sid in sids {
          let tail = hist.tail(sid)
          let ver = tail.version.map(v => v.to_int64()).unwrap_or(0L)
          progress.push(
            make_published_stream_progress(sid.as_string(), ver, tail.digest),
          )
        }
      }
      let mut link_state = LedgerLinkState::initial(project)
      for stored in links {
        link_state = link_state.apply_event(stored.sequence(), stored.event())
      }
      set_aside_records += link_state.set_aside_markers().length()
      {
        project,
        scope: Private,
        discoveries: ReadOnlyArray::from_array(disc_states),
        discovery_events: ReadOnlyArray::from_array(sorted_disc),
        links_state: link_state,
        link_events: links,
        published_commit_id,
        stream_progress: ReadOnlyArray::from_array(progress),
        pending_conflicts,
        missing_sources: [],
        set_aside_records,
        set_aside_discoveries: repair_state.set_aside_discoveries(),
      }
    }
    PublishedSources(
      project~,
      journal_configured~,
      published_commit_id~,
      published_history~,
      pending_conflicts~,
      missing_reason~,
    ) => {
      let missing : Array[String] = []
      if !journal_configured {
        let detail = missing_reason.unwrap_or(
          "shared workflow-ledger Git journal is not configured; published reports require an opt-in [workflow_ledger] branch",
        )
        missing.push(detail)
        return {
          project,
          scope: Published,
          discoveries: [],
          discovery_events: [],
          links_state: LedgerLinkState::initial(project),
          link_events: [],
          published_commit_id: None,
          stream_progress: [],
          pending_conflicts,
          missing_sources: ReadOnlyArray::from_array(missing),
          set_aside_records: 0,
          set_aside_discoveries: 0,
        }
      }
      let hist = match published_history {
        Some(h) => h
        None => {
          let detail = missing_reason.unwrap_or(
            "published workflow-ledger Git journal snapshot is unavailable on this host",
          )
          missing.push(detail)
          return {
            project,
            scope: Published,
            discoveries: [],
            discovery_events: [],
            links_state: LedgerLinkState::initial(project),
            link_events: [],
            published_commit_id: None,
            stream_progress: [],
            pending_conflicts,
            missing_sources: ReadOnlyArray::from_array(missing),
            set_aside_records: 0,
            set_aside_discoveries: 0,
          }
        }
      }
      let sids = hist.streams().iter().collect()
      sids.sort_by((a, b) => a.as_string().compare(b.as_string()))
      let progress : Array[@app.WireStreamSourceProgress] = []
      let disc_states : Array[(DiscoveryId, WorkflowLedgerState)] = []
      let disc_events_all : Array[
        (DiscoveryId, ReadOnlyArray[StoredLedgerEvent]),
      ] = []
      let link_events_arr : Array[StoredLinkEvent] = []
      let mut link_state = LedgerLinkState::initial(project)
      for sid in sids {
        let tail = hist.tail(sid)
        let ver = tail.version.map(v => v.to_int64()).unwrap_or(0L)
        progress.push(
          make_published_stream_progress(sid.as_string(), ver, tail.digest),
        )
        if published_stream_discovery_id(sid) is Some(disc_id) {
          let evs : Array[StoredLedgerEvent] = []
          let mut seq : Int64 = 0L
          for entry in hist.read(sid) {
            for jev in entry.batch.events {
              seq += 1L
              let payload : ShareableFactPayload? = Some(
                decode_shareable_fact_bytes(jev.payload),
              ) catch {
                err => {
                  missing.push(
                    "failed to decode published event in \{sid.as_string()}: \{err.message()}",
                  )
                  None
                }
              }
              match payload {
                Some(
                  DiscoveryPublished(
                    fact_id~,
                    discovery_id~,
                    title~,
                    producer~,
                    source_ref~,
                    rationale~,
                    recorded_at~,
                    ..
                  ),
                ) => {
                  let stored = StoredLedgerEvent(
                    sequence=seq,
                    recorded_at~,
                    event=DiscoveryRecorded(
                      fact_id~,
                      project~,
                      discovery_id~,
                      title~,
                      producer~,
                      source_ref~,
                      rationale~,
                      recorded_at~,
                    ),
                  ) catch {
                    _ => continue
                  }
                  evs.push(stored)
                }
                Some(
                  ReadyRevisionPublished(
                    fact_id~,
                    revision~,
                    supersedes~,
                    intent_uri~,
                    source_ref~,
                    source_digest~,
                    producer~,
                    rationale~,
                    recorded_at~,
                  ),
                ) => {
                  let stored = StoredLedgerEvent(
                    sequence=seq,
                    recorded_at~,
                    event=RevisionRecorded(
                      fact_id~,
                      revision~,
                      supersedes~,
                      intent_uri~,
                      source_ref~,
                      source_digest~,
                      status=Ready,
                      producer~,
                      rationale~,
                      recorded_at~,
                    ),
                  ) catch {
                    _ => continue
                  }
                  evs.push(stored)
                }
                Some(
                  DiscoveryDeferredPublished(
                    fact_id~,
                    producer~,
                    rationale~,
                    recorded_at~,
                  ),
                ) => {
                  let stored = StoredLedgerEvent(
                    sequence=seq,
                    recorded_at~,
                    event=DiscoveryDeferred(
                      fact_id~,
                      producer~,
                      rationale~,
                      recorded_at~,
                    ),
                  ) catch {
                    _ => continue
                  }
                  evs.push(stored)
                }
                Some(
                  DiscoveryWithdrawnPublished(
                    fact_id~,
                    producer~,
                    rationale~,
                    recorded_at~,
                  ),
                ) => {
                  let stored = StoredLedgerEvent(
                    sequence=seq,
                    recorded_at~,
                    event=DiscoveryWithdrawn(
                      fact_id~,
                      producer~,
                      rationale~,
                      recorded_at~,
                    ),
                  ) catch {
                    _ => continue
                  }
                  evs.push(stored)
                }
                Some(
                  IntentHandoffPublished(
                    fact_id~,
                    revision~,
                    intent_uri~,
                    source_digest~,
                    workflow~,
                    workflow_digest~,
                    gate~,
                    evidence_refs~,
                    producer~,
                    rationale~,
                    recorded_at~,
                  ),
                ) => {
                  let stored = StoredLedgerEvent(
                    sequence=seq,
                    recorded_at~,
                    event=IntentHandoffRecorded(
                      // Published handoffs carry no local workspace identity.
                      workspace=None,
                      fact_id~,
                      revision~,
                      intent_uri~,
                      source_digest~,
                      workflow~,
                      workflow_digest~,
                      gate~,
                      evidence_refs~,
                      producer~,
                      rationale~,
                      recorded_at~,
                    ),
                  ) catch {
                    _ => continue
                  }
                  evs.push(stored)
                }
                Some(_) =>
                  missing.push(
                    "unexpected link payload in published discovery stream \{sid.as_string()}",
                  )
                None => ()
              }
            }
          }
          let ro_evs = ReadOnlyArray::from_array(evs)
          disc_states.push((disc_id, WorkflowLedgerState::fold(ro_evs[:])))
          disc_events_all.push((disc_id, ro_evs))
        } else if is_published_links_stream(sid) {
          let mut seq : Int64 = 0L
          for entry in hist.read(sid) {
            for jev in entry.batch.events {
              seq += 1L
              let payload : ShareableFactPayload? = Some(
                decode_shareable_fact_bytes(jev.payload),
              ) catch {
                err => {
                  missing.push(
                    "failed to decode published event in \{sid.as_string()}: \{err.message()}",
                  )
                  None
                }
              }
              let ev_opt : (LedgerLinkEvent, @app.UnixMillis)? = match payload {
                Some(
                  EffortPublished(
                    fact_id~,
                    effort_id~,
                    kind~,
                    title~,
                    provenance~,
                    ..
                  ),
                ) =>
                  Some(
                    (
                      EffortRegistered(
                        fact_id~,
                        project~,
                        effort_id~,
                        kind~,
                        title~,
                        provenance~,
                      ),
                      provenance.observed_at(),
                    ),
                  )
                Some(
                  LinkAddedPublished(
                    fact_id~,
                    link_id~,
                    from_ref~,
                    to_ref~,
                    relation~,
                    provenance~,
                  ),
                ) =>
                  Some(
                    (
                      LinkAdded(
                        fact_id~,
                        link_id~,
                        from_ref=normalize_entity_project(from_ref, project),
                        to_ref=normalize_entity_project(to_ref, project),
                        relation~,
                        provenance~,
                      ),
                      provenance.observed_at(),
                    ),
                  )
                Some(LinkRemovedPublished(fact_id~, link_id~, provenance~)) =>
                  Some(
                    (
                      LinkRemoved(fact_id~, link_id~, provenance~),
                      provenance.observed_at(),
                    ),
                  )
                Some(ObservationPublished(fact_id~, observation~, provenance~)) =>
                  Some(
                    (
                      ObservationRecorded(
                        fact_id~,
                        observation=normalize_observation_project(
                          observation, project,
                        ),
                        provenance~,
                      ),
                      provenance.observed_at(),
                    ),
                  )
                Some(
                  FactCorrectedPublished(
                    fact_id~,
                    corrects_fact~,
                    resolution~,
                    provenance~,
                  ),
                ) =>
                  Some(
                    (
                      FactCorrected(
                        fact_id~,
                        corrects_fact~,
                        resolution~,
                        provenance~,
                      ),
                      provenance.observed_at(),
                    ),
                  )
                Some(_) => {
                  missing.push(
                    "unexpected discovery payload in published links stream \{sid.as_string()}",
                  )
                  None
                }
                None => None
              }
              if ev_opt is Some((ev, recorded_at)) {
                let stored = StoredLinkEvent(
                  sequence=seq,
                  recorded_at~,
                  event=ev,
                ) catch {
                  _ => continue
                }
                link_events_arr.push(stored)
                link_state = link_state.apply_event(seq, ev)
              }
            }
          }
        }
      }
      {
        project,
        scope: Published,
        discoveries: ReadOnlyArray::from_array(disc_states),
        discovery_events: ReadOnlyArray::from_array(disc_events_all),
        links_state: link_state,
        link_events: ReadOnlyArray::from_array(link_events_arr),
        published_commit_id,
        stream_progress: ReadOnlyArray::from_array(progress),
        pending_conflicts,
        missing_sources: ReadOnlyArray::from_array(missing),
        set_aside_records: 0,
        set_aside_discoveries: 0,
      }
    }
  }
}

///|
/// Detects incompatible source progress between a previously indexed report
/// snapshot and current sources (`IDX-1` & `workflow-history` Scenario: Same
/// version with changed lineage).
///
/// - Never compares local store sequences with published Git versions.
/// - Flags local stream truncation (`current_seq < indexed_seq`).
/// - Flags published stream disappearance, rewind, same-version digest
///   mismatch, or rewritten historical prefix digest at `indexed_version`.
pub fn detect_prefix_lineage_mismatch(
  indexed_progress~ : ArrayView[@app.WireStreamSourceProgress],
  current_progress~ : ArrayView[@app.WireStreamSourceProgress],
  current_published_history~ : @journal.History?,
  allow_local_repair~ : Bool = false,
) -> ReadOnlyArray[String] {
  let curr_local : Map[String, Int64] = Map([])
  let curr_pub : Map[String, (Int64, String)] = Map([])
  for p in current_progress {
    match p {
      LocalStream(stream~, sequence~) =>
        curr_local[stream.to_string()] = sequence.to_int64()
      PublishedStream(stream_id~, version~, digest~) =>
        curr_pub[stream_id.to_string()] = (
          version.to_int64(),
          digest.to_string(),
        )
    }
  }
  let mismatches : Array[String] = []
  for idx in indexed_progress {
    match idx {
      LocalStream(stream~, sequence~) =>
        if !allow_local_repair {
          let s = stream.to_string()
          let seq = sequence.to_int64()
          match curr_local.get(s) {
            None if seq > 0L =>
              mismatches.push(
                "local stream '\{s}' disappeared after sequence \{seq}",
              )
            Some(curr_seq) if curr_seq < seq =>
              mismatches.push(
                "local stream '\{s}' rewound from sequence \{seq} to \{curr_seq}",
              )
            _ => ()
          }
        }
      PublishedStream(stream_id~, version~, digest~) => {
        let sid_str = stream_id.to_string()
        let ver = version.to_int64()
        let dig = digest.to_string()
        match curr_pub.get(sid_str) {
          None if ver > 0L =>
            mismatches.push(
              "published stream '\{sid_str}' disappeared after version \{ver}",
            )
          Some((curr_ver, curr_dig)) =>
            if curr_ver < ver {
              mismatches.push(
                "published stream '\{sid_str}' rewound from version \{ver} to \{curr_ver}",
              )
            } else if curr_ver == ver && curr_dig != dig {
              mismatches.push(
                "published stream '\{sid_str}' changed lineage at version \{ver} (indexed \{dig}, current \{curr_dig})",
              )
            } else if curr_ver > ver && ver > 0L {
              // Verify prefix digest at `ver` still matches an exact batch
              // boundary in `current_published_history` (matching `@journal.History::since`).
              match current_published_history {
                Some(hist) => {
                  let sid_opt : @eventing.StreamId? = Some(
                    @eventing.StreamId(sid_str),
                  ) catch {
                    _ => None
                  }
                  match sid_opt {
                    Some(sid) => {
                      let mut matched_prefix = false
                      for entry in hist.read(sid) {
                        if entry.tail.version.map(v => v.to_int64()) ==
                          Some(ver) &&
                          entry.tail.digest == dig {
                          matched_prefix = true
                        }
                      }
                      if !matched_prefix {
                        mismatches.push(
                          "published stream '\{sid_str}' replaced prefix lineage at version \{ver} (indexed \{dig} not preserved in current history)",
                        )
                      }
                    }
                    None =>
                      mismatches.push(
                        "published stream '\{sid_str}' has invalid stream id for prefix verification at version \{ver}",
                      )
                  }
                }
                None =>
                  mismatches.push(
                    "published stream '\{sid_str}' advanced from version \{ver} to \{curr_ver} without published history available to verify prefix lineage",
                  )
              }
            }
          None => ()
        }
      }
    }
  }
  ReadOnlyArray::from_array(mismatches)
}

///|
fn build_report_freshness(
  folded : FoldedReportInput,
  index_backend~ : @app.WireReportIndexBackend,
  verified_at~ : @app.UnixMillis,
  stale_reason~ : String? = None,
  extra_missing~ : ArrayView[String] = [],
) -> @app.WireReportFreshness raise @app.WorkflowLedgerWireError {
  let wire_conflicts : Array[@app.WirePublicationConflict] = []
  for c in folded.pending_conflicts {
    wire_conflicts.push(journal_conflict_to_wire(c))
  }
  let all_missing : Array[String] = []
  for m in folded.missing_sources {
    all_missing.push(m)
  }
  for m in extra_missing {
    if !all_missing.contains(m) {
      all_missing.push(m)
    }
  }
  let coverage : @app.WireCoverageStatus = match stale_reason {
    Some(reason) => Stale(reason~)
    None =>
      if all_missing.is_empty() {
        Complete
      } else {
        Incomplete(missing=ReadOnlyArray::from_array(all_missing))
      }
  }
  {
    scope: folded.scope,
    index_backend,
    projection_schema_version: workflow_ledger_report_schema_version,
    coverage,
    published_commit_id: folded.published_commit_id,
    stream_progress: folded.stream_progress,
    pending_conflicts: ReadOnlyArray::from_array(wire_conflicts),
    set_aside_records: folded.set_aside_records,
    set_aside_discoveries: folded.set_aside_discoveries,
    verified_at,
  }
}

///|
fn wire_pr_state_of(
  st : PullRequestObservedState,
) -> @app.WirePullRequestObservedState {
  match st {
    Open => Open
    Merged => Merged
    ClosedUnmerged => ClosedUnmerged
  }
}

///|
fn wire_goal_status_of(st : GoalOutcomeStatus) -> @app.WireGoalOutcomeStatus {
  match st {
    Unknown => Unknown
    Achieved => Achieved
    PartiallyAchieved => PartiallyAchieved
    NotAchieved => NotAchieved
  }
}

///|
fn wire_pr_ref_of(
  pr : PullRequestRef,
) -> @app.WirePullRequestRef raise @app.WorkflowLedgerWireError {
  {
    project: pr.project(),
    forge: @app.WireForgeHost(pr.forge().as_str()),
    repository: @app.WireRepositorySlug(pr.repository().as_str()),
    number: @app.WirePullRequestNumber(pr.number().to_int()),
  }
}

///|
fn wire_release_ref_of(
  rel : ReleaseRef,
) -> @app.WireReleaseRef raise @app.WorkflowLedgerWireError {
  {
    project: rel.project(),
    forge: @app.WireForgeHost(rel.forge().as_str()),
    repository: @app.WireRepositorySlug(rel.repository().as_str()),
    tag: @app.WireReleaseTag(rel.tag().as_str()),
  }
}

///|
fn wire_discovery_rev_ref_of(
  dr : DiscoveryRevisionRef,
) -> @app.WireDiscoveryRevisionRef raise @app.WorkflowLedgerWireError {
  {
    project: dr.project(),
    discovery_id: @app.WireDiscoveryId(dr.discovery_id().as_str()),
    revision: @app.WireRevisionNumber(dr.revision().to_int()),
  }
}

///|
fn wire_entity_ref_of(
  entity : LedgerEntityRef,
) -> @app.WireLedgerEntityRef raise @app.WorkflowLedgerWireError {
  match entity {
    Effort(project~, effort_id~, kind~) =>
      Effort(
        project~,
        effort_id=@app.WireEffortId(effort_id.as_str()),
        effort_kind=kind.to_wire(),
      )
    DiscoveryRevision(project~, discovery_id~, revision~) =>
      DiscoveryRevision(
        project~,
        discovery_id=@app.WireDiscoveryId(discovery_id.as_str()),
        revision=@app.WireRevisionNumber(revision.to_int()),
      )
    WorkItem(project~, work_item_id~) =>
      WorkItem(
        project~,
        work_item_id=@app.WireWorkItemKey(work_item_id.as_str()),
      )
    LiveRun(project~, run_id~) => LiveRun(project~, run_id~)
    PullRequest(project~, forge~, repository~, number~) =>
      PullRequest(
        project~,
        forge=@app.WireForgeHost(forge.as_str()),
        repository=@app.WireRepositorySlug(repository.as_str()),
        number=@app.WirePullRequestNumber(number.to_int()),
      )
    Release(project~, forge~, repository~, tag~) =>
      Release(
        project~,
        forge=@app.WireForgeHost(forge.as_str()),
        repository=@app.WireRepositorySlug(repository.as_str()),
        tag=@app.WireReleaseTag(tag.as_str()),
      )
    Artifact(project~, source~, source_ref~) =>
      Artifact(
        project~,
        source=@app.WireSourceAuthorityId(source.as_str()),
        source_ref=@app.WireSourceRef(source_ref.as_str()),
      )
    Milestone(project~, milestone_id~) =>
      Milestone(
        project~,
        milestone_id=@app.WireMilestoneId(milestone_id.as_str()),
      )
  }
}

///|
fn wire_discrepancy_of(
  d : ObservationDiscrepancy,
) -> @app.WireLedgerDiscrepancyRecord raise @app.WorkflowLedgerWireError {
  {
    subject: wire_entity_ref_of(d.subject()),
    claim_fact_id: @app.WireFactId(d.claim_fact_id().as_str()),
    authoritative_fact_id: match d.authoritative_fact_id() {
      Some(fid) => Some(@app.WireFactId(fid.as_str()))
      None => None
    },
    reason: d.reason(),
    can_authorize_gate: d.can_authorize_gate(),
  }
}

///|
fn path_key(path : ReadOnlyArray[String]) -> String {
  path.iter().collect().join(" -> ")
}

///|
fn sort_paths(
  paths : Array[ReadOnlyArray[String]],
) -> ReadOnlyArray[ReadOnlyArray[String]] {
  let copy = paths.copy()
  copy.sort_by((a, b) => path_key(a).compare(path_key(b)))
  ReadOnlyArray::from_array(copy)
}

///|
/// Enumerates all cycle-free paths from `root_effort` through contributing
/// efforts and runs down to reached PRs, delivered discovery revisions, work
/// items, runs, and artifacts (`workflow-history` Scenario: Overlapping effort).
priv struct EffortTraversalResult {
  contributing_efforts : ReadOnlyArray[EffortId]
  delivered_revisions : ReadOnlyArray[
    (DiscoveryId, RevisionNumber, ReadOnlyArray[ReadOnlyArray[String]]),
  ]
  distinct_work_items : ReadOnlyArray[WorkItemKey]
  distinct_runs : ReadOnlyArray[@app.LiveRunId]
  distinct_prs : ReadOnlyArray[
    (PullRequestRef, ReadOnlyArray[ReadOnlyArray[String]]),
  ]
  distinct_artifacts : ReadOnlyArray[String]
  truncation_reasons : ReadOnlyArray[String]
}

///|

///|
fn canonical_node_cycle_key(entity : LedgerEntityRef) -> String {
  match entity {
    Effort(effort_id~, ..) => "effort-id:\{effort_id.as_str()}"
    _ => entity.display()
  }
}

///|
fn traverse_effort_paths(
  links_state : LedgerLinkState,
  root_effort : EffortRecord,
) -> EffortTraversalResult {
  let active = links_state.active_links()
  let root_ref = root_effort.entity_ref()
  let root_label = root_ref.display()
  let root_cycle_key = canonical_node_cycle_key(root_ref)

  // Phase 1: Exact O(V + E) graph reachability matching
  // `LedgerLinkState::reachable_entities_for_effort` (immune to cycles and
  // diamond blowups) plus explicit `DeliversRevision` links.
  let visited : Map[LedgerEntityRef, Unit] = Map([(root_ref, ())])
  let bfs_queue : Array[LedgerEntityRef] = [root_ref]
  let mut b_idx = 0
  let delivered_set : Map[String, (DiscoveryId, RevisionNumber)] = Map([])
  while b_idx < bfs_queue.length() {
    let cur = bfs_queue[b_idx]
    b_idx += 1
    for l in active {
      if l.to_ref() == cur &&
        (l.relation() is ContributesTo || l.relation() is ExecutesFor) {
        if !visited.contains(l.from_ref()) {
          visited[l.from_ref()] = ()
          bfs_queue.push(l.from_ref())
        }
      }
      if l.from_ref() == cur && l.relation() is ProducesArtifact {
        if !visited.contains(l.to_ref()) {
          visited[l.to_ref()] = ()
          bfs_queue.push(l.to_ref())
        }
      }
      if l.from_ref() == cur && l.relation() is DeliversRevision {
        if l.to_ref() is DiscoveryRevision(discovery_id~, revision~, ..) {
          delivered_set[l.to_ref().display()] = (discovery_id, revision)
        }
      }
    }
  }

  let contrib_set : Map[EffortId, Unit] = Map([])
  let work_set : Map[WorkItemKey, Unit] = Map([])
  let run_set : Map[@app.LiveRunId, Unit] = Map([])
  let pr_by_key : Map[String, PullRequestRef] = Map([])
  let artifact_set : Map[String, Unit] = Map([])
  for entity in visited.keys() {
    if entity == root_ref {
      continue
    }
    match entity {
      Effort(effort_id~, ..) =>
        if effort_id != root_effort.effort_id() {
          contrib_set[effort_id] = ()
        }
      WorkItem(work_item_id~, ..) => work_set[work_item_id] = ()
      LiveRun(run_id~, ..) => run_set[run_id] = ()
      PullRequest(project~, forge~, repository~, number~) =>
        pr_by_key[entity.display()] = PullRequestRef(
          project~,
          forge~,
          repository~,
          number~,
        )
      Artifact(..) => artifact_set[entity.display()] = ()
      _ => ()
    }
  }

  // Phase 2: Bounded simple-path attribution (max depth 16, max 64 paths per
  // target, max 4096 queue expansions) using typed relation & direction rules.
  let max_depth = 16
  let max_paths_per_node = 64
  let max_queue_steps = 4096
  let pr_paths : Map[String, Array[ReadOnlyArray[String]]] = Map([])
  let pr_path_keys : Map[String, Map[String, Unit]] = Map([])
  let rev_paths : Map[String, Array[ReadOnlyArray[String]]] = Map([])
  let rev_path_keys : Map[String, Map[String, Unit]] = Map([])
  let node_path_seen : Map[String, Map[String, Unit]] = Map([
    (root_cycle_key, Map([(root_label, ())])),
  ])
  let mut truncated_depth = false
  let mut truncated_paths = false
  let mut truncated_queue = false

  let record_bounded_path = fn(
    bucket : Map[String, Array[ReadOnlyArray[String]]],
    seen_bucket : Map[String, Map[String, Unit]],
    key : String,
    path : Array[String],
  ) {
    let arr = match bucket.get(key) {
      Some(a) => a
      None => {
        let a : Array[ReadOnlyArray[String]] = []
        bucket[key] = a
        a
      }
    }
    let seen = match seen_bucket.get(key) {
      Some(m) => m
      None => {
        let m : Map[String, Unit] = Map([])
        seen_bucket[key] = m
        m
      }
    }
    let pk = path.join(" -> ")
    if seen.contains(pk) {
      return
    }
    if arr.length() >= max_paths_per_node {
      truncated_paths = true
      return
    }
    seen[pk] = ()
    arr.push(ReadOnlyArray::from_array(path))
  }

  let pqueue : Array[(LedgerEntityRef, Array[String], Array[String])] = [
    (root_ref, [root_label], [root_cycle_key]),
  ]
  let mut p_idx = 0
  let mut steps = 0
  while p_idx < pqueue.length() && steps < max_queue_steps {
    let (cur, cur_path, cur_keys) = pqueue[p_idx]
    p_idx += 1
    steps += 1
    for l in active {
      if l.from_ref() == cur && l.relation() is DeliversRevision {
        if l.to_ref() is DiscoveryRevision(..) {
          let rkey = l.to_ref().display()
          let np = cur_path.copy()
          np.push(rkey)
          record_bounded_path(rev_paths, rev_path_keys, rkey, np)
        }
      }
      let next_opt : LedgerEntityRef? = if l.to_ref() == cur &&
        (l.relation() is ContributesTo || l.relation() is ExecutesFor) {
        Some(l.from_ref())
      } else if l.from_ref() == cur && l.relation() is ProducesArtifact {
        Some(l.to_ref())
      } else {
        None
      }
      if next_opt is Some(next_ref) {
        let nkey = canonical_node_cycle_key(next_ref)
        if cur_keys.contains(nkey) {
          continue
        }
        if cur_path.length() >= max_depth {
          truncated_depth = true
          continue
        }
        let nlabel = next_ref.display()
        let np = cur_path.copy()
        np.push(nlabel)
        if next_ref is PullRequest(..) {
          record_bounded_path(pr_paths, pr_path_keys, nlabel, np)
        }
        // Only expand graph nodes that can carry further upstream/outgoing edges.
        if next_ref is Effort(..) ||
          next_ref is WorkItem(..) ||
          next_ref is LiveRun(..) {
          let seen = match node_path_seen.get(nkey) {
            Some(m) => m
            None => {
              let m : Map[String, Unit] = Map([])
              node_path_seen[nkey] = m
              m
            }
          }
          let pk = np.join(" -> ")
          if !seen.contains(pk) {
            if seen.length() < max_paths_per_node {
              seen[pk] = ()
              let nk = cur_keys.copy()
              nk.push(nkey)
              pqueue.push((next_ref, np, nk))
            } else {
              truncated_paths = true
            }
          }
        }
      }
    }
  }
  if p_idx < pqueue.length() {
    truncated_queue = true
  }

  let contrib_ids = contrib_set.keys().collect()
  contrib_ids.sort_by((a, b) => a.as_str().compare(b.as_str()))
  let work_items = work_set.keys().collect()
  work_items.sort_by((a, b) => a.as_str().compare(b.as_str()))
  let runs = run_set.keys().collect()
  runs.sort_by((a, b) => a.to_string().compare(b.to_string()))
  let artifacts = artifact_set.keys().collect()
  artifacts.sort()
  let pr_keys = pr_by_key.keys().collect()
  pr_keys.sort()
  let prs : Array[(PullRequestRef, ReadOnlyArray[ReadOnlyArray[String]])] = []
  let mut missing_target_paths = false
  for pk in pr_keys {
    if pr_by_key.get(pk) is Some(pr_ref) {
      let ps = sort_paths(pr_paths.get(pk).unwrap_or([]))
      if ps.is_empty() {
        missing_target_paths = true
      }
      prs.push((pr_ref, ps))
    }
  }
  let rev_keys = delivered_set.keys().collect()
  rev_keys.sort()
  let revs : Array[
    (DiscoveryId, RevisionNumber, ReadOnlyArray[ReadOnlyArray[String]]),
  ] = []
  for rk in rev_keys {
    if delivered_set.get(rk) is Some((did, rnum)) {
      let ps = sort_paths(rev_paths.get(rk).unwrap_or([]))
      if ps.is_empty() {
        missing_target_paths = true
      }
      revs.push((did, rnum, ps))
    }
  }
  let truncations : Array[String] = []
  let eid = root_effort.effort_id().as_str()
  if truncated_depth {
    truncations.push(
      "Attribution paths truncated for effort '\{eid}': exceeded max depth (\{max_depth})",
    )
  }
  if truncated_paths {
    truncations.push(
      "Attribution paths truncated for effort '\{eid}': exceeded max paths per node (\{max_paths_per_node})",
    )
  }
  if truncated_queue {
    truncations.push(
      "Attribution paths truncated for effort '\{eid}': exceeded max traversal queue steps (\{max_queue_steps})",
    )
  }
  if missing_target_paths && truncations.is_empty() {
    truncations.push(
      "Attribution paths truncated for effort '\{eid}': one or more reached targets exceeded traversal bounds",
    )
  }
  {
    contributing_efforts: ReadOnlyArray::from_array(contrib_ids),
    delivered_revisions: ReadOnlyArray::from_array(revs),
    distinct_work_items: ReadOnlyArray::from_array(work_items),
    distinct_runs: ReadOnlyArray::from_array(runs),
    distinct_prs: ReadOnlyArray::from_array(prs),
    distinct_artifacts: ReadOnlyArray::from_array(artifacts),
    truncation_reasons: ReadOnlyArray::from_array(truncations),
  }
}

///|
fn latest_pr_observation_for(
  links_state : LedgerLinkState,
  pr_key : String,
) -> (PullRequestObservedState, Bool)? {
  let mut best_auth : PullRequestObservedState? = None
  let mut best_any : PullRequestObservedState? = None
  for obs in links_state.observations() {
    if links_state.is_disputed_or_retracted(obs.fact_id()) {
      continue
    }
    if obs.observation()
      is PullRequestStateObserved(pr~, state~, authoritative~) &&
      pr.to_entity_ref().display() == pr_key {
      if authoritative {
        best_auth = Some(state)
      }
      best_any = Some(state)
    }
  }
  match best_auth {
    Some(st) => Some((st, true))
    None =>
      match best_any {
        Some(st) => Some((st, false))
        None => None
      }
  }
}

///|
fn collect_delivered_revision_links(
  links_state : LedgerLinkState,
) -> (Map[String, Array[EffortId]], Map[String, Array[ReleaseRef]]) {
  let by_effort : Map[String, Array[EffortId]] = Map([])
  let by_release : Map[String, Array[ReleaseRef]] = Map([])
  for effort in links_state.efforts() {
    let trav = traverse_effort_paths(links_state, effort)
    for item in trav.delivered_revisions {
      let (did, rnum, _) = item
      let key = "discovery:\{did.as_str()}@r\{rnum.to_int()}"
      match by_effort.get(key) {
        Some(arr) =>
          if !arr.contains(effort.effort_id()) {
            arr.push(effort.effort_id())
          }
        None => by_effort[key] = [effort.effort_id()]
      }
    }
  }
  for obs in links_state.observations() {
    if links_state.is_disputed_or_retracted(obs.fact_id()) {
      continue
    }
    if obs.observation()
      is ReleasePublished(release~, delivered_revision=Some(dr)) {
      let key = "discovery:\{dr.discovery_id().as_str()}@r\{dr.revision().to_int()}"
      match by_release.get(key) {
        Some(arr) => {
          let rk = release.to_entity_ref().display()
          if !arr.iter().any(r => r.to_entity_ref().display() == rk) {
            arr.push(release)
          }
        }
        None => by_release[key] = [release]
      }
    }
  }
  (by_effort, by_release)
}

///|
fn collect_unresolved_decisions(
  folded : FoldedReportInput,
  filter_discovery : DiscoveryId?,
) -> ReadOnlyArray[@app.WireUnresolvedDecisionItem] {
  let out : Array[@app.WireUnresolvedDecisionItem] = []
  for pair in folded.discoveries {
    let (disc_id, st) = pair
    if filter_discovery is Some(fd) && fd != disc_id {
      continue
    }
    if st.recorded() is Some(rec) {
      if rec.lifecycle() is Active {
        if rec.revisions().is_empty() {
          out.push({
            subject: "discovery:\{disc_id.as_str()}",
            kind: DiscoveryWithoutRevision,
            reason: "Active discovery has no recorded intent revision yet.",
          })
        } else if rec.current_revision() is Some(cur) {
          let has_handoff = rec
            .handoffs()
            .iter()
            .any(h => h.revision() == cur.revision())
          if !has_handoff {
            let reason = match cur.status() {
              Draft =>
                "Current revision r\{cur.revision().to_int()} is still Draft and not ready for handoff."
              Ready =>
                "Ready revision r\{cur.revision().to_int()} has no recorded intent handoff yet."
            }
            out.push({
              subject: "discovery:\{disc_id.as_str()}@r\{cur.revision().to_int()}",
              kind: PendingReadinessDecision,
              reason,
            })
          }
        }
      }
    }
  }
  for c in folded.pending_conflicts {
    let stream_str = c.proposal.stream.as_string()
    if filter_discovery is Some(fd) &&
      stream_str != published_discovery_stream_id(fd).as_string() {
      continue
    }
    out.push({
      subject: stream_str,
      kind: PublicationConflict,
      reason: conflict_reason_summary(c.reason),
    })
  }
  ReadOnlyArray::from_array(out)
}

///|
fn build_handoffs_report_from_folded(
  folded : FoldedReportInput,
  filter_discovery~ : DiscoveryId?,
  index_backend~ : @app.WireReportIndexBackend,
  verified_at~ : @app.UnixMillis,
  stale_reason~ : String? = None,
) -> @app.WireHandoffReportView raise @app.WorkflowLedgerWireError {
  let (delivered_efforts, delivered_releases) = collect_delivered_revision_links(
    folded.links_state,
  )
  let ready_backlog : Array[@app.WireReadyBacklogItem] = []
  let handed_off : Array[@app.WireHandedOffRevisionItem] = []
  for pair in folded.discoveries {
    let (disc_id, st) = pair
    if filter_discovery is Some(fd) && fd != disc_id {
      continue
    }
    let rec = match st.recorded() {
      Some(r) => r
      None => continue
    }
    let max_rev_num : Int32 = match rec.current_revision() {
      Some(r) => r.revision().to_int()
      None => 0
    }
    // Handed-off revisions (preserving historic revision 3 even after revision 4).
    for h in rec.handoffs() {
      let key = "discovery:\{disc_id.as_str()}@r\{h.revision().to_int()}"
      let effs = delivered_efforts.get(key).unwrap_or([])
      effs.sort_by((a, b) => a.as_str().compare(b.as_str()))
      let wire_effs : Array[@app.WireEffortId] = []
      for eid in effs {
        wire_effs.push(@app.WireEffortId(eid.as_str()))
      }
      let rels = delivered_releases.get(key).unwrap_or([])
      let wire_rels : Array[@app.WireReleaseRef] = []
      for rel in rels {
        wire_rels.push(wire_release_ref_of(rel))
      }
      let wire_ev : Array[@app.WireEvidenceRef] = []
      let blockers : Array[String] = []
      for ev in h.evidence_refs() {
        wire_ev.push(@app.WireEvidenceRef(ev.as_str()))
        if folded.links_state.references_disputed_fact(ev) is Some(disputed_fid) {
          blockers.push(
            "Gate evidence references disputed or retracted fact '\{disputed_fid.as_str()}'.",
          )
        }
      }
      let superseded_by : @app.WireRevisionNumber? = if max_rev_num >
        h.revision().to_int() {
        Some(@app.WireRevisionNumber(max_rev_num))
      } else {
        None
      }
      handed_off.push({
        discovery_id: @app.WireDiscoveryId(disc_id.as_str()),
        title: @app.WireDiscoveryTitle(rec.title().as_str()),
        revision: @app.WireRevisionNumber(h.revision().to_int()),
        intent_uri: @app.WirePortableIntentUri(Show::to_string(h.intent_uri())),
        source_digest: @app.WireSourceDigest(h.source_digest().as_str()),
        workflow: h.workflow(),
        workflow_digest: h.workflow_digest(),
        gate: @app.WireGateName(h.gate().as_str()),
        evidence_refs: ReadOnlyArray::from_array(wire_ev),
        producer: @app.WireProducerRef(h.producer().as_str()),
        rationale: @app.WireRationale(h.rationale().as_str()),
        recorded_at: h.recorded_at(),
        delivered_by_efforts: ReadOnlyArray::from_array(wire_effs),
        delivered_in_releases: ReadOnlyArray::from_array(wire_rels),
        superseded_by_revision: superseded_by,
        blockers: ReadOnlyArray::from_array(blockers),
      })
    }
    // Ready backlog: active discovery's Ready revisions that have NO delivery
    // link (neither delivered by an effort nor delivered in a release), keeping
    // the latest unlinked Ready revision (e.g. revision 4 after revision 3 is
    // delivered!) clearly visible in the backlog (`workflow-history` Ready backlog).
    if rec.lifecycle() is Active {
      for rev in rec.revisions() {
        if rev.status() is Ready {
          let key = "discovery:\{disc_id.as_str()}@r\{rev.revision().to_int()}"
          let is_delivered = delivered_efforts.contains(key) ||
            delivered_releases.contains(key)
          let is_latest = rev.revision().to_int() == max_rev_num
          let has_handoff = rec
            .handoffs()
            .iter()
            .any(h => h.revision() == rev.revision())
          if !is_delivered && (is_latest || has_handoff) {
            ready_backlog.push({
              discovery_id: @app.WireDiscoveryId(disc_id.as_str()),
              title: @app.WireDiscoveryTitle(rec.title().as_str()),
              revision: @app.WireRevisionNumber(rev.revision().to_int()),
              supersedes: match rev.supersedes() {
                Some(prev) => Some(@app.WireRevisionNumber(prev.to_int()))
                None => None
              },
              intent_uri: match rev.intent_uri() {
                Some(u) => Some(@app.WirePortableIntentUri(Show::to_string(u)))
                None => None
              },
              source_ref: @app.WireSourceRef(rev.source_ref().as_str()),
              source_digest: @app.WireSourceDigest(rev.source_digest().as_str()),
              producer: @app.WireProducerRef(rev.producer().as_str()),
              rationale: @app.WireRationale(rev.rationale().as_str()),
              recorded_at: rev.recorded_at(),
              handed_off: has_handoff,
            })
          }
        }
      }
    }
  }
  let unresolved_decisions = collect_unresolved_decisions(
    folded, filter_discovery,
  )
  let freshness = build_report_freshness(
    folded,
    index_backend~,
    verified_at~,
    stale_reason~,
  )
  {
    project: folded.project,
    filter_discovery: match filter_discovery {
      Some(fd) => Some(@app.WireDiscoveryId(fd.as_str()))
      None => None
    },
    ready_backlog: ReadOnlyArray::from_array(ready_backlog),
    handed_off: ReadOnlyArray::from_array(handed_off),
    unresolved_decisions,
    freshness,
  }
}

///|
fn build_effort_progress_items(
  folded : FoldedReportInput,
  filter_effort : EffortId?,
) -> (ReadOnlyArray[@app.WireEffortProgressItem], ReadOnlyArray[String]) raise @app.WorkflowLedgerWireError {
  let sorted_efforts = folded.links_state.efforts().iter().collect()
  sorted_efforts.sort_by((a, b) => {
    a.effort_id().as_str().compare(b.effort_id().as_str())
  })
  let out : Array[@app.WireEffortProgressItem] = []
  let truncations : Array[String] = []
  for effort in sorted_efforts {
    if filter_effort is Some(fe) && fe != effort.effort_id() {
      continue
    }
    let trav = traverse_effort_paths(folded.links_state, effort)
    for reason in trav.truncation_reasons {
      truncations.push(reason)
    }
    let wire_contribs : Array[@app.WireEffortId] = []
    for cid in trav.contributing_efforts {
      wire_contribs.push(@app.WireEffortId(cid.as_str()))
    }
    let wire_revs : Array[@app.WireDeliveredRevisionPathItem] = []
    for item in trav.delivered_revisions {
      let (did, rnum, paths) = item
      wire_revs.push({
        discovery_id: @app.WireDiscoveryId(did.as_str()),
        revision: @app.WireRevisionNumber(rnum.to_int()),
        paths,
      })
    }
    let wire_work : Array[@app.WireWorkItemKey] = []
    for wk in trav.distinct_work_items {
      wire_work.push(@app.WireWorkItemKey(wk.as_str()))
    }
    let wire_prs : Array[@app.WirePullRequestPathItem] = []
    let pr_key_set : Map[String, Bool] = Map([])
    for item in trav.distinct_prs {
      let (pr_ref, paths) = item
      let pk = pr_ref.to_entity_ref().display()
      pr_key_set[pk] = true
      let (st_opt, auth) : (@app.WirePullRequestObservedState?, Bool) = match
        latest_pr_observation_for(folded.links_state, pk) {
        Some((st, is_auth)) => (Some(wire_pr_state_of(st)), is_auth)
        None => (None, false)
      }
      wire_prs.push({
        pr: wire_pr_ref_of(pr_ref),
        state: st_opt,
        authoritative: auth,
        paths,
      })
    }
    // Blockers & discrepancies relevant to this effort and all reached entities
    // (PRs, contributing efforts, live runs, work items, delivered revisions).
    let reached_subjects : Map[String, Unit] = Map([
      (effort.entity_ref().display(), ()),
    ])
    for pk in pr_key_set.keys() {
      reached_subjects[pk] = ()
    }
    for cid in trav.contributing_efforts {
      if folded.links_state.find_effort(cid) is Some(ce) {
        reached_subjects[ce.entity_ref().display()] = ()
      }
    }
    for run_id in trav.distinct_runs {
      reached_subjects[LedgerEntityRef::LiveRun(project=folded.project, run_id~).display()] = ()
    }
    for wi in trav.distinct_work_items {
      reached_subjects[LedgerEntityRef::WorkItem(
        project=folded.project,
        work_item_id=wi,
      ).display()] = ()
    }
    for dr in trav.delivered_revisions {
      let (did, rnum, _) = dr
      reached_subjects[LedgerEntityRef::DiscoveryRevision(
        project=folded.project,
        discovery_id=did,
        revision=rnum,
      ).display()] = ()
    }
    let blockers : Array[String] = []
    for run_id in trav.distinct_runs {
      let outcomes = folded.links_state.outcomes_for_run(run_id)
      if !outcomes.is_empty() {
        let last = outcomes[outcomes.length() - 1]
        if last is Failed {
          blockers.push(
            "Live run '\{run_id.to_string()}' last outcome is Failed.",
          )
        }
      }
    }
    let wire_disc : Array[@app.WireLedgerDiscrepancyRecord] = []
    for d in folded.links_state.discrepancies() {
      let subj = d.subject().display()
      if reached_subjects.contains(subj) {
        wire_disc.push(wire_discrepancy_of(d))
        blockers.push("Unresolved discrepancy on \{subj}: \{d.reason()}")
      }
    }
    out.push({
      effort_id: @app.WireEffortId(effort.effort_id().as_str()),
      kind: effort.kind().to_wire(),
      title: @app.WireDiscoveryTitle(effort.title().as_str()),
      contributing_efforts: ReadOnlyArray::from_array(wire_contribs),
      delivered_revisions: ReadOnlyArray::from_array(wire_revs),
      distinct_work_items: ReadOnlyArray::from_array(wire_work),
      distinct_runs: trav.distinct_runs,
      distinct_prs: ReadOnlyArray::from_array(wire_prs),
      distinct_artifacts: trav.distinct_artifacts,
      distinct_work_count: wire_work.length(),
      distinct_run_count: trav.distinct_runs.length(),
      distinct_pr_count: wire_prs.length(),
      distinct_artifact_count: trav.distinct_artifacts.length(),
      blockers: ReadOnlyArray::from_array(blockers),
      discrepancies: ReadOnlyArray::from_array(wire_disc),
    })
  }
  (ReadOnlyArray::from_array(out), ReadOnlyArray::from_array(truncations))
}

///|
fn build_progress_report_from_folded(
  folded : FoldedReportInput,
  filter_effort~ : EffortId?,
  index_backend~ : @app.WireReportIndexBackend,
  verified_at~ : @app.UnixMillis,
  stale_reason~ : String? = None,
) -> @app.WireProgressReportView raise @app.WorkflowLedgerWireError {
  let (efforts, truncations) = build_effort_progress_items(
    folded, filter_effort,
  )
  let freshness = build_report_freshness(
    folded,
    index_backend~,
    verified_at~,
    stale_reason~,
    extra_missing=truncations[:],
  )
  {
    project: folded.project,
    filter_effort: match filter_effort {
      Some(fe) => Some(@app.WireEffortId(fe.as_str()))
      None => None
    },
    efforts,
    freshness,
  }
}

///|
fn build_outcomes_report_from_folded(
  folded : FoldedReportInput,
  filter_release~ : @app.WireReleaseFilter?,
  filter_effort~ : EffortId?,
  index_backend~ : @app.WireReportIndexBackend,
  verified_at~ : @app.UnixMillis,
  stale_reason~ : String? = None,
) -> @app.WireOutcomeReportView raise @app.WorkflowLedgerWireError {
  // Index active assessments and feedback by portable subject key.
  let assessments_by_subj : Map[String, Array[@app.WireOutcomeAssessmentItem]] = Map([],
  )
  let feedback_by_rel : Map[String, Array[@app.WireReleaseFeedbackItem]] = Map([])
  let releases_by_key : Map[String, (ReleaseRef, DiscoveryRevisionRef?)] = Map([])
  for obs in folded.links_state.observations() {
    if folded.links_state.is_disputed_or_retracted(obs.fact_id()) {
      continue
    }
    match obs.observation() {
      ReleasePublished(release~, delivered_revision~) => {
        let rk = release.to_entity_ref().display()
        let merged_rev : DiscoveryRevisionRef? = match
          (releases_by_key.get(rk), delivered_revision) {
          (_, Some(rev)) => Some(rev)
          (Some((_, prev)), None) => prev
          (None, None) => None
        }
        releases_by_key[rk] = (release, merged_rev)
      }
      OutcomeAssessed(subject~, status~, summary~) => {
        let sk = subject.display()
        let item : @app.WireOutcomeAssessmentItem = {
          fact_id: @app.WireFactId(obs.fact_id().as_str()),
          status: wire_goal_status_of(status),
          summary: @app.WireRationale(summary.as_str()),
          producer: @app.WireProducerRef(obs.provenance().producer().as_str()),
          observed_at: obs.provenance().observed_at(),
        }
        match assessments_by_subj.get(sk) {
          Some(arr) => arr.push(item)
          None => assessments_by_subj[sk] = [item]
        }
      }
      ReleaseFeedbackRecorded(
        release~,
        origin_discovery~,
        origin_revision~,
        followup_discovery~,
        summary~,
      ) => {
        let rk = release.to_entity_ref().display()
        let item : @app.WireReleaseFeedbackItem = {
          fact_id: @app.WireFactId(obs.fact_id().as_str()),
          origin_discovery: @app.WireDiscoveryId(origin_discovery.as_str()),
          origin_revision: @app.WireRevisionNumber(origin_revision.to_int()),
          followup_discovery: @app.WireDiscoveryId(followup_discovery.as_str()),
          summary: @app.WireRationale(summary.as_str()),
          producer: @app.WireProducerRef(obs.provenance().producer().as_str()),
          observed_at: obs.provenance().observed_at(),
        }
        match feedback_by_rel.get(rk) {
          Some(arr) => arr.push(item)
          None => feedback_by_rel[rk] = [item]
        }
      }
      _ => ()
    }
  }
  let rel_keys = releases_by_key.keys().collect()
  rel_keys.sort()
  let wire_releases : Array[@app.WireReleaseOutcomeItem] = []
  for rk in rel_keys {
    if filter_release is Some(fr) && !rk.contains(fr.to_string()) {
      continue
    }
    if releases_by_key.get(rk) is Some((rel, dr_opt)) {
      let assess = assessments_by_subj.get(rk).unwrap_or([])
      let goal_status : @app.WireGoalOutcomeStatus = if assess.is_empty() {
        Unknown
      } else {
        assess[assess.length() - 1].status
      }
      let missing_ev : Array[String] = []
      if assess.is_empty() {
        missing_ev.push(
          "No explicit goal outcome assessment recorded for \{rk}; release delivery alone does not establish goal achievement.",
        )
      }
      wire_releases.push({
        release: wire_release_ref_of(rel),
        delivered_revision: match dr_opt {
          Some(dr) => Some(wire_discovery_rev_ref_of(dr))
          None => None
        },
        goal_status,
        assessments: ReadOnlyArray::from_array(assess),
        missing_evidence: ReadOnlyArray::from_array(missing_ev),
        feedback: ReadOnlyArray::from_array(
          feedback_by_rel.get(rk).unwrap_or([]),
        ),
      })
    }
  }
  let sorted_efforts = folded.links_state.efforts().iter().collect()
  sorted_efforts.sort_by((a, b) => {
    a.effort_id().as_str().compare(b.effort_id().as_str())
  })
  let wire_efforts : Array[@app.WireEffortOutcomeItem] = []
  for effort in sorted_efforts {
    if filter_effort is Some(fe) && fe != effort.effort_id() {
      continue
    }
    let ek = effort.entity_ref().display()
    let assess = assessments_by_subj.get(ek).unwrap_or([])
    let goal_status : @app.WireGoalOutcomeStatus = if assess.is_empty() {
      Unknown
    } else {
      assess[assess.length() - 1].status
    }
    let missing_ev : Array[String] = []
    if assess.is_empty() {
      missing_ev.push("No explicit goal outcome assessment recorded for \{ek}.")
    }
    wire_efforts.push({
      effort_id: @app.WireEffortId(effort.effort_id().as_str()),
      kind: effort.kind().to_wire(),
      title: @app.WireDiscoveryTitle(effort.title().as_str()),
      goal_status,
      assessments: ReadOnlyArray::from_array(assess),
      missing_evidence: ReadOnlyArray::from_array(missing_ev),
    })
  }
  let freshness = build_report_freshness(
    folded,
    index_backend~,
    verified_at~,
    stale_reason~,
  )
  {
    project: folded.project,
    filter_release,
    filter_effort: match filter_effort {
      Some(fe) => Some(@app.WireEffortId(fe.as_str()))
      None => None
    },
    releases: ReadOnlyArray::from_array(wire_releases),
    efforts: ReadOnlyArray::from_array(wire_efforts),
    freshness,
  }
}

///|
fn discovery_event_timeline_info(
  ev : WorkflowLedgerEvent,
  seq : Int64,
) -> (FactId, @app.WireLedgerFactKind, String, ProducerRef, @app.UnixMillis) {
  match ev {
    DiscoveryRecorded(
      fact_id~,
      discovery_id~,
      title~,
      producer~,
      recorded_at~,
      ..
    ) =>
      (
        fact_id,
        DiscoveryRecorded,
        "Recorded discovery \{discovery_id.as_str()} (\{title.as_str()})",
        producer,
        recorded_at,
      )
    RevisionRecorded(
      fact_id~,
      revision~,
      status~,
      source_ref~,
      producer~,
      recorded_at~,
      ..
    ) => {
      let st_label = match status {
        Draft => "Draft"
        Ready => "Ready"
      }
      (
        fact_id,
        RevisionRecorded,
        "Recorded revision r\{revision.to_int()} [\{st_label}] (\{source_ref.as_str()})",
        producer,
        recorded_at,
      )
    }
    DiscoveryDeferred(fact_id~, producer~, rationale~, recorded_at~) =>
      (
        fact_id,
        DiscoveryDeferred,
        "Deferred discovery: \{rationale.as_str()}",
        producer,
        recorded_at,
      )
    DiscoveryWithdrawn(fact_id~, producer~, rationale~, recorded_at~) =>
      (
        fact_id,
        DiscoveryWithdrawn,
        "Withdrew discovery: \{rationale.as_str()}",
        producer,
        recorded_at,
      )
    IntentHandoffRecorded(
      fact_id~,
      revision~,
      workflow~,
      producer~,
      recorded_at~,
      ..
    ) =>
      (
        fact_id,
        IntentHandoffRecorded,
        "Handed off revision r\{revision.to_int()} via \{workflow.to_string()}",
        producer,
        recorded_at,
      )
    RecordSetAside(marker~) =>
      (
        marker_report_fact_id(marker, seq),
        RecordSetAside,
        "Set aside damaged record (repair \{marker.repair_id().as_str()}): \{marker.reason().as_str()}",
        marker.producer(),
        marker.recorded_at(),
      )
  }
}

///|
fn link_event_timeline_info(
  ev : LedgerLinkEvent,
  seq : Int64,
) -> (FactId, @app.WireLedgerFactKind, String, ProducerRef, @app.UnixMillis) {
  match ev {
    EffortRegistered(fact_id~, effort_id~, title~, provenance~, ..) =>
      (
        fact_id,
        EffortRegistered,
        "Registered effort \{effort_id.as_str()} (\{title.as_str()})",
        provenance.producer(),
        provenance.observed_at(),
      )
    LinkAdded(fact_id~, link_id~, from_ref~, to_ref~, provenance~, ..) =>
      (
        fact_id,
        LinkAdded,
        "Added link \{link_id.as_str()}: \{from_ref.display()} -> \{to_ref.display()}",
        provenance.producer(),
        provenance.observed_at(),
      )
    LinkRemoved(fact_id~, link_id~, provenance~) =>
      (
        fact_id,
        LinkRemoved,
        "Removed link \{link_id.as_str()}",
        provenance.producer(),
        provenance.observed_at(),
      )
    ObservationRecorded(fact_id~, observation~, provenance~) => {
      let summary = match observation {
        PullRequestStateObserved(pr~, state~, ..) =>
          "Observed \{pr.to_entity_ref().display()} state=\{wire_pr_state_of(state).label()}"
        RunOutcomeObserved(run~, outcome~) =>
          "Observed run \{run.run_id().to_string()} outcome=\{run_outcome_label(outcome)}"
        ReleasePublished(release~, ..) =>
          "Published release \{release.to_entity_ref().display()}"
        OutcomeAssessed(subject~, status~, ..) =>
          "Assessed \{subject.display()} outcome=\{wire_goal_status_of(status).label()}"
        ReleaseFeedbackRecorded(release~, followup_discovery~, ..) =>
          "Recorded feedback on \{release.to_entity_ref().display()} -> \{followup_discovery.as_str()}"
      }
      (
        fact_id,
        ObservationRecorded,
        summary,
        provenance.producer(),
        provenance.observed_at(),
      )
    }
    FactCorrected(fact_id~, corrects_fact~, provenance~, ..) =>
      (
        fact_id,
        FactCorrected,
        "Corrected fact \{corrects_fact.as_str()}",
        provenance.producer(),
        provenance.observed_at(),
      )
    RecordSetAside(marker~) =>
      (
        marker_report_fact_id(marker, seq),
        RecordSetAside,
        "Set aside damaged record (repair \{marker.repair_id().as_str()}): \{marker.reason().as_str()}",
        marker.producer(),
        marker.recorded_at(),
      )
  }
}

///|
fn scoped_discovery_stream_key(
  scope : @app.WireReportScope,
  disc_id : DiscoveryId,
) -> String {
  match scope {
    Private => discovery_stream_name(disc_id)
    Published => published_discovery_stream_id(disc_id).as_string()
  }
}

///|
fn scoped_links_stream_key(scope : @app.WireReportScope) -> String {
  match scope {
    Private => project_links_stream_name
    Published => published_links_stream_id().as_string()
  }
}

///|
fn build_history_report_from_folded(
  folded : FoldedReportInput,
  filter_discovery~ : DiscoveryId?,
  filter_effort~ : EffortId?,
  index_backend~ : @app.WireReportIndexBackend,
  verified_at~ : @app.UnixMillis,
  stale_reason~ : String? = None,
) -> @app.WireHistoryReportView raise @app.WorkflowLedgerWireError {
  let (_, delivered_releases) = collect_delivered_revision_links(
    folded.links_state,
  )
  // Collect follow-up discoveries per originating discovery.
  let followups_by_disc : Map[DiscoveryId, Array[DiscoveryId]] = Map([])
  for obs in folded.links_state.observations() {
    if folded.links_state.is_disputed_or_retracted(obs.fact_id()) {
      continue
    }
    if obs.observation()
      is ReleaseFeedbackRecorded(origin_discovery~, followup_discovery~, ..) {
      match followups_by_disc.get(origin_discovery) {
        Some(arr) =>
          if !arr.contains(followup_discovery) {
            arr.push(followup_discovery)
          }
        None => followups_by_disc[origin_discovery] = [followup_discovery]
      }
    }
  }
  // Map fact_id -> correcting fact IDs.
  let corrections_for : Map[FactId, Array[FactId]] = Map([])
  for corr in folded.links_state.corrections() {
    match corrections_for.get(corr.corrects_fact()) {
      Some(arr) => arr.push(corr.fact_id())
      None => corrections_for[corr.corrects_fact()] = [corr.fact_id()]
    }
  }
  let wire_discoveries : Array[@app.WireHistoricalDiscoveryItem] = []
  for pair in folded.discoveries {
    let (disc_id, st) = pair
    if filter_discovery is Some(fd) && fd != disc_id {
      continue
    }
    let detail_opt = state_to_wire_detail(
      st,
      verified_at~,
      journal_configured=folded.scope is Published ||
        folded.published_commit_id is Some(_),
    )
    if detail_opt is Some(detail) {
      let rels_seen : Map[String, @app.WireReleaseRef] = Map([])
      for rev in detail.revisions {
        let key = "discovery:\{disc_id.as_str()}@r\{rev.revision.to_int()}"
        for rel in delivered_releases.get(key).unwrap_or([]) {
          rels_seen[rel.to_entity_ref().display()] = wire_release_ref_of(rel)
        }
      }
      let rel_keys = rels_seen.keys().collect()
      rel_keys.sort()
      let wire_rels : Array[@app.WireReleaseRef] = []
      for rk in rel_keys {
        if rels_seen.get(rk) is Some(wr) {
          wire_rels.push(wr)
        }
      }
      let fups = followups_by_disc.get(disc_id).unwrap_or([])
      fups.sort_by((a, b) => a.as_str().compare(b.as_str()))
      let wire_fups : Array[@app.WireDiscoveryId] = []
      for f in fups {
        wire_fups.push(@app.WireDiscoveryId(f.as_str()))
      }
      wire_discoveries.push({
        discovery_id: detail.discovery_id,
        title: detail.title,
        lifecycle: detail.lifecycle,
        source_ref: detail.source_ref,
        producer: detail.producer,
        rationale: detail.rationale,
        revisions: detail.revisions,
        handoffs: detail.handoffs,
        delivered_in_releases: ReadOnlyArray::from_array(wire_rels),
        followup_discoveries: ReadOnlyArray::from_array(wire_fups),
      })
    }
  }
  let (efforts, truncations) = build_effort_progress_items(
    folded, filter_effort,
  )
  // Build deterministic ordered timeline across discoveries and links.
  let timeline : Array[@app.WireHistoryTimelineEntry] = []
  for pair in folded.discovery_events {
    let (disc_id, events) = pair
    if filter_discovery is Some(fd) && fd != disc_id {
      continue
    }
    let stream = scoped_discovery_stream_key(folded.scope, disc_id)
    for stored in events {
      let (fid, fkind, summary, producer, recorded_at) = discovery_event_timeline_info(
        stored.event(),
        stored.sequence(),
      )
      let corr_fids : Array[@app.WireFactId] = []
      for cf in corrections_for.get(fid).unwrap_or([]) {
        corr_fids.push(@app.WireFactId(cf.as_str()))
      }
      timeline.push({
        source_stream: stream,
        sequence: stored.sequence(),
        fact_id: @app.WireFactId(fid.as_str()),
        fact_kind: fkind,
        summary,
        producer: @app.WireProducerRef(producer.as_str()),
        recorded_at,
        corrected_by: ReadOnlyArray::from_array(corr_fids),
      })
    }
  }
  if filter_discovery is None {
    for stored in folded.link_events {
      let (fid, fkind, summary, producer, recorded_at) = link_event_timeline_info(
        stored.event(),
        stored.sequence(),
      )
      let corr_fids : Array[@app.WireFactId] = []
      for cf in corrections_for.get(fid).unwrap_or([]) {
        corr_fids.push(@app.WireFactId(cf.as_str()))
      }
      timeline.push({
        source_stream: scoped_links_stream_key(folded.scope),
        sequence: stored.sequence(),
        fact_id: @app.WireFactId(fid.as_str()),
        fact_kind: fkind,
        summary,
        producer: @app.WireProducerRef(producer.as_str()),
        recorded_at,
        corrected_by: ReadOnlyArray::from_array(corr_fids),
      })
    }
  }
  timeline.sort_by((a, b) => {
    let t_cmp = a.recorded_at.to_int64().compare(b.recorded_at.to_int64())
    if t_cmp != 0 {
      return t_cmp
    }
    let s_cmp = a.source_stream.compare(b.source_stream)
    if s_cmp != 0 {
      return s_cmp
    }
    a.sequence.compare(b.sequence)
  })
  let unresolved_decisions = collect_unresolved_decisions(
    folded, filter_discovery,
  )
  let freshness = build_report_freshness(
    folded,
    index_backend~,
    verified_at~,
    stale_reason~,
    extra_missing=truncations[:],
  )
  {
    project: folded.project,
    filter_discovery: match filter_discovery {
      Some(fd) => Some(@app.WireDiscoveryId(fd.as_str()))
      None => None
    },
    filter_effort: match filter_effort {
      Some(fe) => Some(@app.WireEffortId(fe.as_str()))
      None => None
    },
    discoveries: ReadOnlyArray::from_array(wire_discoveries),
    efforts,
    timeline: ReadOnlyArray::from_array(timeline),
    unresolved_decisions,
    freshness,
  }
}

///|
/// Builds the portable handoff & Ready backlog report (`ledger report handoffs`).
pub fn build_handoffs_report(
  sources : ReportSourceBundle,
  filter_discovery~ : DiscoveryId? = None,
  index_backend~ : @app.WireReportIndexBackend = PortableFold,
  verified_at~ : @app.UnixMillis,
  stale_reason~ : String? = None,
) -> @app.WireHandoffReportView raise @app.WorkflowLedgerWireError {
  let folded = fold_report_sources(sources)
  build_handoffs_report_from_folded(
    folded,
    filter_discovery~,
    index_backend~,
    verified_at~,
    stale_reason~,
  )
}

///|
/// Builds the portable effort progress report (`ledger report progress`).
pub fn build_progress_report(
  sources : ReportSourceBundle,
  filter_effort~ : EffortId? = None,
  index_backend~ : @app.WireReportIndexBackend = PortableFold,
  verified_at~ : @app.UnixMillis,
  stale_reason~ : String? = None,
) -> @app.WireProgressReportView raise @app.WorkflowLedgerWireError {
  let folded = fold_report_sources(sources)
  build_progress_report_from_folded(
    folded,
    filter_effort~,
    index_backend~,
    verified_at~,
    stale_reason~,
  )
}

///|
/// Builds the portable release & effort outcome report (`ledger report outcomes`).
pub fn build_outcomes_report(
  sources : ReportSourceBundle,
  filter_release~ : @app.WireReleaseFilter? = None,
  filter_effort~ : EffortId? = None,
  index_backend~ : @app.WireReportIndexBackend = PortableFold,
  verified_at~ : @app.UnixMillis,
  stale_reason~ : String? = None,
) -> @app.WireOutcomeReportView raise @app.WorkflowLedgerWireError {
  let folded = fold_report_sources(sources)
  build_outcomes_report_from_folded(
    folded,
    filter_release~,
    filter_effort~,
    index_backend~,
    verified_at~,
    stale_reason~,
  )
}

///|
/// Builds the portable full historical provenance report (`ledger report history`).
pub fn build_history_report(
  sources : ReportSourceBundle,
  filter_discovery~ : DiscoveryId? = None,
  filter_effort~ : EffortId? = None,
  index_backend~ : @app.WireReportIndexBackend = PortableFold,
  verified_at~ : @app.UnixMillis,
  stale_reason~ : String? = None,
) -> @app.WireHistoryReportView raise @app.WorkflowLedgerWireError {
  let folded = fold_report_sources(sources)
  build_history_report_from_folded(
    folded,
    filter_discovery~,
    filter_effort~,
    index_backend~,
    verified_at~,
    stale_reason~,
  )
}

///|
/// Closed classification of indexed workflow ledger entities (`IDX-1`).
#derive(Eq, Hash, Debug)
pub(all) enum IndexedEntityKind {
  Discovery
  Revision
  Effort
}

///|
/// Returns the canonical storage label for an `IndexedEntityKind`.
pub fn IndexedEntityKind::label(self : IndexedEntityKind) -> String {
  match self {
    Discovery => "discovery"
    Revision => "revision"
    Effort => "effort"
  }
}

///|
/// Indexed entity row materialized into the local SQLite index (`IDX-1`).
#derive(Eq, Debug)
pub(all) struct IndexedEntityRow {
  entity_kind : IndexedEntityKind
  entity_key : String
  revision_key : String
  source_stream : String
  summary_json : Json
}

///|
/// Indexed typed link row materialized into the local SQLite index with dual
/// `from_key` and `to_key` indexes (`IDX-1`).
#derive(Eq, Debug)
pub(all) struct IndexedLinkRow {
  link_id : LinkId
  from_key : String
  to_key : String
  relation : LinkRelation
  active : Bool
}

///|
/// Processed source identity row committed inside the same SQLite transaction
/// as derived entities, links, and source progress (`IDX-1`).
#derive(Eq, Debug)
pub(all) struct IndexedIdentityRow {
  stream_key : String
  fact_id : FactId
  sequence_num : Int64
  fact_kind : @app.WireLedgerFactKind
}

///|
/// Complete deterministic bundle produced by `materialize_report_index_bundle`
/// so the native SQLite indexer commits derived rows, processed identities,
/// source progress, and verified report views in one atomic transaction.
#derive(Eq, Debug)
pub(all) struct MaterializedReportBundle {
  project : @app.ProjectId
  scope : @app.WireReportScope
  published_commit_id : @app.WireGitCommitId?
  stream_progress : ReadOnlyArray[@app.WireStreamSourceProgress]
  entities : ReadOnlyArray[IndexedEntityRow]
  links : ReadOnlyArray[IndexedLinkRow]
  identities : ReadOnlyArray[IndexedIdentityRow]
  handoffs : @app.WireHandoffReportView
  progress : @app.WireProgressReportView
  outcomes : @app.WireOutcomeReportView
  history : @app.WireHistoryReportView
}

///|
/// Materializes all four unfiltered reports plus the normalized entity, link,
/// and processed-identity rows for a `ReportSourceBundle` in one pure pass.
pub fn materialize_report_index_bundle(
  sources : ReportSourceBundle,
  index_backend~ : @app.WireReportIndexBackend,
  verified_at~ : @app.UnixMillis,
  stale_reason~ : String? = None,
) -> MaterializedReportBundle raise @app.WorkflowLedgerWireError {
  let folded = fold_report_sources(sources)
  let handoffs = build_handoffs_report_from_folded(
    folded,
    filter_discovery=None,
    index_backend~,
    verified_at~,
    stale_reason~,
  )
  let progress = build_progress_report_from_folded(
    folded,
    filter_effort=None,
    index_backend~,
    verified_at~,
    stale_reason~,
  )
  let outcomes = build_outcomes_report_from_folded(
    folded,
    filter_release=None,
    filter_effort=None,
    index_backend~,
    verified_at~,
    stale_reason~,
  )
  let history = build_history_report_from_folded(
    folded,
    filter_discovery=None,
    filter_effort=None,
    index_backend~,
    verified_at~,
    stale_reason~,
  )
  let entities : Array[IndexedEntityRow] = []
  let identities : Array[IndexedIdentityRow] = []
  let links_stream = scoped_links_stream_key(folded.scope)
  for pair in folded.discoveries {
    let (disc_id, st) = pair
    let stream = scoped_discovery_stream_key(folded.scope, disc_id)
    if st.recorded() is Some(rec) {
      entities.push({
        entity_kind: Discovery,
        entity_key: disc_id.as_str(),
        revision_key: "head",
        source_stream: stream,
        summary_json: Json::object({
          "discovery_id": Json::string(disc_id.as_str()),
          "title": Json::string(rec.title().as_str()),
          "revisions": @json.to_json(rec.revisions().length()),
          "handoffs": @json.to_json(rec.handoffs().length()),
        }),
      })
      for rev in rec.revisions() {
        entities.push({
          entity_kind: Revision,
          entity_key: disc_id.as_str(),
          revision_key: "r\{rev.revision().to_int()}",
          source_stream: stream,
          summary_json: Json::object({
            "discovery_id": Json::string(disc_id.as_str()),
            "revision": @json.to_json(rev.revision().to_int()),
            "source_digest": Json::string(rev.source_digest().as_str()),
          }),
        })
      }
    }
  }
  for pair in folded.discovery_events {
    let (disc_id, events) = pair
    let stream = scoped_discovery_stream_key(folded.scope, disc_id)
    for stored in events {
      let (fid, fkind, _, _, _) = discovery_event_timeline_info(
        stored.event(),
        stored.sequence(),
      )
      identities.push({
        stream_key: stream,
        fact_id: fid,
        sequence_num: stored.sequence(),
        fact_kind: fkind,
      })
    }
  }
  for effort in folded.links_state.efforts() {
    entities.push({
      entity_kind: Effort,
      entity_key: effort.effort_id().as_str(),
      revision_key: "head",
      source_stream: links_stream,
      summary_json: Json::object({
        "effort_id": Json::string(effort.effort_id().as_str()),
        "kind": effort.kind().to_wire().to_json(),
        "title": Json::string(effort.title().as_str()),
      }),
    })
  }
  // Determine effective active link membership (excluding both LinkRemoved and
  // Retracted/Superseded corrections on LinkAdded).
  let active_link_ids : Map[LinkId, Unit] = Map([])
  for al in folded.links_state.active_links() {
    active_link_ids[al.link_id()] = ()
  }
  let links : Array[IndexedLinkRow] = []
  for link in folded.links_state.links() {
    links.push({
      link_id: link.link_id(),
      from_key: link.from_ref().display(),
      to_key: link.to_ref().display(),
      relation: link.relation(),
      active: active_link_ids.contains(link.link_id()),
    })
  }
  for stored in folded.link_events {
    let (fid, fkind, _, _, _) = link_event_timeline_info(
      stored.event(),
      stored.sequence(),
    )
    identities.push({
      stream_key: links_stream,
      fact_id: fid,
      sequence_num: stored.sequence(),
      fact_kind: fkind,
    })
  }
  {
    project: folded.project,
    scope: folded.scope,
    published_commit_id: folded.published_commit_id,
    stream_progress: folded.stream_progress,
    entities: ReadOnlyArray::from_array(entities),
    links: ReadOnlyArray::from_array(links),
    identities: ReadOnlyArray::from_array(identities),
    handoffs,
    progress,
    outcomes,
    history,
  }
}

///|
/// Applies optional CLI/RPC query filters to pre-materialized unfiltered
/// `WireHandoffReportView` / `WireProgressReportView` / `WireOutcomeReportView`
/// / `WireHistoryReportView` snapshots read from SQLite.
pub fn filter_handoffs_report(
  report : @app.WireHandoffReportView,
  filter_discovery : @app.WireDiscoveryId?,
) -> @app.WireHandoffReportView {
  match filter_discovery {
    None => report
    Some(fd) => {
      let backlog = report.ready_backlog
        .iter()
        .filter(item => item.discovery_id == fd)
        .collect()
      let handed = report.handed_off
        .iter()
        .filter(item => item.discovery_id == fd)
        .collect()
      let prefix_disc = "discovery:\{fd.to_string()}"
      let prefix_stream = "wf/d/\{fd.to_string()}"
      let unresolved = report.unresolved_decisions
        .iter()
        .filter(u => {
          u.subject == prefix_disc ||
          u.subject.has_prefix("\{prefix_disc}@") ||
          u.subject == prefix_stream
        })
        .collect()
      {
        ..report,
        filter_discovery: Some(fd),
        ready_backlog: ReadOnlyArray::from_array(backlog),
        handed_off: ReadOnlyArray::from_array(handed),
        unresolved_decisions: ReadOnlyArray::from_array(unresolved),
      }
    }
  }
}

///|
fn filter_freshness_for_effort(
  freshness : @app.WireReportFreshness,
  filter_effort : @app.WireEffortId?,
) -> @app.WireReportFreshness {
  match (filter_effort, freshness.coverage) {
    (Some(fe), Incomplete(missing~)) => {
      let prefix_any = "Attribution paths truncated for effort '"
      let prefix_keep = "Attribution paths truncated for effort '\{fe.to_string()}':"
      let kept = missing
        .iter()
        .filter(m => !m.has_prefix(prefix_any) || m.has_prefix(prefix_keep))
        .collect()
      let coverage : @app.WireCoverageStatus = if kept.is_empty() {
        Complete
      } else {
        Incomplete(missing=ReadOnlyArray::from_array(kept))
      }
      { ..freshness, coverage, }
    }
    _ => freshness
  }
}

///|
/// Applies an optional effort filter to an unfiltered `WireProgressReportView`.
pub fn filter_progress_report(
  report : @app.WireProgressReportView,
  filter_effort : @app.WireEffortId?,
) -> @app.WireProgressReportView {
  match filter_effort {
    None => report
    Some(fe) => {
      let efforts = report.efforts
        .iter()
        .filter(e => e.effort_id == fe)
        .collect()
      {
        ..report,
        filter_effort: Some(fe),
        efforts: ReadOnlyArray::from_array(efforts),
        freshness: filter_freshness_for_effort(report.freshness, Some(fe)),
      }
    }
  }
}

///|
/// Applies optional release and effort filters to an unfiltered
/// `WireOutcomeReportView`.
pub fn filter_outcomes_report(
  report : @app.WireOutcomeReportView,
  filter_release : @app.WireReleaseFilter?,
  filter_effort : @app.WireEffortId?,
) -> @app.WireOutcomeReportView {
  let releases = match filter_release {
    None => report.releases
    Some(fr) =>
      ReadOnlyArray::from_iter(
        report.releases
        .iter()
        .filter(r => {
          let key = "release:\{r.release.forge.to_string()}/\{r.release.repository.to_string()}@\{r.release.tag.to_string()}"
          key.contains(fr.to_string())
        }),
      )
  }
  let efforts = match filter_effort {
    None => report.efforts
    Some(fe) =>
      ReadOnlyArray::from_iter(
        report.efforts.iter().filter(e => e.effort_id == fe),
      )
  }
  {
    ..report,
    filter_release: match filter_release {
      Some(r) => Some(r)
      None => report.filter_release
    },
    filter_effort: match filter_effort {
      Some(e) => Some(e)
      None => report.filter_effort
    },
    releases,
    efforts,
  }
}

///|
/// Applies optional discovery and effort filters to an unfiltered
/// `WireHistoryReportView`, matching stream names for both `Private` and
/// `Published` scopes.
pub fn filter_history_report(
  report : @app.WireHistoryReportView,
  filter_discovery : @app.WireDiscoveryId?,
  filter_effort : @app.WireEffortId?,
) -> @app.WireHistoryReportView {
  let discoveries = match filter_discovery {
    None => report.discoveries
    Some(fd) =>
      ReadOnlyArray::from_iter(
        report.discoveries.iter().filter(d => d.discovery_id == fd),
      )
  }
  let efforts = match filter_effort {
    None => report.efforts
    Some(fe) =>
      ReadOnlyArray::from_iter(
        report.efforts.iter().filter(e => e.effort_id == fe),
      )
  }
  let timeline = match filter_discovery {
    None => report.timeline
    Some(fd) => {
      let stream_opt = Some(DiscoveryId(fd.to_string())) catch { _ => None }
      let target_stream = match stream_opt {
        Some(did) => scoped_discovery_stream_key(report.freshness.scope, did)
        None => ""
      }
      ReadOnlyArray::from_iter(
        report.timeline.iter().filter(t => t.source_stream == target_stream),
      )
    }
  }
  let unresolved = match filter_discovery {
    None => report.unresolved_decisions
    Some(fd) => {
      let prefix_disc = "discovery:\{fd.to_string()}"
      let prefix_stream = "wf/d/\{fd.to_string()}"
      ReadOnlyArray::from_iter(
        report.unresolved_decisions
        .iter()
        .filter(u => {
          u.subject == prefix_disc ||
          u.subject.has_prefix("\{prefix_disc}@") ||
          u.subject == prefix_stream
        }),
      )
    }
  }
  {
    ..report,
    filter_discovery,
    filter_effort,
    discoveries,
    efforts,
    timeline,
    unresolved_decisions: unresolved,
    freshness: filter_freshness_for_effort(report.freshness, filter_effort),
  }
}

///|
fn write_conflicts_fingerprint(
  fp : StringBuilder,
  pending_conflicts : ReadOnlyArray[@journal.Conflict],
) -> Unit {
  fp.write_string("|K:")
  for c in pending_conflicts {
    fp.write_string(c.proposal.id.as_string())
    fp.write_string("@")
    fp.write_string(c.proposal.stream.as_string())
    fp.write_string(":")
    fp.write_string(conflict_reason_summary(c.reason))
    fp.write_string(":")
    let obs_ver = c.observed.version.map(v => v.to_int64()).unwrap_or(0L)
    fp.write_string(obs_ver.to_string())
    fp.write_string(":")
    fp.write_string(c.observed.digest)
    fp.write_string("[")
    for ev in c.proposal.events {
      fp.write_string(ev.id.as_string())
      fp.write_string(",")
    }
    fp.write_string("];")
  }
}

///|
/// Lightweight O(streams) source-progress and fingerprint computation used by
/// the native SQLite index to skip redundant full folds when nothing changed
/// and to detect prefix lineage mismatches before incrementally updating rows.
pub struct ReportSourceSignature {
  stream_progress : ReadOnlyArray[@app.WireStreamSourceProgress]
  published_commit_id : @app.WireGitCommitId?
  published_history : @journal.History?
  repair_revision : RepairRevision?
  fingerprint : String
}

///|
/// Extracts the repair revision token recorded inside a stored report index
/// `state_fingerprint`, if any (`SAFE-1`, finding 4).
pub fn repair_revision_token_from_fingerprint(fingerprint : String) -> String? {
  for segment in fingerprint.split("|") {
    if segment.has_prefix("R:") {
      let tok = segment[2:].to_owned()
      return if tok == "-" || tok.is_empty() { None } else { Some(tok) }
    }
  }
  None
}

///|
/// Computes the lightweight source-progress and state fingerprint for `sources`.
pub fn compute_report_source_signature(
  sources : ReportSourceBundle,
) -> ReportSourceSignature {
  let progress : Array[@app.WireStreamSourceProgress] = []
  let fp = StringBuilder()
  match sources {
    PrivateSources(
      project~,
      discoveries~,
      links~,
      published_commit_id~,
      published_history~,
      pending_conflicts~,
      repair_state~,
    ) => {
      fp.write_string("private|")
      fp.write_string(project.to_string())
      fp.write_string("|R:")
      fp.write_string(
        match repair_state.last_revision() {
          Some(rev) => rev.token()
          None => "-"
        },
      )
      fp.write_string("|SD:")
      fp.write_string(repair_state.set_aside_discoveries().to_string())
      fp.write_string("|SR:")
      fp.write_string(repair_state.retention_set_aside_records().to_string())
      let sorted_disc = discoveries.iter().collect()
      sorted_disc.sort_by((a, b) => a.0.as_str().compare(b.0.as_str()))
      for pair in sorted_disc {
        let (disc_id, events) = pair
        let last_seq = if events.is_empty() {
          0L
        } else {
          events[events.length() - 1].sequence()
        }
        let sname = discovery_stream_name(disc_id)
        progress.push(make_local_stream_progress(sname, last_seq))
        fp.write_string("|L:")
        fp.write_string(sname)
        fp.write_string("=")
        fp.write_string(last_seq.to_string())
        for ev in events {
          if ev.event() is RecordSetAside(marker~) {
            fp.write_string(";M:")
            fp.write_string(ev.sequence().to_string())
            fp.write_string(":")
            fp.write_string(marker.repair_id().as_str())
          }
        }
      }
      if !links.is_empty() {
        let links_last_seq = links[links.length() - 1].sequence()
        progress.push(
          make_local_stream_progress(project_links_stream_name, links_last_seq),
        )
        fp.write_string("|L:")
        fp.write_string(project_links_stream_name)
        fp.write_string("=")
        fp.write_string(links_last_seq.to_string())
        for ev in links {
          if ev.event() is RecordSetAside(marker~) {
            fp.write_string(";M:")
            fp.write_string(ev.sequence().to_string())
            fp.write_string(":")
            fp.write_string(marker.repair_id().as_str())
          }
        }
      }
      fp.write_string("|H:")
      match published_history {
        Some(hist) => {
          fp.write_string("1")
          let sids = hist.streams().iter().collect()
          sids.sort_by((a, b) => a.as_string().compare(b.as_string()))
          for sid in sids {
            let tail = hist.tail(sid)
            let ver = tail.version.map(v => v.to_int64()).unwrap_or(0L)
            progress.push(
              make_published_stream_progress(sid.as_string(), ver, tail.digest),
            )
            fp.write_string("|P:")
            fp.write_string(sid.as_string())
            fp.write_string("=")
            fp.write_string(ver.to_string())
            fp.write_string(":")
            fp.write_string(tail.digest)
          }
        }
        None => fp.write_string("0")
      }
      fp.write_string("|C:")
      match published_commit_id {
        Some(cid) => fp.write_string(cid.to_string())
        None => fp.write_string("-")
      }
      write_conflicts_fingerprint(fp, pending_conflicts)
      {
        stream_progress: ReadOnlyArray::from_array(progress),
        published_commit_id,
        published_history,
        repair_revision: repair_state.last_revision(),
        fingerprint: fp.to_string(),
      }
    }
    PublishedSources(
      project~,
      journal_configured~,
      published_commit_id~,
      published_history~,
      pending_conflicts~,
      missing_reason~,
    ) => {
      fp.write_string("published|")
      fp.write_string(project.to_string())
      fp.write_string("|cfg:")
      fp.write_string(if journal_configured { "1" } else { "0" })
      fp.write_string("|M:")
      fp.write_string(missing_reason.unwrap_or("-"))
      fp.write_string("|H:")
      match published_history {
        Some(hist) => {
          fp.write_string("1")
          let sids = hist.streams().iter().collect()
          sids.sort_by((a, b) => a.as_string().compare(b.as_string()))
          for sid in sids {
            let tail = hist.tail(sid)
            let ver = tail.version.map(v => v.to_int64()).unwrap_or(0L)
            progress.push(
              make_published_stream_progress(sid.as_string(), ver, tail.digest),
            )
            fp.write_string("|P:")
            fp.write_string(sid.as_string())
            fp.write_string("=")
            fp.write_string(ver.to_string())
            fp.write_string(":")
            fp.write_string(tail.digest)
          }
        }
        None => fp.write_string("0")
      }
      fp.write_string("|C:")
      match published_commit_id {
        Some(cid) => fp.write_string(cid.to_string())
        None => fp.write_string("-")
      }
      write_conflicts_fingerprint(fp, pending_conflicts)
      {
        stream_progress: ReadOnlyArray::from_array(progress),
        published_commit_id,
        published_history,
        repair_revision: None,
        fingerprint: fp.to_string(),
      }
    }
  }
}

///|
/// Marks a cached `WireReportFreshness` as `Stale` when prefix lineage or
/// projection schema version changes before a verified rebuild.
pub fn mark_freshness_stale(
  freshness : @app.WireReportFreshness,
  reason : String,
  verified_at~ : @app.UnixMillis,
) -> @app.WireReportFreshness {
  { ..freshness, coverage: Stale(reason~), verified_at, }
}
