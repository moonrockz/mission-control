///|
/// Generator choices for valid Rego v1 modules. Shrinking shrinks the choices
/// and re-renders valid Rego v1 syntax.
#derive(Debug)
priv struct RegoModuleCase {
  pkg_style : UInt32
  with_metadata : Bool
  with_import : Bool
  rule_kinds : ReadOnlyArray[UInt32]
  newline_style : UInt32
}

///|
impl @quickcheck.Arbitrary for RegoModuleCase with fn arbitrary(size, state) {
  let (pkg_style, with_metadata, with_import, rule_kinds, newline_style) : (
    UInt32,
    Bool,
    Bool,
    ReadOnlyArray[UInt32],
    UInt32,
  ) = @quickcheck.Arbitrary::arbitrary(size, state)
  { pkg_style, with_metadata, with_import, rule_kinds, newline_style, }
}

///|
impl @shrink.Shrink for RegoModuleCase with fn shrink(self) {
  @shrink.Shrink::shrink(
    (
      self.pkg_style,
      self.with_metadata,
      self.with_import,
      self.rule_kinds,
      self.newline_style,
    ),
  ).map(parts => {
    let (pkg_style, with_metadata, with_import, rule_kinds, newline_style) = parts
    { pkg_style, with_metadata, with_import, rule_kinds, newline_style, }
  })
}

///|
fn RegoModuleCase::nl(self : RegoModuleCase) -> String {
  match self.newline_style % 3 {
    0 => "\n"
    1 => "\r\n"
    _ => "\r"
  }
}

///|
fn RegoModuleCase::source(self : RegoModuleCase) -> String {
  let nl = self.nl()
  let lines : Array[String] = []
  if self.with_metadata {
    lines.push("# METADATA")
    lines.push("# description: Generated policy")
  }
  let pkg = match self.pkg_style % 4 {
    0 => "package demo"
    1 => "package demo.if.contains"
    2 => "package demo.default.rules"
    _ => "package demo[\"sub-pkg\"].v1"
  }
  lines.push(pkg)
  if self.with_import {
    lines.push("import rego.v1")
    lines.push("import data.shared.lib as lib")
  }
  let count = if self.rule_kinds.length() > 6 {
    6
  } else {
    self.rule_kinds.length()
  }
  for i in 0..<count {
    let k = self.rule_kinds[i] % 7
    let name = "r_\{i}"
    if self.with_metadata && i == 0 {
      lines.push("# METADATA")
      lines.push("# title: Rule \{name}")
    }
    match k {
      0 => lines.push("default \{name} := false")
      1 => lines.push("\{name} := x if { x := 1 + 2 * 3 }")
      2 =>
        lines.push(
          "\{name} contains msg if { some v in input.items; msg := $\"item \\{v}: {v}\" }",
        )
      3 => lines.push("\{name}[k] := v if { some k, v in input.obj }")
      4 => lines.push("\{name}(a, b) := c if { c := a + b } else := 0")
      5 => lines.push("\{name}.sub := 42 if input.ok")
      _ =>
        lines.push(
          "\{name} if { every x in [1, 2] { x > 0 } with input.x as set() }",
        )
    }
  }
  lines.join(nl) + nl
}

///|
/// Generator choices for standalone queries (including arbitrary malformed forms).
#derive(Debug)
priv struct RegoQueryCase {
  exprs : ReadOnlyArray[UInt32]
  malformed : Bool
}

///|
impl @quickcheck.Arbitrary for RegoQueryCase with fn arbitrary(size, state) {
  let (exprs, malformed) : (ReadOnlyArray[UInt32], Bool) = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  { exprs, malformed, }
}

///|
impl @shrink.Shrink for RegoQueryCase with fn shrink(self) {
  @shrink.Shrink::shrink((self.exprs, self.malformed)).map(parts => {
    let (exprs, malformed) = parts
    { exprs, malformed, }
  })
}

///|
fn RegoQueryCase::source(self : RegoQueryCase) -> String {
  if self.malformed {
    match self.exprs.length() % 4 {
      0 => "x := 1 +"
      1 => "package illegal"
      2 => "a := \"unterminated"
      _ => "if := [1, 2"
    }
  } else {
    if self.exprs.is_empty() {
      return "x_0 := data.demo.p"
    }
    let parts : Array[String] = []
    let count = if self.exprs.length() > 5 { 5 } else { self.exprs.length() }
    for i in 0..<count {
      match self.exprs[i] % 5 {
        0 => parts.push("x_\{i} := data.demo.p")
        1 => parts.push("a_\{i} + b_\{i} * 2 == 4")
        2 => parts.push("[v | some v in input.xs]")
        3 => parts.push("not input.blocked with input.blocked as false")
        _ => parts.push("$\"v={x_\{i}}\"")
      }
    }
    parts.join("; ")
  }
}

///|
fn check_span_invariants(
  node : @syntax.SyntaxNode,
  prev_end : Ref[Int32],
) -> Unit raise {
  let parent_span = node.span()
  for child in node.children() {
    let cspan = child.span()
    assert_true(parent_span.contains(cspan))
    match child {
      @syntax.Token(tok) => {
        assert_eq(cspan.start_offset(), prev_end.val)
        assert_eq(cspan.len(), tok.text().length())
        prev_end.val = cspan.end_offset()
      }
      @syntax.Node(child_node) => check_span_invariants(child_node, prev_end)
    }
  }
}

///|
fn check_cursor_laws(cursor : @syntax.SyntaxCursor) -> Unit raise {
  let saved_node = cursor.node()
  let saved_span = cursor.span()
  let mut cur = cursor.first_child()
  while cur is Some(child) {
    assert_eq(child.parent().map(c => c.node()), Some(saved_node))
    assert_eq(child.depth(), cursor.depth() + 1)
    assert_true(saved_span.contains(child.span()))
    if child.next_sibling() is Some(next) {
      assert_eq(next.prev_sibling().map(c => c.node()), Some(child.node()))
    }
    check_cursor_laws(child)
    cur = child.next_sibling()
  }
  // Saved cursor remains unchanged after deep traversal
  assert_eq(cursor.node(), saved_node)
  assert_eq(cursor.span(), saved_span)
}

///|
test "law: lossless CST round-trip and AST lowering for generated Rego v1 modules" {
  @expect.for_all(
    (input : RegoModuleCase) => {
      let src = input.source()
      let cst = @rego.parse_module_cst(src)
      @expect.expect_all(s => {
        s.expect(cst.has_errors()).to_equal(false)
        s.expect(cst.to_source()).to_equal(src)
      })
      let mod = @rego.parse_module(src)
      let mod2 = @rego.parse_module(src)
      @expect.expect(mod).to_equal(mod2)
    },
    seed=12345,
    count=120,
    max_size=12,
    max_shrinks=50,
  )
}

///|
test "law: CST spans are contiguous and contained by every ancestor" {
  @expect.for_all(
    (input : RegoModuleCase) => {
      let src = input.source()
      let cst = @rego.parse_module_cst(src)
      let offset = Ref(0)
      check_span_invariants(cst.root(), offset)
      @expect.expect(offset.val).to_equal(src.length())
    },
    seed=67890,
    count=100,
    max_size=10,
    max_shrinks=40,
  )
}

///|
test "law: SyntaxCursor navigation round-trips and keeps saved cursors immutable" {
  @expect.for_all(
    (input : RegoModuleCase) => {
      let cst = @rego.parse_module_cst(input.source())
      check_cursor_laws(@syntax.SyntaxCursor::root(cst.root()))
    },
    seed=24680,
    count=80,
    max_size=10,
    max_shrinks=40,
  )
}

///|
test "law: standalone queries and malformed inputs always round-trip losslessly" {
  @expect.for_all(
    (input : RegoQueryCase) => {
      let src = input.source()
      let cst = @rego.parse_query_cst(src)
      @expect.expect(cst.to_source()).to_equal(src)
      if input.malformed {
        @expect.expect(cst.has_errors()).to_equal(true)
      } else {
        @expect.expect(cst.has_errors()).to_equal(false)
        let q1 = @rego.parse_query(src)
        let q2 = @rego.parse_query(src)
        @expect.expect(q1).to_equal(q2)
      }
    },
    seed=13579,
    count=120,
    max_size=10,
    max_shrinks=40,
  )
}
