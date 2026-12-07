// Tests of the in-memory stores.

///|
fn ana() -> @resource.CommentEvent {
  @resource.read_comment_log(
    "{\"CommentAdded\":{\"event\":\"urn:mc:event:01jf2m00000000000000000001\",\"v\":1,\"at\":\"2026-12-06T14:03:11.250Z\",\"by\":\"human:ana@example.org\",\"comment\":{\"type\":\"Annotation\",\"id\":\"urn:mc:comment:01jf2m00000000000000000003\",\"motivation\":\"commenting\",\"target\":\"urn:mc:res:01jf2k00000000000000000001\",\"body\":{\"type\":\"TextualBody\",\"format\":\"text/markdown\",\"value\":\"Is this floor too strict?\"}}}}\n",
  ).events()[0]
}

///|
fn bound() -> @resource.ResourceBound {
  @resource.read_binding_log(
    "{\"ResourceBound\":{\"event\":\"urn:mc:event:01jf2p00000000000000000001\",\"v\":1,\"at\":\"2026-12-06T14:03:11.250Z\",\"by\":\"human:ana@example.org\",\"resource\":\"urn:mc:res:01jf2k00000000000000000001\",\"location\":{\"InWorkspace\":{\"path\":\"openspec/changes/add-thing/proposal.md\"}},\"fingerprint\":\"fnv1a64:9f3c0a17b2d44e01\"}}\n",
  ).events()[0]
}

///|
test "the in-memory comment store reads an event appended two times as one" {
  let store = @store.MemoryCommentStore(@resource.StoreId::workspace())
  store.append_now([ana()])
  store.append_now([ana()])
  let read = store.read_now()
  @expect.expect_all(s => {
    s.expect(read.events()).to_equal([ana()])
    s.expect(read.problems()).to_equal([])
  })
}

///|
test "a read-only in-memory comment store refuses an append" {
  let store = @store.MemoryCommentStore(
    @resource.StoreId("archive"),
    writable=false,
  )
  @expect.expect(
    try {
      store.append_now([ana()])
      false
    } catch {
      ReadOnly(..) => true
      _ => false
    },
  ).to_equal(true)
}

///|
test "the in-memory binding log reads what it appended" {
  let log = @store.MemoryBindingLog()
  log.append_now([bound()])
  @expect.expect(log.read_now().events()).to_equal([bound()])
}

///|
async test "the async functions of the stores agree with the others" {
  let store = @store.MemoryCommentStore(@resource.StoreId::workspace())
  let as_store : &@store.CommentStore = store
  as_store.append([ana()])
  let log = @store.MemoryBindingLog()
  let as_log : &@store.BindingLog = log
  as_log.append([bound()])
  let store_events = as_store.read().events()
  let log_events = as_log.read().events()
  @expect.expect_all(s => {
    s.expect(store_events).to_equal([ana()])
    s.expect(as_store.id()).to_equal(@resource.StoreId::workspace())
    s.expect(as_store.writable()).to_equal(true)
    s.expect(log_events).to_equal([bound()])
  })
}

///|
/// A store of another package: it must be able to raise each StoreError.
struct FailingStore {}

///|
impl @store.CommentStore for FailingStore with fn id(_) {
  @resource.StoreId::workspace()
}

///|
impl @store.CommentStore for FailingStore with fn writable(_) {
  false
}

///|
impl @store.CommentStore for FailingStore with fn read(_) {
  raise @store.StoreError::StoreFailed(message="the disk is gone")
}

///|
impl @store.CommentStore for FailingStore with fn append(self, _) {
  raise @store.StoreError::ReadOnly(store=@store.CommentStore::id(self))
}

///|
async test "a store of another package raises the errors of a store" {
  let store : &@store.CommentStore = FailingStore::{ }
  let read_error = try {
    store.read() |> ignore
    None
  } catch {
    error => Some(error)
  }
  let append_error = try {
    store.append([ana()])
    None
  } catch {
    error => Some(error)
  }
  @expect.expect_all(s => {
    s
    .expect(read_error)
    .to_equal(Some(@store.StoreError::StoreFailed(message="the disk is gone")))
    s
    .expect(append_error)
    .to_equal(
      Some(@store.StoreError::ReadOnly(store=@resource.StoreId::workspace())),
    )
  })
}
