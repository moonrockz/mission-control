///|
test "a size is in kB or MB" {
  let cases = [
    (1L, "1 kB"),
    (999_000L, "999 kB"),
    (3_100_000L, "3 MB"),
    (198_500_000L, "199 MB"),
  ]
  for case in cases {
    assert_eq(size_text(case.0), case.1)
  }
}
