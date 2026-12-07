///|
test "law: MemoryCommentStore reads each appended event once and preserves earlier events" {
  @expect.for_all(
    (seed : (UInt32, UInt32)) => {
      let id = store_id("comments-\{seed.0}")
      let store = @store.MemoryCommentStore(id)
      let resource = resource_id(seed.0, 0)
      let root = comment_event(seed.0, 0, OnResource(resource))
      let expected = [
        root,
        ..Array::makei(pick(seed.1, 6) + 1, i => {
          comment_event(seed.0, i + 1, OnComment(comment_id(seed.0, 0)))
        }),
      ]
      let batch = ReadOnlyArray::from_array(permute(expected[1:], seed.1))
      let empty = store.read_now()
      store.append_now([root])
      let first = store.read_now()
      store.append_now(batch)
      let after = store.read_now()
      store.append_now(batch)
      store.append_now([root])
      let after_repeat = store.read_now()
      @expect.expect_all(s => {
        s.expect(empty.events()).to_equal([])
        s.expect(empty.problems()).to_equal([])
        s.expect(first.events()).to_equal([root])
        s.expect(first.problems()).to_equal([])
        s.expect(after.events()).to_equal(ReadOnlyArray::from_array(expected))
        s.expect(after.problems()).to_equal([])
        s.expect(after_repeat.events()).to_equal(after.events())
        s.expect(after_repeat.problems()).to_equal([])
      })
    },
    seed=0xa226_000eUL,
    count=48U,
    max_size=64U,
  )
}

///|
test "law: MemoryBindingLog reads each appended binding once and preserves earlier bindings" {
  @expect.for_all(
    (seed : (UInt32, UInt32)) => {
      let log = @store.MemoryBindingLog()
      let resource = resource_id(seed.0, 0)
      let expected = Array::makei(pick(seed.1, 6) + 2, i => {
        let path = workspace_path("docs/\{seed.0}/v\{i}.md")
        let excluded = workspace_path("archive/\{seed.0}/v\{i}.md")
        binding(seed.0, i, resource, path, fingerprint("Version \{i}"), excluded=[
          excluded,
        ])
      })
      let first_item = expected[0]
      let batch = ReadOnlyArray::from_array(permute(expected[1:], seed.1))
      let empty = log.read_now()
      log.append_now([first_item])
      let first = log.read_now()
      log.append_now(batch)
      let after = log.read_now()
      log.append_now(batch)
      log.append_now([first_item])
      let after_repeat = log.read_now()
      @expect.expect_all(s => {
        s.expect(empty.events()).to_equal([])
        s.expect(empty.problems()).to_equal([])
        s.expect(first.events()).to_equal([first_item])
        s.expect(first.problems()).to_equal([])
        s.expect(after.events()).to_equal(ReadOnlyArray::from_array(expected))
        s.expect(after.problems()).to_equal([])
        s.expect(after_repeat.events()).to_equal(after.events())
        s.expect(after_repeat.problems()).to_equal([])
      })
    },
    seed=0xa226_000fUL,
    count=48U,
    max_size=64U,
  )
}
