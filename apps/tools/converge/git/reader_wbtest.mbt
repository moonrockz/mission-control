///|
test "output that is not UTF-8 names the Git call" {
  let args = ["log", "--numstat"]
  let error = try {
    ignore(output_text(args, b"ok\xff\n"))
    None
  } catch {
    error => Some(error)
  }
  guard error is Some(UnreadableOutput(text)) else {
    fail(
      "no UnreadableOutput: \{error.map(e => e.message()).unwrap_or("none")}",
    )
  }
  assert_eq(text, "git log --numstat: the output is not UTF-8")
  assert_eq(output_text(args, b"ok\n"), "ok\n")
}
