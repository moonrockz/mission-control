///|
test "law: folding permuted or duplicated events preserves threads and the problem set" {
  @expect.for_all(
    (seed : (UInt32, UInt32)) => {
      let id = seed.0
      let resource = resource_id(id, 0)
      let root_id = comment_id(id, 0)
      let parent = comment_id(id, 2)
      let child = comment_id(id, 1)
      let lost = comment_id(id, 3)
      let quote = @text.select(@text.document_text("A🚀B"), range(1, 2))
      let root = comment_event(id, 0, OnRange(source=resource, selectors=quote))
      let first_reply = comment_event(id, 1, OnComment(root_id), comment=parent)
      let nested_reply = comment_event(id, 2, OnComment(parent), comment=child)
      let reopened = @resource.CommentEvent::ThreadStateSet(
        envelope(id, 3),
        thread=root_id,
        state=Open,
      )
      let resolved = @resource.CommentEvent::ThreadStateSet(
        envelope(id, 4),
        thread=root_id,
        state=Resolved,
      )
      let missing_target : @resource.CommentTarget = OnComment(
        comment_id(id, 99),
      )
      let missing = comment_event(id, 5, missing_target, comment=lost)
      let conflict_a = comment_event(
        id,
        5,
        missing_target,
        comment=lost,
        body="Y",
      )
      let conflict_b = comment_event(
        id,
        5,
        missing_target,
        comment=lost,
        body="Z",
      )
      let duplicate = comment_event(
        id,
        6,
        OnResource(resource),
        comment=root_id,
      )
      let invalid_state = @resource.CommentEvent::ThreadStateSet(
        envelope(id, 7),
        thread=parent,
        state=Open,
      )
      let events = [
        root, first_reply, nested_reply, resolved, reopened, missing, conflict_a,
        conflict_b, duplicate, invalid_state,
      ]
      let folded = @resource.fold_threads(events)
      let permuted = permute(events, seed.1)
      let with_duplicates = permute(
        events + permuted + [missing, duplicate, invalid_state],
        seed.1 ^ 0xABCDU,
      )
      let problems : Array[@resource.Problem] = [
        ConflictingEvent(event=missing.event_id()),
        ReplyWithoutThread(comment=lost),
        DuplicateComment(comment=root_id, event=duplicate.event_id()),
        StateOfNonRoot(event=invalid_state.event_id(), thread=parent),
      ]
      problems.sort()
      @expect.expect_all(s => {
        s.expect(@resource.fold_threads(permuted)).to_equal(folded)
        s.expect(@resource.fold_threads(with_duplicates)).to_equal(folded)
        s
        .expect(folded.problems())
        .to_equal(ReadOnlyArray::from_array(problems))
        s.expect(folded.threads().length()).to_equal(1)
      })
      let thread = folded.threads()[0]
      @expect.expect_all(s => {
        s.expect(thread.id()).to_equal(root_id)
        s.expect(thread.resource()).to_equal(resource)
        s.expect(thread.range()).to_equal(Some(quote))
        s.expect(thread.state()).to_equal(Resolved)
        s
        .expect(
          thread.replies().iter().map(reply => reply.comment().id()).collect(),
        )
        .to_equal([child, parent])
      })
    },
    seed=0xa226_000bUL,
    count=56U,
    max_size=64U,
  )
}

///|
fn store_log(
  store : @resource.StoreId,
  events : ArrayView[@resource.CommentEvent],
) -> @resource.MergedLog {
  @resource.MergedLog::of_store(store, @resource.LogRead(events~))
}

///|
test "law: merging logs is associative, commutative, idempotent, and has an empty identity" {
  @expect.for_all(
    (seed : (UInt32, UInt32, UInt32)) => {
      let resource = resource_id(seed.0, 0)
      let logs = Array::makei(3, i => {
        let store = store_id("store-\{seed.0}-\{i}")
        let events = Array::makei(pick(seed.1 >> (i * 3), 6), j => {
          let index = pick(seed.2 >> (i * 5 + j * 3), 8)
          let variant = pick(seed.1 >> (j + i * 4), 3)
          comment_event(
            seed.0,
            index,
            OnResource(resource),
            body="Version \{variant}",
          )
        })
        store_log(store, events)
      })
      let a = logs[0]
      let b = logs[1]
      let c = logs[2]
      let empty = @resource.MergedLog::empty()
      let merged = @resource.merge_logs(logs)
      let with_failure = merged.merge(
        @resource.MergedLog::of_failed_store(store_id("offline"), "Unavailable"),
      )
      @expect.expect_all(s => {
        s.expect(a.merge(b).merge(c)).to_equal(a.merge(b.merge(c)))
        s.expect(a.merge(b)).to_equal(b.merge(a))
        s.expect(@resource.merge_logs(permute(logs, seed.2))).to_equal(merged)
        s.expect(@resource.merge_logs([])).to_equal(empty)
        s.expect(merged.merge(merged)).to_equal(merged)
        s.expect(merged.merge(empty)).to_equal(merged)
        s.expect(empty.merge(merged)).to_equal(merged)
        s.expect(with_failure.events()).to_equal(merged.events())
        s
        .expect(
          with_failure
          .problems()
          .contains(
            StoreFailed(store=store_id("offline"), message="Unavailable"),
          ),
        )
        .to_equal(true)
      })
    },
    seed=0xa226_000cUL,
    count=64U,
    max_size=64U,
  )
}

///|
test "law: merge chooses canonical events, breaks equal ties by store ID, and keys conflicts by event ID" {
  @expect.for_all(
    (seed : (UInt32, UInt32)) => {
      let resource = resource_id(seed.0, 0)
      let alpha = store_id("alpha-workspace-\{seed.0}")
      let beta = store_id("beta-local-\{seed.0}")
      let gamma = store_id("gamma-\{seed.0}")
      let equal_event = comment_event(seed.0, 0, OnResource(resource))
      let winners = Array::makei(pick(seed.1, 4) + 2, i => {
        comment_event(
          seed.0,
          i + 1,
          OnResource(resource),
          body="A longer comment \{seed.1}",
        )
      })
      let losers = winners.mapi((i, _) => {
        comment_event(seed.0, i + 1, OnResource(resource), body="Z \{seed.1}")
      })
      let other_losers = winners.mapi((i, _) => {
        comment_event(seed.0, i + 1, OnResource(resource), body="Y \{seed.1}")
      })
      let delta = store_id("delta-\{seed.0}")
      let logs = [
        store_log(alpha, [equal_event, ..losers]),
        store_log(beta, winners),
        store_log(gamma, [equal_event, ..winners]),
        store_log(delta, other_losers),
      ]
      let result = @resource.merge_logs(permute(logs, seed.1))
      let expected_problems : ReadOnlyArray[@resource.Problem] = ReadOnlyArray::from_array(
        winners.map(event => ConflictingEvent(event=event.event_id())),
      )
      let expected_events = [
        (equal_event, alpha),
        ..winners.map(event => (event, beta)),
      ]
      @expect.expect_all(s => {
        s
        .expect(
          result
          .events()
          .iter()
          .map(stored => (stored.event(), stored.store()))
          .collect(),
        )
        .to_equal(expected_events)
        s.expect(result.problems()).to_equal(expected_problems)
      })
    },
    seed=0xa226_000dUL,
    count=56U,
    max_size=64U,
  )
}
