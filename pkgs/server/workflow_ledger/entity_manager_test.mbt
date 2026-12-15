// Local Moon-Lander `EntityManager` verification for `add-workflow-ledger`
// Task 2.3: parallel activation, stop-and-restart recovery, stream key
// enforcement, and optimistic concurrency conflict handling on `wasm`, `js`,
// and `native`.

///|
priv struct GatedLedgerEventStore {
  inner : @eventing_mem.InMemoryEventStore
  read_counts : Map[@eventing.StreamId, Int32]
  append_counts : Map[@eventing.StreamId, Int32]
  on_read : Ref[async (@eventing.StreamId, Int32) -> Unit]
  on_append : Ref[async (@eventing.StreamId, Int32) -> Unit]
}

///|
fn GatedLedgerEventStore::new() -> GatedLedgerEventStore {
  {
    inner: @eventing_mem.InMemoryEventStore(
      clock=@eventing.Clock::fixed(@eventing.Timestamp::zero()),
    ),
    read_counts: {},
    append_counts: {},
    on_read: Ref((_, _) => ()),
    on_append: Ref((_, _) => ()),
  }
}

///|
fn GatedLedgerEventStore::reads_for(
  self : GatedLedgerEventStore,
  stream_id : @eventing.StreamId,
) -> Int32 {
  self.read_counts.get(stream_id).unwrap_or(0)
}

///|
fn GatedLedgerEventStore::appends_for(
  self : GatedLedgerEventStore,
  stream_id : @eventing.StreamId,
) -> Int32 {
  self.append_counts.get(stream_id).unwrap_or(0)
}

///|
impl @eventing.EventStore for GatedLedgerEventStore with fn append(
  self,
  stream_id,
  expected,
  events,
  stream_type~,
) {
  let count = self.append_counts.get(stream_id).unwrap_or(0) + 1
  self.append_counts[stream_id] = count
  (self.on_append.val)(stream_id, count) catch {
    @eventing.ConcurrencyConflict(..) as e => raise e
    @eventing.DuplicateEventId(..) as e => raise e
    @eventing.CodecError(_) as e => raise e
    @eventing.InvalidStream(..) as e => raise e
    @eventing.StorageError(..) as e => raise e
    other => raise @eventing.EventStoreError::StorageError(reason="\{other}")
  }
  self.inner.append_sync(stream_id, expected, events, stream_type?)
}

///|
impl @eventing.EventStore for GatedLedgerEventStore with fn read_stream(
  self,
  stream_id,
  options~,
) {
  let count = self.read_counts.get(stream_id).unwrap_or(0) + 1
  self.read_counts[stream_id] = count
  (self.on_read.val)(stream_id, count) catch {
    @eventing.ConcurrencyConflict(..) as e => raise e
    @eventing.DuplicateEventId(..) as e => raise e
    @eventing.CodecError(_) as e => raise e
    @eventing.InvalidStream(..) as e => raise e
    @eventing.StorageError(..) as e => raise e
    other => raise @eventing.EventStoreError::StorageError(reason="\{other}")
  }
  self.inner.read_stream_sync(stream_id, options~)
}

///|
impl @eventing.EventStore for GatedLedgerEventStore with fn read_all(
  self,
  options~,
) {
  self.inner.read_all_sync(options~)
}

///|
impl @eventing.EventStore for GatedLedgerEventStore with fn stream_version(
  self,
  stream_id,
) {
  self.inner.stream_version_sync(stream_id)
}

///|
fn seq_id_gen(prefix : String) -> @eventing.IdGenerator {
  let counter : Ref[Int32] = Ref(0)
  @eventing.IdGenerator(() => {
    counter.val = counter.val + 1
    @eventing.EventId("\{prefix}-\{counter.val}") catch {
      _ => abort("valid event id")
    }
  })
}

///|
fn mk_record_discovery_cmd(
  id : String,
  title : String,
  fact_id : String,
) -> @workflow_ledger.WorkflowLedgerCommand raise {
  @workflow_ledger.WorkflowLedgerCommand::RecordDiscovery(
    fact_id=@workflow_ledger.FactId(fact_id),
    project=@app.ProjectId("urn:mc:proj:search-11223344"),
    discovery_id=@workflow_ledger.DiscoveryId(id),
    title=@workflow_ledger.DiscoveryTitle(title),
    producer=@workflow_ledger.ProducerRef("manager-test"),
    source_ref=@workflow_ledger.SourceRef("docs/ideas/\{id}.md"),
    recorded_at=@app.UnixMillis(1_700_000_000_000L),
    rationale=@workflow_ledger.Rationale("initial discovery"),
  )
}

///|
fn mk_record_revision_cmd(
  id : String,
  fact_id : String,
  digest : String,
) -> @workflow_ledger.WorkflowLedgerCommand raise {
  @workflow_ledger.WorkflowLedgerCommand::RecordRevision(
    fact_id=@workflow_ledger.FactId(fact_id),
    intent_uri=None,
    source_ref=@workflow_ledger.SourceRef("docs/ideas/\{id}.md"),
    source_digest=@workflow_ledger.SourceDigest(digest),
    status=@workflow_ledger.RevisionStatus::Draft,
    producer=@workflow_ledger.ProducerRef("manager-test"),
    rationale=@workflow_ledger.Rationale("revision update"),
    recorded_at=@app.UnixMillis(1_700_000_001_000L),
  )
}

///|
async test "DiscoveryEntityManager parallel activation shares one startup per key while independent streams proceed" {
  let store = GatedLedgerEventStore::new()
  let disc_a = @workflow_ledger.DiscoveryId("disc-a")
  let disc_b = @workflow_ledger.DiscoveryId("disc-b")
  let disc_c = @workflow_ledger.DiscoveryId("disc-c")
  let stream_a = @eventing.StreamId(
    @workflow_ledger.discovery_stream_name(disc_a),
  )
  let stream_c = @eventing.StreamId(
    @workflow_ledger.discovery_stream_name(disc_c),
  )
  let a_entered : @aqueue.Queue[Unit] = @aqueue.Queue(kind=Unbounded)
  let a_release : @aqueue.Queue[Unit] = @aqueue.Queue(kind=Unbounded)
  store.on_read.val = (stream_id, _) => {
    if stream_id == stream_a {
      a_entered.put(())
      a_release.get()
    }
  }
  @actors_rt.scope(scope => {
    let mgr = @workflow_ledger.DiscoveryEntityManager::spawn(
      scope,
      store~,
      id_generator=seq_id_gen("par"),
    )
    // Warm up disc-b first.
    let res_b0 = mgr.execute(
      disc_b,
      mk_record_discovery_cmd("disc-b", "B", "f-b0"),
    )
    @expect.expect(res_b0.is_accepted()).to_be_true()

    @aio.with_task_group(group => {
      // Hold disc-a's hydration read.
      let call_a1 = group.spawn(() => {
        mgr.execute(disc_a, mk_record_discovery_cmd("disc-a", "A", "f-a1"))
      })
      a_entered.get()

      // Second concurrent command for the same discovery shares disc-a's startup.
      let call_a2 = group.spawn(() => {
        mgr.execute(
          disc_a,
          mk_record_revision_cmd(
            "disc-a", "f-a2", "fnv1a64:1111111111111111:10",
          ),
        )
      })

      // Warm disc-b and cold disc-c BOTH complete while disc-a is still blocked.
      let res_b1 = mgr.execute(
        disc_b,
        mk_record_revision_cmd("disc-b", "f-b1", "fnv1a64:2222222222222222:10"),
      )
      let res_c0 = mgr.execute(
        disc_c,
        mk_record_discovery_cmd("disc-c", "C", "f-c0"),
      )
      @expect.expect_all(s => {
        s.expect(res_b1.is_accepted()).to_be_true()
        s.expect(res_c0.is_accepted()).to_be_true()
        s.expect(store.reads_for(stream_c)).to_equal(1)
      })

      // Release disc-a: both commands complete in order with only a single read!
      a_release.put(())
      let out_a1 = call_a1.wait()
      let out_a2 = call_a2.wait()
      let state_a = mgr.state(disc_a)
      @expect.expect_all(s => {
        s.expect(out_a1.is_accepted()).to_be_true()
        s.expect(out_a2.is_accepted()).to_be_true()
        s.expect(store.reads_for(stream_a)).to_equal(1)
        s.expect(state_a.revisions().length()).to_equal(1)
      })
    })
    mgr.stop()
  })
}

///|
async test "DiscoveryEntityManager and ProjectLinksEntityManager recover full state across restart" {
  let store = GatedLedgerEventStore::new()
  let proj = @app.ProjectId("urn:mc:proj:search-11223344")
  let disc = @workflow_ledger.DiscoveryId("offline-search")
  let prov = @workflow_ledger.ObservationProvenance(
    producer=@workflow_ledger.ProducerRef("manager-test"),
    source=@workflow_ledger.SourceAuthorityId("github.com"),
    source_revision=@workflow_ledger.SourceRevision("rev-1"),
    observed_at=@app.UnixMillis(1_700_000_000_000L),
    effective_at=None,
    rationale=@workflow_ledger.Rationale("restart persistence"),
  )

  // Session 1: write discovery + effort, then shut down cleanly.
  @actors_rt.scope(scope => {
    let disc_mgr = @workflow_ledger.DiscoveryEntityManager::spawn(
      scope,
      store~,
      id_generator=seq_id_gen("s1-d"),
    )
    let links_mgr = @workflow_ledger.ProjectLinksEntityManager::spawn(
      scope,
      project=proj,
      store~,
      id_generator=seq_id_gen("s1-l"),
    )
    let r1 = disc_mgr.execute(
      disc,
      mk_record_discovery_cmd("offline-search", "Offline Search", "f-d1"),
    )
    let r1_rev = disc_mgr.execute(
      disc,
      mk_record_revision_cmd(
        "offline-search", "f-d1r", "fnv1a64:0123456789abcdef:42",
      ),
    )
    let r2 = links_mgr.execute(
      RegisterEffort(
        fact_id=@workflow_ledger.FactId("f-e1"),
        project=proj,
        effort_id=@workflow_ledger.EffortId("camp-1"),
        kind=Campaign,
        title=@workflow_ledger.DiscoveryTitle("Offline Search Campaign"),
        provenance=prov,
      ),
    )
    @expect.expect_all(s => {
      s.expect(r1.is_accepted()).to_be_true()
      s.expect(r1_rev.is_accepted()).to_be_true()
      s.expect(r2.is_accepted()).to_be_true()
    })
    disc_mgr.stop()
    links_mgr.stop()
  })

  // Session 2: fresh managers hydrate persisted streams from the same store and continue.
  @actors_rt.scope(scope => {
    let disc_mgr = @workflow_ledger.DiscoveryEntityManager::spawn(
      scope,
      store~,
      id_generator=seq_id_gen("s2-d"),
    )
    let links_mgr = @workflow_ledger.ProjectLinksEntityManager::spawn(
      scope,
      project=proj,
      store~,
      id_generator=seq_id_gen("s2-l"),
    )
    let disc_state = disc_mgr.state(disc)
    let links_state = links_mgr.state()
    let rev2 = disc_mgr.execute(
      disc,
      mk_record_revision_cmd(
        "offline-search", "f-d2", "fnv1a64:abcdef0123456789:55",
      ),
    )
    let disc_after = disc_mgr.state(disc)
    let dup_effort = links_mgr.execute(
      RegisterEffort(
        fact_id=@workflow_ledger.FactId("f-e1-dup"),
        project=proj,
        effort_id=@workflow_ledger.EffortId("camp-1"),
        kind=Campaign,
        title=@workflow_ledger.DiscoveryTitle("Duplicate"),
        provenance=prov,
      ),
    )
    @expect.expect_all(s => {
      s.expect(disc_state.revisions().length()).to_equal(1)
      s.expect(links_state.efforts().length()).to_equal(1)
      s.expect(rev2.is_accepted()).to_be_true()
      s.expect(disc_after.revisions().length()).to_equal(2)
      s
      .expect(
        match dup_effort {
          Rejected(rejection=EffortAlreadyExists(..)) => true
          _ => false
        },
      )
      .to_be_true()
    })
    disc_mgr.stop()
    links_mgr.stop()
  })
}

///|
async test "ProjectLinksEntityManager retries optimistic concurrency conflicts and enforces updated state" {
  let store = GatedLedgerEventStore::new()
  let proj = @app.ProjectId("urn:mc:proj:search-11223344")
  let links_stream = @eventing.StreamId(
    @workflow_ledger.project_links_stream_name,
  )
  let prov = @workflow_ledger.ObservationProvenance(
    producer=@workflow_ledger.ProducerRef("manager-test"),
    source=@workflow_ledger.SourceAuthorityId("github.com"),
    source_revision=@workflow_ledger.SourceRevision("rev-1"),
    observed_at=@app.UnixMillis(1_700_000_000_000L),
    effective_at=None,
    rationale=@workflow_ledger.Rationale("conflict test"),
  )
  let codec = @workflow_ledger.links_event_codec()

  @actors_rt.scope(scope => {
    let links_mgr = @workflow_ledger.ProjectLinksEntityManager::spawn(
      scope,
      project=proj,
      store~,
      id_generator=seq_id_gen("conflict"),
      retry_policy=@eventing.RetryPolicy(max_attempts=3),
    )
    // First command warms the actor at stream version 1.
    let first = links_mgr.execute(
      RegisterEffort(
        fact_id=@workflow_ledger.FactId("f-e1"),
        project=proj,
        effort_id=@workflow_ledger.EffortId("camp-1"),
        kind=Campaign,
        title=@workflow_ledger.DiscoveryTitle("Campaign 1"),
        provenance=prov,
      ),
    )
    @expect.expect(first.is_accepted()).to_be_true()

    // Inject an out-of-band concurrent append directly into the backing EventStore
    // so the warm actor's next append hits ConcurrencyConflict, refreshes, and retries!
    let external_event = @workflow_ledger.LedgerLinkEvent::EffortRegistered(
      fact_id=@workflow_ledger.FactId("f-ext"),
      project=proj,
      effort_id=@workflow_ledger.EffortId("epic-ext"),
      kind=Epic,
      title=@workflow_ledger.DiscoveryTitle("External Epic"),
      provenance=prov,
    )
    let encoded = codec.encode(external_event)
    let ext_id = @eventing.EventId("ext-1")
    ignore(
      store.inner.append_sync(
        links_stream,
        @eventing.ExpectedVersion::Exact(@eventing.StreamVersion::first()),
        [
          @eventing.ProposedEvent(
            event_id=ext_id,
            event_type=encoded.event_type(),
            schema_version=encoded.schema_version(),
            payload=encoded.payload(),
          ),
        ],
      ),
    )

    // 1) Compatible command: hits ConcurrencyConflict on first attempt, re-hydrates,
    //    retries, and succeeds on top of the external event!
    let compat = links_mgr.execute(
      RegisterEffort(
        fact_id=@workflow_ledger.FactId("f-e2"),
        project=proj,
        effort_id=@workflow_ledger.EffortId("sprint-2"),
        kind=Sprint,
        title=@workflow_ledger.DiscoveryTitle("Sprint 2"),
        provenance=prov,
      ),
    )
    let after_compat = links_mgr.state()

    // 2) Now inject another out-of-band effort and attempt to register the SAME effort ID:
    //    after conflict refresh, the decider sees the conflicting effort and rejects cleanly.
    let external_dup = @workflow_ledger.LedgerLinkEvent::EffortRegistered(
      fact_id=@workflow_ledger.FactId("f-ext-dup"),
      project=proj,
      effort_id=@workflow_ledger.EffortId("push-raced"),
      kind=FeaturePush,
      title=@workflow_ledger.DiscoveryTitle("Raced Push"),
      provenance=prov,
    )
    let encoded_dup = codec.encode(external_dup)
    let ext_id_2 = @eventing.EventId("ext-2")
    let cur_ver = store.inner.stream_version_sync(links_stream).unwrap()
    ignore(
      store.inner.append_sync(
        links_stream,
        @eventing.ExpectedVersion::Exact(cur_ver),
        [
          @eventing.ProposedEvent(
            event_id=ext_id_2,
            event_type=encoded_dup.event_type(),
            schema_version=encoded_dup.schema_version(),
            payload=encoded_dup.payload(),
          ),
        ],
      ),
    )
    let raced = links_mgr.execute(
      RegisterEffort(
        fact_id=@workflow_ledger.FactId("f-e3"),
        project=proj,
        effort_id=@workflow_ledger.EffortId("push-raced"),
        kind=FeaturePush,
        title=@workflow_ledger.DiscoveryTitle("Lost Race Push"),
        provenance=prov,
      ),
    )
    let final_state = links_mgr.state()
    @expect.expect_all(s => {
      s.expect(compat.is_accepted()).to_be_true()
      s.expect(after_compat.efforts().length()).to_equal(3)
      s.expect(store.appends_for(links_stream) >= 3).to_be_true()
      s
      .expect(
        match raced {
          Rejected(rejection=EffortAlreadyExists(..)) => true
          _ => false
        },
      )
      .to_be_true()
      s.expect(final_state.efforts().length()).to_equal(4)
    })
    links_mgr.stop()
  })
}

///|
async test "DiscoveryEntityManager rejects RecordDiscovery with mismatched discovery_id" {
  let store = GatedLedgerEventStore::new()
  let key_a = @workflow_ledger.DiscoveryId("disc-a")
  @actors_rt.scope(scope => {
    let mgr = @workflow_ledger.DiscoveryEntityManager::spawn(
      scope,
      store~,
      id_generator=seq_id_gen("mismatch"),
    )
    let res = mgr.execute(
      key_a,
      mk_record_discovery_cmd("disc-other", "Wrong Key", "f-bad"),
    )
    @expect.expect(
      match res {
        Rejected(rejection=DiscoveryKeyMismatch(..)) => true
        _ => false
      },
    ).to_be_true()
    mgr.stop()
  })
}
