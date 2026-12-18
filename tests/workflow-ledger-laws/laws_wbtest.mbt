// Property-based laws for the workflow ledger domain core, event codec,
// stream-key codec, fold composition, immutable decider transitions, and
// core-to-wire projections (`add-workflow-ledger` Group 1) across all four
// MoonBit targets (`wasm`, `wasm-gc`, `js`, `native`).
//
// Each generated value is built from `Seeds` of `UInt32`, so every generated
// value is valid by construction and every shrink preserves validity.

///|
#derive(@debug.Debug)
priv struct Seeds {
  a : UInt32
  b : UInt32
  c : UInt32
}

///|
impl @quickcheck.Arbitrary for Seeds with fn arbitrary(size, state) {
  {
    a: @quickcheck.Arbitrary::arbitrary(size, state),
    b: @quickcheck.Arbitrary::arbitrary(size, state),
    c: @quickcheck.Arbitrary::arbitrary(size, state),
  }
}

///|
impl @shrink.Shrink for Seeds with fn shrink(self) {
  @shrink.Shrink::shrink((self.a, self.b, self.c)).map(t => {
    a: t.0,
    b: t.1,
    c: t.2,
  })
}

///|
priv struct Dice {
  mut state : UInt32
}

///|
fn Dice::Dice(seed : UInt32) -> Dice {
  { state: seed, }
}

///|
fn Dice::roll(self : Dice, n : Int32) -> Int32 {
  self.state = self.state * 1664525U + 1013904223U
  ((self.state >> 8) % n.reinterpret_as_uint()).reinterpret_as_int()
}

///|
fn[T] Dice::pick(self : Dice, items : ReadOnlyArray[T]) -> T {
  items[self.roll(items.length())]
}

///|
fn gen_hex(dice : Dice, len : Int32) -> String {
  let digits : ReadOnlyArray[String] = [
    "0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "a", "b", "c", "d", "e", "f",
  ]
  let sb = StringBuilder()
  for _ in 0..<len {
    sb.write_string(dice.pick(digits))
  }
  sb.to_string()
}

///|
fn gen_project_id(dice : Dice) -> @app.ProjectId {
  let slugs : ReadOnlyArray[String] = [
    "a", "a-b", "search", "web-app", "mc-core",
  ]
  let slug = dice.pick(slugs)
  let hex = gen_hex(dice, 8)
  @app.ProjectId("urn:mc:proj:\{slug}-\{hex}") catch {
    _ => panic()
  }
}

///|
fn gen_discovery_id(dice : Dice) -> @workflow_ledger.DiscoveryId {
  let first : ReadOnlyArray[String] = ["a", "A", "b", "Z", "0", "9"]
  let body : ReadOnlyArray[String] = [
    "a", "A", "b", "B", "z", "Z", "0", "7", "-", "_",
  ]
  let extra = dice.roll(24)
  let sb = StringBuilder()
  sb.write_string(dice.pick(first))
  for _ in 0..<extra {
    sb.write_string(dice.pick(body))
  }
  @workflow_ledger.DiscoveryId(sb.to_string()) catch {
    _ => panic()
  }
}

///|
fn gen_fact_id(dice : Dice, prefix : String) -> @workflow_ledger.FactId {
  let suffix = gen_hex(dice, 8)
  @workflow_ledger.FactId("\{prefix}:\{suffix}.1") catch {
    _ => panic()
  }
}

///|
fn gen_producer(dice : Dice) -> @workflow_ledger.ProducerRef {
  let pool : ReadOnlyArray[String] = [
    "researcher:maya", "pm:alex", "ci:verify", "agent:reviewer-1",
  ]
  @workflow_ledger.ProducerRef(dice.pick(pool)) catch {
    _ => panic()
  }
}

///|
fn gen_source_ref(dice : Dice) -> @workflow_ledger.SourceRef {
  let pool : ReadOnlyArray[String] = [
    "notes/offline-search.md", "kb/search/offline-search.md", "docs/ideas/mobile.md",
    "kb/billing/reconcile.md",
  ]
  @workflow_ledger.SourceRef(dice.pick(pool)) catch {
    _ => panic()
  }
}

///|
fn gen_fnv_digest(dice : Dice) -> @workflow_ledger.SourceDigest {
  let hex = gen_hex(dice, 16)
  let size = dice.roll(100_000) + 1
  @workflow_ledger.SourceDigest("fnv1a64:\{hex}:\{size}") catch {
    _ => panic()
  }
}

///|
fn gen_sha_digest(dice : Dice) -> @workflow_ledger.SourceDigest {
  let hex = gen_hex(dice, 64)
  @workflow_ledger.SourceDigest("sha256:\{hex}") catch {
    _ => panic()
  }
}

///|
fn gen_source_digest(dice : Dice) -> @workflow_ledger.SourceDigest {
  if dice.roll(2) == 0 {
    gen_fnv_digest(dice)
  } else {
    gen_sha_digest(dice)
  }
}

///|
fn gen_live_digests_matching(
  dice : Dice,
  recorded : @workflow_ledger.SourceDigest,
) -> @workflow_ledger.LiveSourceDigests {
  match recorded.algorithm() {
    Fnv1a64 =>
      @workflow_ledger.LiveSourceDigests(
        fnv1a64=recorded,
        sha256=gen_sha_digest(dice),
      ) catch {
        _ => panic()
      }
    Sha256 =>
      @workflow_ledger.LiveSourceDigests(
        fnv1a64=gen_fnv_digest(dice),
        sha256=recorded,
      ) catch {
        _ => panic()
      }
  }
}

///|
fn gen_distinct_live_digests(
  dice : Dice,
  recorded : @workflow_ledger.SourceDigest,
) -> @workflow_ledger.LiveSourceDigests {
  let mut fnv = gen_fnv_digest(dice)
  while fnv == recorded {
    fnv = gen_fnv_digest(dice)
  }
  let mut sha = gen_sha_digest(dice)
  while sha == recorded {
    sha = gen_sha_digest(dice)
  }
  @workflow_ledger.LiveSourceDigests(fnv1a64=fnv, sha256=sha) catch {
    _ => panic()
  }
}

///|
fn gen_evidence_refs(
  dice : Dice,
) -> ReadOnlyArray[@workflow_ledger.EvidenceRef] {
  let pool : ReadOnlyArray[String] = [
    "gate:product-lifecycle-v1:refine->deliver:ready:satisfied", "review:okf-pass-1",
    "ci:check-42",
  ]
  let count = dice.roll(3) + 1
  let refs : Array[@workflow_ledger.EvidenceRef] = []
  for i in 0..<count {
    let ev = @workflow_ledger.EvidenceRef(pool[i]) catch { _ => panic() }
    refs.push(ev)
  }
  ReadOnlyArray::from_array(refs)
}

///|
fn gen_title(dice : Dice) -> @workflow_ledger.DiscoveryTitle {
  let pool : ReadOnlyArray[String] = [
    "Offline Search", "Mobile Sync", "Billing Export", "Fast Index",
  ]
  @workflow_ledger.DiscoveryTitle(dice.pick(pool)) catch {
    _ => panic()
  }
}

///|
fn gen_rationale(dice : Dice) -> @workflow_ledger.Rationale {
  let pool : ReadOnlyArray[String] = [
    "Field engineers lose connectivity underground", "Clarified index scope and caching rules",
    "Ready for library and CLI delivery", "Deferred until next quarter",
  ]
  @workflow_ledger.Rationale(dice.pick(pool)) catch {
    _ => panic()
  }
}

///|
fn gen_intent_uri(dice : Dice) -> @intent.PortableIntentUri {
  let products : ReadOnlyArray[String] = ["search", "billing", "sync"]
  let intents : ReadOnlyArray[String] = [
    "offline-search", "reconcile", "cached-index",
  ]
  let prod = @intent.ProductUrn("urn:mc:product:\{dice.pick(products)}") catch {
    _ => panic()
  }
  let intent_id = @intent.IntentKey(dice.pick(intents)) catch { _ => panic() }
  let path = @intent.DocumentPath("kb/\{dice.pick(products)}/intent.md") catch {
    _ => panic()
  }
  @intent.PortableIntentUri::build(product_urn=prod, intent_id~, path~)
}

///|
fn gen_millis(dice : Dice, step : Int32) -> @app.UnixMillis {
  let ms = 1_765_700_000_000L +
    dice.roll(10_000).to_int64() * 1000L +
    step.to_int64() * 60_000L
  @app.UnixMillis(ms) catch {
    _ => panic()
  }
}

///|
fn gen_wf_name(dice : Dice) -> @app.WireWorkflowName {
  let pool : ReadOnlyArray[String] = [
    "product-lifecycle-v1", "openspec-sdlc-v1",
  ]
  @app.WireWorkflowName(dice.pick(pool)) catch {
    _ => panic()
  }
}

///|
fn gen_wf_digest(dice : Dice) -> @app.WorkflowDigest {
  @app.WorkflowDigest("sha256:" + gen_hex(dice, 64)) catch {
    _ => panic()
  }
}

///|
fn has_forbidden_discriminator(json : Json) -> Bool {
  match json {
    Object(map) => {
      if map.contains("kind") || map.contains("type") {
        return true
      }
      for _, v in map {
        if has_forbidden_discriminator(v) {
          return true
        }
      }
      false
    }
    Array(items) => items.iter().any(has_forbidden_discriminator)
    _ => false
  }
}

///|
/// Builds a valid chronological event stream via `decide` so every generated
/// history obeys all domain invariants by construction.
fn gen_valid_stream(
  dice : Dice,
) -> ReadOnlyArray[@workflow_ledger.StoredLedgerEvent] {
  let events : Array[@workflow_ledger.StoredLedgerEvent] = []
  let mut state = @workflow_ledger.WorkflowLedgerState::initial()
  let mut seq = 0L
  let project = gen_project_id(dice)
  let discovery_id = gen_discovery_id(dice)
  let uri = gen_intent_uri(dice)
  let t0 = gen_millis(dice, 0)
  let disc_evs = match
    @workflow_ledger.decide(
      state,
      RecordDiscovery(
        fact_id=gen_fact_id(dice, "disc"),
        project~,
        discovery_id~,
        title=gen_title(dice),
        producer=gen_producer(dice),
        source_ref=gen_source_ref(dice),
        rationale=gen_rationale(dice),
        recorded_at=t0,
      ),
    ) {
    Ok(evs) => evs
    Err(_) => panic()
  }
  for ev in disc_evs {
    seq += 1L
    let stored = @workflow_ledger.StoredLedgerEvent(
      sequence=seq,
      recorded_at=t0,
      event=ev,
    ) catch {
      _ => panic()
    }
    events.push(stored)
    state = state.apply_checked(stored) catch { _ => panic() }
  }
  let steps = dice.roll(6)
  for step in 1..<=steps {
    let ts = gen_millis(dice, step)
    let action = dice.roll(10)
    if action < 6 {
      let status : @workflow_ledger.RevisionStatus = if dice.roll(2) == 0 {
        Draft
      } else {
        Ready
      }
      let rev_uri : @intent.PortableIntentUri? = if dice.roll(3) == 0 {
        None
      } else {
        Some(uri)
      }
      let rev_evs = match
        @workflow_ledger.decide(
          state,
          RecordRevision(
            fact_id=gen_fact_id(dice, "rev"),
            intent_uri=rev_uri,
            source_ref=gen_source_ref(dice),
            source_digest=gen_source_digest(dice),
            status~,
            producer=gen_producer(dice),
            rationale=gen_rationale(dice),
            recorded_at=ts,
          ),
        ) {
        Ok(evs) => evs
        Err(_) => continue
      }
      for ev in rev_evs {
        seq += 1L
        let stored = @workflow_ledger.StoredLedgerEvent(
          sequence=seq,
          recorded_at=ts,
          event=ev,
        ) catch {
          _ => panic()
        }
        events.push(stored)
        state = state.apply_checked(stored) catch { _ => panic() }
      }
    } else if action < 8 {
      if state.current_revision() is Some(cur) &&
        cur.status() is Ready &&
        cur.handoff() is None {
        let live = gen_live_digests_matching(dice, cur.source_digest())
        let ho_uri = cur.intent_uri().unwrap_or(uri)
        let ho_evs = match
          @workflow_ledger.decide(
            state,
            RecordIntentHandoff(
              workspace=None,
              fact_id=gen_fact_id(dice, "ho"),
              revision=cur.revision(),
              intent_uri=ho_uri,
              expected_source_digest=Some(cur.source_digest()),
              live_digests=live,
              current_status=Ready,
              workflow=gen_wf_name(dice),
              workflow_digest=gen_wf_digest(dice),
              gate_check=Satisfied(
                gate=@workflow_ledger.GateName::ready(),
                evidence_refs=gen_evidence_refs(dice),
              ),
              producer=gen_producer(dice),
              rationale=gen_rationale(dice),
              recorded_at=ts,
            ),
          ) {
          Ok(evs) => evs
          Err(_) => continue
        }
        for ev in ho_evs {
          seq += 1L
          let stored = @workflow_ledger.StoredLedgerEvent(
            sequence=seq,
            recorded_at=ts,
            event=ev,
          ) catch {
            _ => panic()
          }
          events.push(stored)
          state = state.apply_checked(stored) catch { _ => panic() }
        }
      }
    } else if action == 8 {
      let defer_evs = match
        @workflow_ledger.decide(
          state,
          DeferDiscovery(
            fact_id=gen_fact_id(dice, "defer"),
            producer=gen_producer(dice),
            rationale=gen_rationale(dice),
            recorded_at=ts,
          ),
        ) {
        Ok(evs) => evs
        Err(_) => continue
      }
      for ev in defer_evs {
        seq += 1L
        let stored = @workflow_ledger.StoredLedgerEvent(
          sequence=seq,
          recorded_at=ts,
          event=ev,
        ) catch {
          _ => panic()
        }
        events.push(stored)
        state = state.apply_checked(stored) catch { _ => panic() }
      }
    } else {
      let withdraw_evs = match
        @workflow_ledger.decide(
          state,
          WithdrawDiscovery(
            fact_id=gen_fact_id(dice, "withdraw"),
            producer=gen_producer(dice),
            rationale=gen_rationale(dice),
            recorded_at=ts,
          ),
        ) {
        Ok(evs) => evs
        Err(_) => continue
      }
      for ev in withdraw_evs {
        seq += 1L
        let stored = @workflow_ledger.StoredLedgerEvent(
          sequence=seq,
          recorded_at=ts,
          event=ev,
        ) catch {
          _ => panic()
        }
        events.push(stored)
        state = state.apply_checked(stored) catch { _ => panic() }
      }
      break
    }
  }
  ReadOnlyArray::from_array(events)
}

///|
test "law: discovery stream-key codec is bijective, lowercase ASCII, and case-safe" {
  @expect.for_all(
    (seeds : Seeds) => {
      let d1 = Dice(seeds.a ^ 0x1357)
      let d2 = Dice(seeds.b ^ 0x2468)
      let id1 = gen_discovery_id(d1)
      let id2 = gen_discovery_id(d2)
      let key1 = @workflow_ledger.encode_discovery_key(id1)
      let key2 = @workflow_ledger.encode_discovery_key(id2)
      let stream1 = @workflow_ledger.discovery_stream_name(id1)
      let stream2 = @workflow_ledger.discovery_stream_name(id2)
      let all_lower_ascii = stream1
        .iter()
        .all(c => {
          (c >= 'a' && c <= 'z') ||
          (c >= '0' && c <= '9') ||
          c == '-' ||
          c == '_'
        })
      @expect.expect_all(s => {
        s
        .expect(
          @workflow_ledger.decode_discovery_key(key1),
          label="decode_discovery_key",
        )
        .to_equal(Some(id1))
        s
        .expect(
          @workflow_ledger.decode_discovery_stream_name(stream1),
          label="decode_discovery_stream_name",
        )
        .to_equal(Some(id1))
        s.expect(stream1.has_prefix("d_"), label="d_ prefix").to_be_true()
        s.expect(all_lower_ascii, label="lowercase ascii").to_be_true()
        s
        .expect(stream1.length() <= 130, label="bounded stream length")
        .to_be_true()
        if id1 != id2 {
          s
          .expect(key1.to_lower() == key2.to_lower(), label="case-safe key")
          .to_equal(false)
          s
          .expect(
            stream1.to_lower() == stream2.to_lower(),
            label="case-safe stream",
          )
          .to_equal(false)
        }
      })
    },
    count=300,
    max_size=20,
    max_shrinks=100,
    seed=7101,
  )
}

///|
test "law: workflow ledger event schema v1 codec round-trips and forbids kind/type tags" {
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ seeds.b ^ seeds.c)
      let ts = gen_millis(dice, dice.roll(20))
      let event : @workflow_ledger.WorkflowLedgerEvent = match dice.roll(5) {
        0 =>
          DiscoveryRecorded(
            fact_id=gen_fact_id(dice, "disc"),
            project=gen_project_id(dice),
            discovery_id=gen_discovery_id(dice),
            title=gen_title(dice),
            producer=gen_producer(dice),
            source_ref=gen_source_ref(dice),
            rationale=gen_rationale(dice),
            recorded_at=ts,
          )
        1 => {
          let rev_num = dice.roll(500) + 1
          let revision = @workflow_ledger.RevisionNumber(rev_num) catch {
            _ => panic()
          }
          let supersedes : @workflow_ledger.RevisionNumber? = if rev_num > 1 {
            Some(
              @workflow_ledger.RevisionNumber(rev_num - 1) catch {
                _ => panic()
              },
            )
          } else {
            None
          }
          RevisionRecorded(
            fact_id=gen_fact_id(dice, "rev"),
            revision~,
            supersedes~,
            intent_uri=if dice.roll(2) == 0 {
              None
            } else {
              Some(gen_intent_uri(dice))
            },
            source_ref=gen_source_ref(dice),
            source_digest=gen_source_digest(dice),
            status=if dice.roll(2) == 0 { Draft } else { Ready },
            producer=gen_producer(dice),
            rationale=gen_rationale(dice),
            recorded_at=ts,
          )
        }
        2 =>
          DiscoveryDeferred(
            fact_id=gen_fact_id(dice, "defer"),
            producer=gen_producer(dice),
            rationale=gen_rationale(dice),
            recorded_at=ts,
          )
        3 =>
          DiscoveryWithdrawn(
            fact_id=gen_fact_id(dice, "withdraw"),
            producer=gen_producer(dice),
            rationale=gen_rationale(dice),
            recorded_at=ts,
          )
        _ =>
          IntentHandoffRecorded(
            workspace=None,
            fact_id=gen_fact_id(dice, "ho"),
            revision=@workflow_ledger.RevisionNumber(dice.roll(500) + 1) catch {
              _ => panic()
            },
            intent_uri=gen_intent_uri(dice),
            source_digest=gen_source_digest(dice),
            workflow=gen_wf_name(dice),
            workflow_digest=gen_wf_digest(dice),
            gate=@workflow_ledger.GateName::ready(),
            evidence_refs=gen_evidence_refs(dice),
            producer=gen_producer(dice),
            rationale=gen_rationale(dice),
            recorded_at=ts,
          )
      }
      let encoded = @workflow_ledger.encode_event_json(event)
      let decoded = @workflow_ledger.decode_event_json(encoded)
      let future_ver = dice.roll(100) +
        @workflow_ledger.workflow_ledger_marker_schema_version +
        1
      let future_res : Result[
        @workflow_ledger.WorkflowLedgerEvent,
        @workflow_ledger.LedgerCodecError,
      ] = Ok(
        @workflow_ledger.decode_event_json(
          Json::object({
            "schema_version": @json.to_json(future_ver),
            "event": Json::object({}),
          }),
        ),
      ) catch {
        err => Err(err)
      }
      @expect.expect_all(s => {
        s.expect(decoded, label="codec round-trip").to_equal(event)
        s
        .expect(has_forbidden_discriminator(encoded), label="no kind/type tags")
        .to_equal(false)
        s
        .expect(
          future_res is Err(UnsupportedSchemaVersion(found~, ..)) &&
          found == future_ver,
          label="reject future schema_version",
        )
        .to_be_true()
      })
    },
    count=300,
    max_size=20,
    max_shrinks=100,
    seed=7102,
  )
}

///|
test "law: fold_checked composes across arbitrary splits and wire projections round-trip cleanly" {
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ (seeds.b << 1) ^ seeds.c)
      let stream = gen_valid_stream(dice)
      let split = dice.roll(stream.length() + 1)
      let full = @workflow_ledger.WorkflowLedgerState::fold_checked(stream[:])
      let mut incremental = @workflow_ledger.WorkflowLedgerState::fold_checked(
        stream[:split],
      )
      for i in split..<stream.length() {
        incremental = incremental.apply_checked(stream[i])
      }
      let verified_at = gen_millis(dice, 99)
      let detail = match
        @workflow_ledger.state_to_wire_detail(full, verified_at~) {
        Some(d) => d
        None => fail("non-empty valid stream must project to wire detail")
      }
      let summary = match
        @workflow_ledger.state_to_wire_summary(full, verified_at~) {
        Some(sm) => sm
        None => fail("non-empty valid stream must project to wire summary")
      }
      let detail_json = detail.to_json()
      let summary_json = summary.to_json()
      let decoded_detail : @app.WireLedgerDiscoveryDetail = @json.from_json(
        detail_json,
      )
      let decoded_summary : @app.WireLedgerDiscoverySummary = @json.from_json(
        summary_json,
      )
      @expect.expect_all(s => {
        s.expect(incremental, label="fold composition").to_equal(full)
        s
        .expect(full.last_sequence(), label="last_sequence")
        .to_equal(stream.length().to_int64())
        s
        .expect(decoded_detail, label="wire detail round-trip")
        .to_equal(detail)
        s
        .expect(decoded_summary, label="wire summary round-trip")
        .to_equal(summary)
        s
        .expect(
          has_forbidden_discriminator(detail_json),
          label="detail no kind/type",
        )
        .to_equal(false)
        s
        .expect(
          has_forbidden_discriminator(summary_json),
          label="summary no kind/type",
        )
        .to_equal(false)
      })
    },
    count=250,
    max_size=20,
    max_shrinks=100,
    seed=7103,
  )
}

///|
test "law: immutable transitions preserve historical handoffs and refuse stale digests, identity mismatches, and failed gates" {
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ seeds.b ^ (seeds.c << 2))
      let project = gen_project_id(dice)
      let discovery_id = gen_discovery_id(dice)
      let uri = gen_intent_uri(dice)
      let other_uri = @intent.PortableIntentUri(
        "mc-intent:urn:mc:product:other/conflict-id?path=kb%2Fother%2Fintent.md",
      ) catch {
        _ => panic()
      }
      let t0 = gen_millis(dice, 0)
      let mut state = @workflow_ledger.WorkflowLedgerState::initial()
      let mut seq = 0L
      let apply_evs = (
        cur : @workflow_ledger.WorkflowLedgerState,
        evs : ReadOnlyArray[@workflow_ledger.WorkflowLedgerEvent],
        ts : @app.UnixMillis,
      ) => {
        let mut next = cur
        for ev in evs {
          seq += 1L
          let stored = @workflow_ledger.StoredLedgerEvent(
            sequence=seq,
            recorded_at=ts,
            event=ev,
          ) catch {
            _ => panic()
          }
          next = next.apply_checked(stored) catch { _ => panic() }
        }
        next
      }
      let d_evs = match
        @workflow_ledger.decide(
          state,
          RecordDiscovery(
            fact_id=gen_fact_id(dice, "d"),
            project~,
            discovery_id~,
            title=gen_title(dice),
            producer=gen_producer(dice),
            source_ref=gen_source_ref(dice),
            rationale=gen_rationale(dice),
            recorded_at=t0,
          ),
        ) {
        Ok(evs) => evs
        Err(_) => panic()
      }
      state = apply_evs(state, d_evs, t0)

      // Record N >= 1 revisions, ending with a Ready revision using either sha256 or fnv1a64
      let rev_count = dice.roll(4) + 1
      for i in 1..<=rev_count {
        let is_last = i == rev_count
        let digest = gen_source_digest(dice)
        let r_evs = match
          @workflow_ledger.decide(
            state,
            RecordRevision(
              fact_id=gen_fact_id(dice, "r"),
              intent_uri=Some(uri),
              source_ref=gen_source_ref(dice),
              source_digest=digest,
              status=if is_last { Ready } else { Draft },
              producer=gen_producer(dice),
              rationale=gen_rationale(dice),
              recorded_at=gen_millis(dice, i),
            ),
          ) {
          Ok(evs) => evs
          Err(_) => panic()
        }
        state = apply_evs(state, r_evs, gen_millis(dice, i))
      }
      let current = match state.current_revision() {
        Some(r) => r
        None => panic()
      }
      let matching_live = gen_live_digests_matching(
        dice,
        current.source_digest(),
      )
      let stale_live = gen_distinct_live_digests(dice, current.source_digest())
      let ts_ho = gen_millis(dice, rev_count + 1)

      // Refusals: stale digest, wrong intent identity, failed gate
      let stale_res = @workflow_ledger.decide(
        state,
        RecordIntentHandoff(
          workspace=None,
          fact_id=gen_fact_id(dice, "ho-stale"),
          revision=current.revision(),
          intent_uri=uri,
          expected_source_digest=Some(current.source_digest()),
          live_digests=stale_live,
          current_status=Ready,
          workflow=gen_wf_name(dice),
          workflow_digest=gen_wf_digest(dice),
          gate_check=Satisfied(
            gate=@workflow_ledger.GateName::ready(),
            evidence_refs=gen_evidence_refs(dice),
          ),
          producer=gen_producer(dice),
          rationale=gen_rationale(dice),
          recorded_at=ts_ho,
        ),
      )
      let mismatch_res = @workflow_ledger.decide(
        state,
        RecordIntentHandoff(
          workspace=None,
          fact_id=gen_fact_id(dice, "ho-uri"),
          revision=current.revision(),
          intent_uri=other_uri,
          expected_source_digest=Some(current.source_digest()),
          live_digests=matching_live,
          current_status=Ready,
          workflow=gen_wf_name(dice),
          workflow_digest=gen_wf_digest(dice),
          gate_check=Satisfied(
            gate=@workflow_ledger.GateName::ready(),
            evidence_refs=gen_evidence_refs(dice),
          ),
          producer=gen_producer(dice),
          rationale=gen_rationale(dice),
          recorded_at=ts_ho,
        ),
      )
      let gate_res = @workflow_ledger.decide(
        state,
        RecordIntentHandoff(
          workspace=None,
          fact_id=gen_fact_id(dice, "ho-gate"),
          revision=current.revision(),
          intent_uri=uri,
          expected_source_digest=Some(current.source_digest()),
          live_digests=matching_live,
          current_status=Ready,
          workflow=gen_wf_name(dice),
          workflow_digest=gen_wf_digest(dice),
          gate_check=Unsatisfied(
            gate=@workflow_ledger.GateName::ready(),
            unmet_condition="missing review-verdict",
          ),
          producer=gen_producer(dice),
          rationale=gen_rationale(dice),
          recorded_at=ts_ho,
        ),
      )

      // Valid handoff for current revision succeeds regardless of sha256 vs fnv1a64
      let ho_evs = match
        @workflow_ledger.decide(
          state,
          RecordIntentHandoff(
            workspace=None,
            fact_id=gen_fact_id(dice, "ho-ok"),
            revision=current.revision(),
            intent_uri=uri,
            expected_source_digest=Some(current.source_digest()),
            live_digests=matching_live,
            current_status=Ready,
            workflow=gen_wf_name(dice),
            workflow_digest=gen_wf_digest(dice),
            gate_check=Satisfied(
              gate=@workflow_ledger.GateName::ready(),
              evidence_refs=gen_evidence_refs(dice),
            ),
            producer=gen_producer(dice),
            rationale=gen_rationale(dice),
            recorded_at=ts_ho,
          ),
        ) {
        Ok(evs) => evs
        Err(err) => fail("expected valid handoff to succeed: \{err.message()}")
      }
      let after_ho = apply_evs(state, ho_evs, ts_ho)
      let handoff_before_next = after_ho
        .find_revision(current.revision())
        .bind(r => r.handoff())

      // Appending a subsequent revision leaves the earlier handoff intact
      let next_rev_evs = match
        @workflow_ledger.decide(
          after_ho,
          RecordRevision(
            fact_id=gen_fact_id(dice, "r-next"),
            intent_uri=Some(uri),
            source_ref=gen_source_ref(dice),
            source_digest=gen_source_digest(dice),
            status=Draft,
            producer=gen_producer(dice),
            rationale=gen_rationale(dice),
            recorded_at=gen_millis(dice, rev_count + 2),
          ),
        ) {
        Ok(evs) => evs
        Err(err) => fail("expected next revision to succeed: \{err.message()}")
      }
      let after_next = apply_evs(
        after_ho,
        next_rev_evs,
        gen_millis(dice, rev_count + 2),
      )
      let handoff_after_next = after_next
        .find_revision(current.revision())
        .bind(r => r.handoff())
      let latest = after_next.current_revision()

      @expect.expect_all(s => {
        s
        .expect(stale_res is Err(StaleSourceDigest(..)), label="stale digest")
        .to_be_true()
        s
        .expect(
          mismatch_res is Err(IntentIdentityMismatch(..)),
          label="uri mismatch",
        )
        .to_be_true()
        s
        .expect(gate_res is Err(GateNotSatisfied(..)), label="failed gate")
        .to_be_true()
        s
        .expect(handoff_before_next is Some(_), label="handoff recorded")
        .to_be_true()
        s
        .expect(
          handoff_after_next,
          label="earlier handoff intact after new revision",
        )
        .to_equal(handoff_before_next)
        s
        .expect(latest.map(r => r.supersedes()), label="supersedes chain")
        .to_equal(Some(Some(current.revision())))
        s
        .expect(
          latest.bind(r => r.handoff()) is None,
          label="new revision has no handoff",
        )
        .to_be_true()
      })
    },
    count=250,
    max_size=20,
    max_shrinks=100,
    seed=7104,
  )
}
