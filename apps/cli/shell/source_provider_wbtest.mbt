///|
priv suberror ProviderFixtureError {
  ReaderClosed
}

///|
async test "a provider cleanup error cannot replace an expired deadline" {
  let mut cleaned = false
  let reply = provider_reply_within(20, () => {
    @async.with_task_group(_ => {
      if @async.handle_cancellation(() => @async.sleep(15000)) is None {
        cleaned = true
        raise ReaderClosed
      }
      b"late"
    })
  })
  @expect.expect_all(e => {
    e.expect(cleaned).to_be_true()
    e.expect(reply).to_equal(None)
  })
}

///|
async test "provider replies and failures before the deadline retain their meaning" {
  let reply = provider_reply_within(3000, () => b"reply")
  let failed = try {
    ignore(provider_reply_within(3000, () => raise ReaderClosed))
    false
  } catch {
    ReaderClosed => true
    err => raise err
  }
  @expect.expect_all(e => {
    e.expect(reply).to_equal(Some(b"reply"))
    e.expect(failed).to_be_true()
  })
}
