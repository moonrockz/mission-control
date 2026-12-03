///|
test "the server marks the page of a desktop window" {
  assert_eq(["desktop", "", "browser", "Desktop"].map(surface_of_mark), [
    @app.Surface::Desktop,
    Browser,
    Browser,
    Browser,
  ])
}

///|
test "the server names the instance in the page" {
  assert_eq(["nightly", "stable", "", "No name"].map(instance_of_mark), [
    @app.InstanceName("nightly"),
    @app.InstanceName("stable"),
    @app.InstanceName("stable"),
    @app.InstanceName("stable"),
  ])
}

///|
/// The states of the connection of a page whose server does not answer.
async fn first_states(key : String) -> Array[ConnectionState] {
  let connection = page_connection("http://127.0.0.1:1", key)
  let states = []
  @async.with_timeout_opt(50, () => {
    (connection.run)(state => states.push(state))
  })
  |> ignore
  states
}

///|
async test "a page with no valid key asks the user to open it again" {
  for key in ["", "not a key", "a".repeat(16385)] {
    assert_eq(first_states(key), [Restarted])
  }
}

///|
async test "a page with a key connects" {
  assert_eq(first_states("abc-_123")[0], Connecting)
}
