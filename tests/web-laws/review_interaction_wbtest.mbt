///|
test "law: closing a preview and starting another invalidates all late replies" {
  @expect.for_all(
    (events : ReadOnlyArray[Bool]) => {
      let mut current = @state.Interaction::begin(0).stop()
      let mut generation = 0
      for ready in events {
        generation += 1
        let stale = generation - 1
        let checking = @state.Interaction::begin(generation)
        let starting = checking.permitted(generation)
        let reply : Result[Unit, String] = if ready {
          Ok(())
        } else {
          Err("Unavailable")
        }
        let closed = current.stop()
        assert_true(closed.permitted(stale).host_reply(stale, reply) is Static)
        assert_true(checking.permitted(stale) is Checking(_))
        assert_true(starting.host_reply(stale, reply) is Starting(_))
        current = starting.host_reply(generation, reply)
        if ready {
          assert_true(current is Interactive(_))
        } else {
          assert_true(current is Failed(_))
        }
        assert_true(
          current
          .host_reply(generation, Err("Permission lost"))
          .host_reply(generation, Ok(()))
          is Failed(_),
        )
      }
      if events.is_empty() {
        assert_true(current is Static)
      }
    },
    count=200,
    max_size=28,
    max_shrinks=50,
    seed=1843,
  )
}
