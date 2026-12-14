///|
test "the tree keeps lines and plain scalars" {
  let tree = parse_tree(
    "pack: p\nrules:\n  - name: a\n    severity: \"error\"\n",
  )
  guard tree is Some(Mapping(entries, 1)) else { fail("no mapping") }
  assert_eq(entries.map(e => (e.0, e.1)), [("pack", 1), ("rules", 2)])
  guard entries[1].2 is Seq([Mapping(rule, 3)], _) else { fail("no rule") }
  guard rule[1] is ("severity", 4, Scalar("error", false, 4)) else {
    fail("quoted scalar")
  }
  guard rule[0] is ("name", 3, Scalar("a", true, 3)) else { fail("plain") }
  assert_true(parse_tree("") is None)
  let refused = try parse_tree("a: &x 1\nb: *x\n") catch {
    _ => true
  } noraise {
    _ => false
  }
  assert_true(refused)
}
