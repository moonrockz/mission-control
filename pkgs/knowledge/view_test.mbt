///|
fn doc_subject(path : String) -> @view.Subject {
  let wp = @resource.WorkspacePath(path) catch {
    _ => abort("valid workspace path")
  }
  Unbound(at=InWorkspace(wp))
}

///|
fn fkey(text : String) -> @view.FactKey {
  @view.FactKey(text) catch {
    _ => abort("valid fact key")
  }
}

///|
test "document_view extracts written metadata with OfResource and derived metadata with BuiltIn" {
  let registry = @markdown.default_registry()

  // Document with written frontmatter.
  let bp1 = @okf.BundlePath("decisions/0001-gates.md")
  let sp1 = @okf.StorePath("decisions/0001-gates.md")
  let doc1 = @okf.Document(
    bp1, sp1, "---\ntype: Decision\nstatus: accepted\ntags:\n  - gates\n  - core\n---\n# Decision\n\nBody.\n",
  )
  let out1 = @knowledge.document_view(
    doc1,
    subject=doc_subject("decisions/0001-gates.md"),
    registry~,
  )
  let v1 = out1.view()

  // Proposed requirements specification without frontmatter, with derived
  // metadata.
  let bp2 = @okf.BundlePath(
    "openspec/changes/add-thing/specs/app/gates/spec.md",
  )
  let sp2 = @okf.StorePath("openspec/changes/add-thing/specs/app/gates/spec.md")
  let doc2 = @okf.Document(bp2, sp2, "# Spec Delta\n\n## ADDED Requirements\n").with_derived(
    @okf.Fields([
      ("type", Scalar("Requirements Specification")),
      ("baseline", Scalar("proposed")),
      ("bundle", Scalar("design")),
    ]),
  )
  let out2 = @knowledge.document_view(
    doc2,
    subject=doc_subject("openspec/changes/add-thing/specs/app/gates/spec.md"),
    registry~,
  )
  let v2 = out2.view()

  // Derived field + equal caller fact with BuiltIn stays distinct in asserted_values.
  let out2_caller = @knowledge.document_view(
    doc2,
    subject=doc_subject("openspec/changes/add-thing/specs/app/gates/spec.md"),
    registry~,
    caller_facts=[
      (@view.Fact(target=Whole, key=fkey("bundle"), value="design"), BuiltIn),
    ],
  )
  let v2c = out2_caller.view()

  @expect.expect_all(s => {
    s.expect(out1.problem()).to_equal(None)
    s
    .expect(v1.values_of(Whole, @view.FactKey::type_key()))
    .to_equal(["Decision"])
    s.expect(v1.values_of(Whole, fkey("status"))).to_equal(["accepted"])
    s.expect(v1.values_of(Whole, fkey("tag"))).to_equal(["core", "gates"])
    s
    .expect(v1.origins_of(Whole, @view.FactKey::type_key(), "Decision"))
    .to_equal([OfResource])
    s.expect(v1.asserted_values(@view.FactKey::type_key())).to_equal([])

    s.expect(out2.problem()).to_equal(None)
    s
    .expect(v2.values_of(Whole, @view.FactKey::type_key()))
    .to_equal(["Requirements Specification"])
    s
    .expect(
      v2.origins_of(
        Whole,
        @view.FactKey::type_key(),
        "Requirements Specification",
      ),
    )
    .to_equal([BuiltIn])
    s.expect(v2.values_of(Whole, fkey("baseline"))).to_equal(["proposed"])
    s
    .expect(v2.origins_of(Whole, fkey("baseline"), "proposed"))
    .to_equal([BuiltIn])
    s.expect(v2.asserted_values(fkey("bundle"))).to_equal([])

    s.expect(v2c.values_of(Whole, fkey("bundle"))).to_equal(["design"])
    s.expect(v2c.asserted_values(fkey("bundle"))).to_equal(["design"])
  })
}

///|
test "document_view returns empty outline and problem when provider fails on broken frontmatter" {
  let registry = @markdown.default_registry()
  let bp = @okf.BundlePath("broken.md")
  let sp = @okf.StorePath("broken.md")
  let doc = @okf.Document(bp, sp, "---\ntitle: [oops\n---\n# Hi\n")
  let outcome = @knowledge.document_view(
    doc,
    subject=doc_subject("broken.md"),
    registry~,
  )
  @expect.expect_all(s => {
    s.expect(outcome.view().outline().is_empty()).to_equal(true)
    s
    .expect(outcome.problem().map(m => m.contains("frontmatter")))
    .to_equal(Some(true))
  })
}
