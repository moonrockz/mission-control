///|
test "a format consumer follows a link and edits the target in memory" {
  let set = @okf.DocumentSet::of_texts([
    ("start.md", "---\ntype: Note\n---\n[Next](next.md)\n"),
    ("next.md", "---\ntype: Note\ntitle: Old\n---\nBody\n"),
  ])
  let bundle = @okf.load_bundle(set)
  let graph = @okf.Graph::build(@okf.Knowledge([bundle]))
  let doc = bundle.document(@okf.BundlePath("next.md")).unwrap()
  assert_eq(graph.backlinks(@okf.DocKey::of(bundle, doc)).length(), 1)
  let result = @edit.set_key(doc.text(), @okf.FieldKey("title"), "New")
  assert_eq(result.text, "---\ntype: Note\ntitle: New\n---\nBody\n")
}
