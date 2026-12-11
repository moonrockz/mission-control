///|
test "a process ID file with a line end gives the ID" {
  assert_eq(@testkit.ProcessId("4711\n").to_string(), "4711")
}

///|
test "a text that is not a positive number is not a process ID" {
  for text in ["", "abc", "0", "-3"] {
    let parsed = try @testkit.ProcessId(text) catch {
      _ => None
    } noraise {
      id => Some(id.to_string())
    }
    assert_eq(parsed, None, msg="\{text}")
  }
}
