///|
test "EventSink builds lossless CST with forward_parent left-wrapping" {
  let src = "a + b * c"
  let lexed = lex(src)
  let toks = lexed.tokens()
  let sink = CstBuilder()
  let _ = sink.start_node(Query)
  let cp_add = sink.checkpoint()
  let _ = sink.start_node(Var)
  sink.token(toks[0]) // a
  sink.finish_node()
  sink.token(toks[1]) // ' '
  sink.start_node_at(cp_add, BinaryExpr)
  sink.token(toks[2]) // +
  sink.token(toks[3]) // ' '
  let cp_mul = sink.checkpoint()
  let _ = sink.start_node(Var)
  sink.token(toks[4]) // b
  sink.finish_node()
  sink.token(toks[5]) // ' '
  sink.start_node_at(cp_mul, BinaryExpr)
  sink.token(toks[6]) // *
  sink.token(toks[7]) // ' '
  let _ = sink.start_node(Var)
  sink.token(toks[8]) // c
  sink.finish_node()
  sink.finish_node() // BinaryExpr(*)
  sink.finish_node() // BinaryExpr(+)
  sink.token(toks[9]) // Eof
  sink.finish_node() // Query

  let root = sink.build(SourceSpan::empty_at_start())
  assert_eq(root.kind(), Query)
  assert_eq(root.to_source(), src)
  assert_eq(root.child_nodes().length(), 1)
  let add_node = root.child_nodes()[0]
  assert_eq(add_node.kind(), BinaryExpr)
  assert_eq(add_node.to_source(), "a + b * c")
  let add_children = add_node.child_nodes()
  assert_eq(add_children.length(), 2)
  assert_eq(add_children[0].to_source(), "a")
  assert_eq(add_children[1].kind(), BinaryExpr)
  assert_eq(add_children[1].to_source(), "b * c")
}

///|
test "SyntaxCursor navigates parent, children, siblings and keeps saved cursors fixed" {
  let src = "a + b"
  let toks = lex(src).tokens()
  let sink = CstBuilder()
  let _ = sink.start_node(Query)
  let _ = sink.start_node(BinaryExpr)
  let _ = sink.start_node(Var)
  sink.token(toks[0]) // a
  sink.finish_node()
  sink.token(toks[1]) // ' '
  sink.token(toks[2]) // +
  sink.token(toks[3]) // ' '
  let _ = sink.start_node(Var)
  sink.token(toks[4]) // b
  sink.finish_node()
  sink.finish_node()
  sink.token(toks[5]) // Eof
  sink.finish_node()

  let root_node = sink.build(SourceSpan::empty_at_start())
  let root_cur = SyntaxCursor::root(root_node)
  assert_eq(root_cur.depth(), 0)
  assert_true(root_cur.parent() is None)
  assert_true(root_cur.next_sibling() is None)
  assert_true(root_cur.prev_sibling() is None)

  guard root_cur.first_child() is Some(bin_cur) else { fail("missing binary") }
  assert_eq(bin_cur.depth(), 1)
  assert_eq(bin_cur.node().kind(), BinaryExpr)
  assert_eq(bin_cur.ancestors().length(), 1)
  assert_eq(bin_cur.ancestors()[0].kind(), Query)

  guard bin_cur.first_child() is Some(lhs_cur) else { fail("missing lhs") }
  assert_eq(lhs_cur.depth(), 2)
  assert_eq(lhs_cur.node().to_source(), "a")
  assert_true(lhs_cur.prev_sibling() is None)

  guard lhs_cur.next_sibling() is Some(rhs_cur) else { fail("missing rhs") }
  assert_eq(rhs_cur.node().to_source(), "b")
  assert_true(rhs_cur.next_sibling() is None)

  // Saved cursors remain untouched
  assert_eq(lhs_cur.node().to_source(), "a")
  assert_eq(bin_cur.node().kind(), BinaryExpr)

  // Round-trip back via prev_sibling and parent
  guard rhs_cur.prev_sibling() is Some(back_lhs) else {
    fail("missing prev_sibling")
  }
  assert_eq(back_lhs.node(), lhs_cur.node())
  assert_eq(back_lhs.span(), lhs_cur.span())

  guard back_lhs.parent() is Some(back_bin) else { fail("missing parent") }
  assert_eq(back_bin.node(), bin_cur.node())
  guard back_bin.parent() is Some(back_root) else { fail("missing root") }
  assert_eq(back_root.node(), root_node)

  // last_child and child_at
  guard bin_cur.last_child() is Some(last_cur) else { fail("missing last") }
  assert_eq(last_cur.node().to_source(), "b")
  guard bin_cur.child_at(1) is Some(idx_cur) else { fail("missing child_at") }
  assert_eq(idx_cur.node().to_source(), "b")
  assert_true(bin_cur.child_at(2) is None)
}
