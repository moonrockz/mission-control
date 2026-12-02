///|
fn related_bundle(files : Array[(String, String)]) -> @okf.Knowledge raise {
  @okf.discover(
    @okf.DocumentSet::of_texts(
      [("index.md", "---\nokf_version: \"0.3\"\n---\n")] + files,
    ),
  )
}

///|
fn names(keys : Array[@okf.DocKey]) -> Array[String] {
  keys.map(k => k.path.to_string())
}

///|
fn note(links : Array[String]) -> String {
  "---\ntype: Note\n---\n" +
  links.map(l => "See [\{l}](\{l}).\n").iter().collect().join("")
}

///|
test "related documents in each direction at depth 1" {
  // b -> a -> c
  let k = related_bundle([
    ("a.md", note(["/c.md"])),
    ("b.md", note(["/a.md"])),
    ("c.md", note([])),
  ])
  let b0 = k.bundles()[0]
  let label = b0.label()
  let g = @okf.Graph::build(k)
  let a : @okf.DocKey = { bundle: label, path: @okf.BundlePath("/a.md"), }
  let one = @okf.RelatedDepth::one()
  assert_eq(names(g.related([a], one, Both)), ["/a.md", "/b.md", "/c.md"])
  assert_eq(names(g.related([a], one, Outgoing)), ["/a.md", "/c.md"])
  assert_eq(names(g.related([a], one, Incoming)), ["/a.md", "/b.md"])
}

///|
test "depth counts link steps, and a cycle adds each document once" {
  // a -> b -> c -> d, and d -> a
  let k = related_bundle([
    ("a.md", note(["/b.md"])),
    ("b.md", note(["/c.md"])),
    ("c.md", note(["/d.md"])),
    ("d.md", note(["/a.md"])),
  ])
  let label = k.bundles()[0].label()
  let g = @okf.Graph::build(k)
  let a : @okf.DocKey = { bundle: label, path: @okf.BundlePath("/a.md"), }
  assert_eq(names(g.related([a], @okf.RelatedDepth(2), Outgoing)), [
    "/a.md", "/b.md", "/c.md",
  ])
  assert_eq(names(g.related([a], @okf.RelatedDepth(9), Both)), [
    "/a.md", "/b.md", "/c.md", "/d.md",
  ])
}

///|
test "a depth must be 1 or more" {
  let refused = try @okf.RelatedDepth(0) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(refused, Some(InvalidDepth(0)))
  assert_eq(@okf.RelatedDepth(1).steps(), 1)
}

///|
test "index and log documents are added but not followed" {
  let k = @okf.discover(
    @okf.DocumentSet::of_texts([
      (
        "index.md", "---\nokf_version: \"0.3\"\n---\n* [A](/a.md)\n* [X](/x.md)\n* [Y](/y.md)\n",
      ),
      (
        "log.md", "# Log\n\n## 2026-12-01\n\n- Added [A](/a.md) and [Z](/z.md).\n",
      ),
      ("a.md", note([])),
      ("x.md", note([])),
      ("y.md", note([])),
      ("z.md", note([])),
    ]),
  )
  let label = k.bundles()[0].label()
  let g = @okf.Graph::build(k)
  let a : @okf.DocKey = { bundle: label, path: @okf.BundlePath("/a.md"), }
  assert_eq(names(g.related([a], @okf.RelatedDepth(3), Both)), [
    "/a.md", "/index.md", "/log.md",
  ])
  // A start document is followed even when it is an index.
  let index : @okf.DocKey = {
    bundle: label,
    path: @okf.BundlePath("/index.md"),
  }
  assert_eq(names(g.related([index], @okf.RelatedDepth::one(), Outgoing)), [
    "/a.md", "/index.md", "/x.md", "/y.md",
  ])
}

///|
test "related documents across bundles" {
  let k = @okf.discover(
    @okf.DocumentSet::of_texts([
      ("design/index.md", "---\nokf_version: \"0.3\"\n---\n"),
      ("design/d.md", note(["../specs/s.md", "https://example.com"])),
      ("specs/index.md", "---\nokf_version: \"0.3\"\n---\n"),
      ("specs/s.md", note([])),
    ]),
  )
  let g = @okf.Graph::build(k)
  let d : @okf.DocKey = {
    bundle: @okf.BundleLabel("design"),
    path: @okf.BundlePath("/d.md"),
  }
  assert_eq(
    g.related([d], @okf.RelatedDepth::one(), Outgoing).map(k => k.to_string()),
    ["design:/d.md", "specs:/s.md"],
  )
}

///|
test "broken links by target path find the documents that link to a deleted file" {
  let k = related_bundle([
    ("b.md", note(["/decisions/0009.md"])),
    ("c.md", note(["/decisions/0009.md", "/b.md"])),
  ])
  let g = @okf.Graph::build(k)
  let gone = @okf.StorePath("decisions/0009.md")
  assert_eq(names(g.broken_links_to(gone)), ["/b.md", "/c.md"])
  assert_eq(names(g.broken_links_to(@okf.StorePath("nothing.md"))), [])
  // The walk starts from the documents that link to the missing path.
  assert_eq(
    names(g.related([], @okf.RelatedDepth::one(), Incoming, missing=[gone])),
    ["/b.md", "/c.md"],
  )
  assert_eq(
    names(g.related([], @okf.RelatedDepth::one(), Outgoing, missing=[gone])),
    [],
  )
}
