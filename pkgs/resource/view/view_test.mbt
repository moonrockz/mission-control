///|
fn make_path(text : String) -> @resource.WorkspacePath {
  @resource.WorkspacePath(text) catch {
    _ => abort("valid test path: \{text}")
  }
}

///|
fn make_resource_id(text : String) -> @resource.ResourceId {
  @resource.ResourceId(text) catch {
    _ => abort("valid test resource id: \{text}")
  }
}

///|
fn make_range(start : Int32, end : Int32) -> @text.TextRange {
  @text.TextRange(start~, end~) catch {
    _ => abort("valid test range")
  }
}

///|
fn make_key(text : String) -> @view.PartKey {
  @view.PartKey(text) catch {
    _ => abort("valid test part key: \{text}")
  }
}

///|
fn make_fact_key(text : String) -> @view.FactKey {
  @view.FactKey(text) catch {
    _ => abort("valid test fact key: \{text}")
  }
}

///|
fn make_label(text : String) -> @view.LayerLabel {
  @view.LayerLabel(text) catch {
    _ => abort("valid test layer label: \{text}")
  }
}

///|
struct StubProvider {
  mt : @view.MediaType
  exts : ReadOnlyArray[String]
}

///|
impl @view.StructureProvider for StubProvider with fn media_type(self) {
  self.mt
}

///|
impl @view.StructureProvider for StubProvider with fn extensions(self) {
  self.exts
}

///|
impl @view.StructureProvider for StubProvider with fn outline(_self, text) {
  @view.Outline::empty_for(text)
}

///|
test "MediaType parses canonical lower case and rejects invalid inputs" {
  let md = @view.MediaType("TEXT/Markdown")
  let custom = @view.MediaType("text/x-team-markdown+v1")
  @expect.expect_all(s => {
    s.expect(md.as_str()).to_equal("text/markdown")
    s.expect(md).to_equal(@view.MediaType::markdown())
    s.expect(custom.as_str()).to_equal("text/x-team-markdown+v1")
  })
  let bad : Array[(String, @view.MediaTypeRule)] = [
    ("", Empty),
    ("markdown", MissingSeparator),
    ("text/plain/extra", ExtraSeparator),
    ("/markdown", EmptyType),
    ("text/", EmptySubtype),
    ("text/mark down", InvalidCharacter),
  ]
  for pair in bad {
    let actual : Result[@view.MediaType, @view.MediaTypeError] = Ok(
      @view.MediaType(pair.0),
    ) catch {
      e => Err(e)
    }
    @expect.expect(actual).to_equal(
      Err(@view.MediaTypeError::InvalidMediaType(input=pair.0, rule=pair.1)),
    )
  }
}

///|
test "PartKey parsing, parent/ancestor helpers, and total order" {
  let k0 = @view.PartKey("0")
  let k0_0 = @view.PartKey("0.0")
  let k0_1 = @view.PartKey("0.1")
  let k0_2 = @view.PartKey("0.2")
  let k0_10 = @view.PartKey("0.10")
  let k1 = @view.PartKey("1")
  @expect.expect_all(s => {
    s.expect(k0_2.as_str()).to_equal("0.2")
    s.expect(k0 < k0_0).to_equal(true)
    s.expect(k0_1 < k0_2).to_equal(true)
    s.expect(k0_2 < k0_10).to_equal(true)
    s.expect(k0_2 < k1).to_equal(true)
    s.expect(k0_10 < k1).to_equal(true)
    s.expect(k0.parent()).to_equal(None)
    s.expect(k0_2.parent()).to_equal(Some(k0))
    s.expect(k0.is_ancestor_of(k0_2)).to_equal(true)
    s.expect(k0.is_ancestor_of(k0)).to_equal(false)
    s.expect(k1.is_ancestor_of(k0_2)).to_equal(false)
  })
  let invalid = ["", "0..1", ".0", "0.", "01", "-1", "a.0"]
  for raw in invalid {
    let res : Result[@view.PartKey, @view.PartKeyError] = Ok(@view.PartKey(raw)) catch {
      e => Err(e)
    }
    @expect.expect(res is Err(_)).to_equal(true)
  }
}

///|
test "Part and Outline invariants including root range past text end" {
  let scheme = @view.SelectorScheme("office.selector/1")
  let p0 = @view.Part::Part(
    key=make_key("0"),
    kind=Section(level=1),
    title="Intro",
    selector=TextSpan(make_range(0, 10)),
    parts=[
      @view.Part::Part(
        key=make_key("0.0"),
        kind=Paragraph,
        selector=TextSpan(make_range(2, 8)),
      ),
    ],
  )
  let p1 = @view.Part::Part(
    key=make_key("1"),
    kind=Custom("slide"),
    selector=Scheme(scheme, "/docx/body/p[1]"),
  )
  let p2 = @view.Part::Part(
    key=make_key("2"),
    kind=Paragraph,
    selector=TextSpan(make_range(12, 20)),
  )
  let outline = @view.Outline(text_length=30, parts=[p0, p1, p2])
  @expect.expect_all(s => {
    s.expect(outline.text_length()).to_equal(30)
    s.expect(outline.all_parts().length()).to_equal(4)
    s
    .expect(outline.part(make_key("0.0")).map(p => p.title()))
    .to_equal(Some(None))
    s
    .expect(outline.part(make_key("1")).map(p => p.selector()))
    .to_equal(Some(@view.Selector::Scheme(scheme, "/docx/body/p[1]")))
    s.expect(outline.ancestors_of(make_key("0.0")).length()).to_equal(1)
  })
  let empty = @view.Outline::empty_for(@text.document_text(""))
  @expect.expect(empty.is_empty()).to_equal(true)

  // Root range 0..2 for text "x" (length 1) -> error naming part 0.
  let text_x = @text.document_text("x")
  let bad_root = @view.Part::Part(
    key=make_key("0"),
    kind=Paragraph,
    selector=TextSpan(make_range(0, 2)),
  )
  let past_end : Result[@view.Outline, @view.OutlineError] = Ok(
    @view.Outline(text_length=text_x.length(), parts=[bad_root]),
  ) catch {
    e => Err(e)
  }
  @expect.expect(past_end).to_equal(
    Err(
      @view.OutlineError::RangePastTextEnd(
        key=make_key("0"),
        range=make_range(0, 2),
        text_length=1,
      ),
    ),
  )

  // Child outside parent (40..60 below 10..50) -> error naming key 0.0.
  let child_out = @view.Part::Part(
    key=make_key("0.0"),
    kind=Paragraph,
    selector=TextSpan(make_range(40, 60)),
  )
  let parent = @view.Part::Part(
    key=make_key("0"),
    kind=Section(level=1),
    title="Sec",
    selector=TextSpan(make_range(10, 50)),
    parts=[child_out],
  )
  let outside : Result[@view.Outline, @view.OutlineError] = Ok(
    @view.Outline(text_length=100, parts=[parent]),
  ) catch {
    e => Err(e)
  }
  @expect.expect(outside).to_equal(
    Err(
      @view.OutlineError::RangeOutsideParent(
        key=make_key("0.0"),
        range=make_range(40, 60),
        parent=make_range(10, 50),
      ),
    ),
  )

  // Overlapping siblings -> error naming key 1.
  let sib0 = @view.Part::Part(
    key=make_key("0"),
    kind=Paragraph,
    selector=TextSpan(make_range(0, 10)),
  )
  let sib1 = @view.Part::Part(
    key=make_key("1"),
    kind=Paragraph,
    selector=TextSpan(make_range(9, 15)),
  )
  let overlap : Result[@view.Outline, @view.OutlineError] = Ok(
    @view.Outline(text_length=20, parts=[sib0, sib1]),
  ) catch {
    e => Err(e)
  }
  @expect.expect(overlap).to_equal(
    Err(
      @view.OutlineError::RangeOutOfOrder(
        key=make_key("1"),
        range=make_range(9, 15),
        previous=make_range(0, 10),
      ),
    ),
  )

  // Section without title and paragraph with title both rejected.
  let no_title : Result[@view.Part, @view.OutlineError] = Ok(
    @view.Part::Part(
      key=make_key("0"),
      kind=Section(level=2),
      selector=TextSpan(make_range(0, 5)),
    ),
  ) catch {
    e => Err(e)
  }
  let extra_title : Result[@view.Part, @view.OutlineError] = Ok(
    @view.Part::Part(
      key=make_key("0"),
      kind=Paragraph,
      title="No",
      selector=TextSpan(make_range(0, 5)),
    ),
  ) catch {
    e => Err(e)
  }
  @expect.expect_all(s => {
    s
    .expect(no_title)
    .to_equal(Err(@view.OutlineError::MissingSectionTitle(key=make_key("0"))))
    s
    .expect(extra_title)
    .to_equal(Err(@view.OutlineError::UnexpectedTitle(key=make_key("0"))))
  })
}

///|
test "ProviderRegistry enforces unique media types and extensions and handles unknown paths" {
  let md_mt = @view.MediaType::markdown()
  let team_mt = @view.MediaType("text/x-team-markdown")
  let p_md : StubProvider = { mt: md_mt, exts: ["md", "markdown"], }
  let p_md2 : StubProvider = { mt: md_mt, exts: ["mdown"], }
  let p_team : StubProvider = { mt: team_mt, exts: ["MD"], }

  let reg = @view.ProviderRegistry::empty().with_provider(p_md)

  let found = reg.provider_for_path("docs/Guide.MD")
  @expect.expect(found.map(p => p.media_type())).to_equal(Some(md_mt))

  let dup_mt : Result[Unit, @view.RegistryError] = try {
    ignore(reg.with_provider(p_md2))
    Ok(())
  } catch {
    e => Err(e)
  }
  @expect.expect(dup_mt).to_equal(
    Err(@view.RegistryError::DuplicateMediaType(media_type=md_mt)),
  )

  let dup_ext : Result[Unit, @view.RegistryError] = try {
    ignore(reg.with_provider(p_team))
    Ok(())
  } catch {
    e => Err(e)
  }
  @expect.expect_all(s => {
    s
    .expect(dup_ext)
    .to_equal(
      Err(
        @view.RegistryError::DuplicateExtension(
          extension="md",
          existing=md_mt,
          added=team_mt,
        ),
      ),
    )
    s
    .expect(reg.provider_for_path("guide.MD").map(p => p.media_type()))
    .to_equal(Some(md_mt))
  })

  let png_outline = reg.outline_for_path(
    "docs/diagram.png",
    @text.document_text("binary"),
  )
  @expect.expect(png_outline.is_empty()).to_equal(true)
}

///|
test "Subject, Target, Fact vocabulary IRIs, LayerLabel, and FactOrigin trust table" {
  let res_id = make_resource_id("urn:mc:res:01jf2k00000000000000000000")
  let bound = @view.Subject::Bound(
    id=res_id,
    at=InWorkspace(make_path("openspec/spec.md")),
  )
  let unbound = @view.Subject::Unbound(
    at=InWorkspace(make_path("docs/run book.md")),
  )
  let range_target = @view.Target::Within(
    make_key("0.0.0.0"),
    make_range(66, 97),
  )
  let type_fact = @view.Fact(
    target=Whole,
    key=@view.FactKey::type_key(),
    value="Requirements Specification",
  )
  let name_fact = @view.Fact(
    target=@view.Target::Part(make_key("0.0.0")),
    key=make_fact_key("name"),
    value="Score floor",
  )
  let design_api = @view.FactOrigin::BundleLayer(make_label("design/api"))
  @expect.expect_all(s => {
    s
    .expect(bound.iri().as_str())
    .to_equal("urn:mc:res:01jf2k00000000000000000000")
    s.expect(bound.resource_id()).to_equal(Some(res_id))
    s
    .expect(unbound.iri().as_str())
    .to_equal(
      "https://mission-control.local/files/workspace/docs/run%20book.md",
    )
    s.expect(unbound.resource_id()).to_equal(None)
    s
    .expect(range_target.iri(bound).as_str())
    .to_equal("urn:mc:res:01jf2k00000000000000000000#part=0.0.0.0&char=66,97")
    s.expect(type_fact.key().predicate_iri()).to_equal(@rdf.Iri::rdf_type())
    s
    .expect(type_fact.object_term())
    .to_equal(
      @rdf.ObjectTerm::IriObject(
        @rdf.Iri("urn:mc:type:Requirements%20Specification") catch {
          _ => abort("valid iri")
        },
      ),
    )
    s
    .expect(name_fact.key().predicate_iri().as_str())
    .to_equal("urn:mc:fact:name")
    s
    .expect(name_fact.object_term())
    .to_equal(@rdf.ObjectTerm::LiteralObject(Plain("Score floor")))
    s
    .expect(design_api.graph_iri().as_str())
    .to_equal("urn:mc:origin:bundle:design%2Fapi")
    s
    .expect(@view.FactOrigin::OfResource.graph_iri().as_str())
    .to_equal("urn:mc:origin:resource")
    s
    .expect(@view.FactOrigin::BuiltIn.graph_iri().as_str())
    .to_equal("urn:mc:origin:built-in")
    s
    .expect(@view.FactOrigin::PolicyRoot.graph_iri().as_str())
    .to_equal("urn:mc:origin:policy-root")
    s
    .expect(@view.FactOrigin::CommandLine.graph_iri().as_str())
    .to_equal("urn:mc:origin:command-line")
  })

  let empty_lbl : Result[@view.LayerLabel, @view.LayerLabelError] = Ok(
    @view.LayerLabel(""),
  ) catch {
    e => Err(e)
  }
  let nl_lbl : Result[@view.LayerLabel, @view.LayerLabelError] = Ok(
    @view.LayerLabel("team\nx"),
  ) catch {
    e => Err(e)
  }
  let cr_lbl : Result[@view.LayerLabel, @view.LayerLabelError] = Ok(
    @view.LayerLabel("team\rx"),
  ) catch {
    e => Err(e)
  }
  @expect.expect_all(s => {
    s
    .expect(empty_lbl)
    .to_equal(
      Err(@view.LayerLabelError::InvalidLayerLabel(input="", rule=Empty)),
    )
    s
    .expect(nl_lbl)
    .to_equal(
      Err(
        @view.LayerLabelError::InvalidLayerLabel(
          input="team\nx",
          rule=ContainsLineBreak,
        ),
      ),
    )
    s
    .expect(cr_lbl)
    .to_equal(
      Err(
        @view.LayerLabelError::InvalidLayerLabel(
          input="team\rx",
          rule=ContainsLineBreak,
        ),
      ),
    )
  })

  let team_x = @view.FactOrigin::BundleLayer(make_label("team-x"))
  let team_y = @view.FactOrigin::BundleLayer(make_label("team-y"))
  let origins : Array[@view.FactOrigin] = [
    OfResource,
    BuiltIn,
    PolicyRoot,
    team_x,
    team_y,
    CommandLine,
  ]
  @expect.expect_all(s => {
    s.expect(@view.FactOrigin::PolicyRoot.trusts(OfResource)).to_equal(true)
    s.expect(@view.FactOrigin::PolicyRoot.trusts(BuiltIn)).to_equal(true)
    s.expect(@view.FactOrigin::PolicyRoot.trusts(PolicyRoot)).to_equal(true)
    s.expect(@view.FactOrigin::PolicyRoot.trusts(team_x)).to_equal(false)
    s.expect(@view.FactOrigin::PolicyRoot.trusts(CommandLine)).to_equal(false)
    s.expect(team_x.trusts(OfResource)).to_equal(true)
    s.expect(team_x.trusts(BuiltIn)).to_equal(true)
    s.expect(team_x.trusts(PolicyRoot)).to_equal(true)
    s.expect(team_x.trusts(team_x)).to_equal(true)
    s.expect(team_x.trusts(team_y)).to_equal(false)
    s.expect(team_x.trusts(CommandLine)).to_equal(false)
    for o in origins {
      s.expect(@view.FactOrigin::CommandLine.trusts(o)).to_equal(true)
    }
    s.expect(@view.FactOrigin::BuiltIn.trusts(OfResource)).to_equal(true)
    s.expect(@view.FactOrigin::BuiltIn.trusts(BuiltIn)).to_equal(true)
    s.expect(@view.FactOrigin::BuiltIn.trusts(PolicyRoot)).to_equal(false)
    s.expect(@view.FactOrigin::BuiltIn.trusts(team_x)).to_equal(false)
    s.expect(@view.FactOrigin::BuiltIn.trusts(CommandLine)).to_equal(false)
    s.expect(@view.FactOrigin::OfResource.trusts(OfResource)).to_equal(true)
    s.expect(@view.FactOrigin::OfResource.trusts(BuiltIn)).to_equal(true)
    s.expect(@view.FactOrigin::OfResource.trusts(PolicyRoot)).to_equal(false)
  })
}

///|
test "Classification merge, origin graphs, trusted_by, and fingerprint/outline mismatch errors" {
  let subject = @view.Subject::Unbound(at=InWorkspace(make_path("doc.md")))
  let subject2 = @view.Subject::Unbound(at=InWorkspace(make_path("other.md")))
  let text1 = @text.document_text("A\n\nB")
  let text2 = @text.document_text("X\n\nA\n\nB")
  let fp1 = @text.fingerprint(text1)
  let fp2 = @text.fingerprint(text2)
  let outline_a = @view.Outline(text_length=text1.length(), parts=[
    @view.Part::Part(
      key=make_key("0"),
      kind=Paragraph,
      selector=TextSpan(make_range(0, 1)),
    ),
  ])
  let outline_b = @view.Outline(text_length=text1.length(), parts=[
    @view.Part::Part(
      key=make_key("0"),
      kind=Paragraph,
      selector=TextSpan(make_range(3, 4)),
    ),
  ])
  let team_x = @view.FactOrigin::BundleLayer(make_label("team-x"))
  let f_scen = @view.Fact(
    target=@view.Target::Part(make_key("0")),
    key=@view.FactKey::type_key(),
    value="Scenario",
  )

  let c_root = @view.Classification::of_facts(
    subject~,
    fingerprint=fp1,
    outline=outline_a.digest(),
    asserted_facts=[(f_scen, PolicyRoot)],
  )
  let c_bundle = @view.Classification::of_facts(
    subject~,
    fingerprint=fp1,
    outline=outline_a.digest(),
    asserted_facts=[(f_scen, team_x)],
  )
  let merged = c_root.merge(c_bundle)
  let trusted = merged.trusted_by(PolicyRoot)

  @expect.expect_all(s => {
    s
    .expect(merged.dataset().triples_in(DefaultGraph).is_empty())
    .to_equal(true)
    s.expect(merged.facts().length()).to_equal(1)
    s
    .expect(
      merged.origins_of(
        @view.Target::Part(make_key("0")),
        @view.FactKey::type_key(),
        "Scenario",
      ),
    )
    .to_equal([PolicyRoot, team_x])
    s
    .expect(
      trusted.origins_of(
        @view.Target::Part(make_key("0")),
        @view.FactKey::type_key(),
        "Scenario",
      ),
    )
    .to_equal([PolicyRoot])
  })

  let c_other_subj = @view.Classification::empty(
    subject=subject2,
    fingerprint=fp1,
    outline=outline_a.digest(),
  )
  let err_subj : Result[@view.Classification, @view.ClassificationError] = Ok(
    c_root.merge(c_other_subj),
  ) catch {
    e => Err(e)
  }
  let c_other_fp = @view.Classification::empty(
    subject~,
    fingerprint=fp2,
    outline=outline_a.digest(),
  )
  let err_fp : Result[@view.Classification, @view.ClassificationError] = Ok(
    c_root.merge(c_other_fp),
  ) catch {
    e => Err(e)
  }
  let c_other_outline = @view.Classification::empty(
    subject~,
    fingerprint=fp1,
    outline=outline_b.digest(),
  )
  let err_out : Result[@view.Classification, @view.ClassificationError] = Ok(
    c_root.merge(c_other_outline),
  ) catch {
    e => Err(e)
  }
  @expect.expect_all(s => {
    s
    .expect(err_subj)
    .to_equal(
      Err(
        @view.ClassificationError::SubjectMismatch(left=subject, right=subject2),
      ),
    )
    s
    .expect(err_fp)
    .to_equal(
      Err(@view.ClassificationError::FingerprintMismatch(left=fp1, right=fp2)),
    )
    s
    .expect(err_out)
    .to_equal(
      Err(
        @view.ClassificationError::OutlineDigestMismatch(
          left=outline_a.digest(),
          right=outline_b.digest(),
        ),
      ),
    )
  })
}

///|
test "ResourceView construction, derived vs asserted facts, classifier trust isolation, and without_key" {
  let subject = @view.Subject::Unbound(at=InWorkspace(make_path("spec.md")))
  let text = @text.document_text("## Sec\n\nBody text")
  let outline = @view.Outline(text_length=text.length(), parts=[
    @view.Part::Part(
      key=make_key("0"),
      kind=Section(level=2),
      title="Sec",
      selector=TextSpan(make_range(0, text.length())),
      parts=[
        @view.Part::Part(
          key=make_key("0.0"),
          kind=Paragraph,
          selector=TextSpan(make_range(8, text.length())),
        ),
      ],
    ),
  ])
  let bundle_key = make_fact_key("bundle")
  let type_key = @view.FactKey::type_key()
  let derived_bundle = @view.Fact(target=Whole, key=bundle_key, value="design")

  let view_derived_only = @view.build_view(subject~, text~, outline~, metadata_facts=[
    (derived_bundle, BuiltIn),
  ])
  let view_derived_and_caller = @view.build_view(
    subject~,
    text~,
    outline~,
    metadata_facts=[(derived_bundle, BuiltIn)],
    caller_facts=[(derived_bundle, BuiltIn)],
  )
  @expect.expect_all(s => {
    s
    .expect(view_derived_only.values_of(Whole, bundle_key))
    .to_equal(["design"])
    s.expect(view_derived_only.asserted_values(bundle_key)).to_equal([])
    s.expect(view_derived_and_caller.facts().length()).to_equal(1)
    s
    .expect(view_derived_and_caller.asserted_values(bundle_key))
    .to_equal(["design"])
    s
    .expect(view_derived_only.identity())
    .to_equal(view_derived_and_caller.identity())
    s
    .expect(view_derived_only.is_current(@text.fingerprint(text)))
    .to_equal(true)
    s
    .expect(
      view_derived_only.is_current(@text.fingerprint(@text.document_text("x"))),
    )
    .to_equal(false)
  })

  let team_x = @view.FactOrigin::BundleLayer(make_label("team-x"))
  let c_bundle = @view.FnClassifier(name="bundle-scen", run=_ => {
    [
      @view.Fact(
        target=@view.Target::Part(make_key("0.0")),
        key=type_key,
        value="Scenario",
      ),
    ]
  })
  let c_root = @view.FnClassifier(name="root-follow", run=input => {
    if !input.parts_with(type_="Scenario").is_empty() {
      [
        @view.Fact(
          target=@view.Target::Part(make_key("0.0")),
          key=make_fact_key("seen"),
          value="yes",
        ),
      ]
    } else {
      []
    }
  })
  let built = @view.build_view(subject~, text~, outline~, classifiers=[
    (c_bundle, team_x),
    (c_root, PolicyRoot),
  ])
  @expect.expect_all(s => {
    s
    .expect(
      built.value_of(@view.Target::Part(make_key("0.0")), make_fact_key("seen")),
    )
    .to_equal(None)
    s
    .expect(
      built.trusted_by(PolicyRoot).parts_with(type_="Scenario").is_empty(),
    )
    .to_equal(true)
    s
    .expect(built.trusted_by(team_x).parts_with(type_="Scenario").length())
    .to_equal(1)
    s.expect(built.outline()).to_equal(outline)
  })

  // Multi-origin deduplication in parts_with.
  let c_root_scen = @view.FnClassifier(name="root-scen", run=_ => {
    [
      @view.Fact(
        target=@view.Target::Part(make_key("0.0")),
        key=type_key,
        value="Scenario",
      ),
    ]
  })
  let multi = @view.build_view(subject~, text~, outline~, classifiers=[
    (c_root_scen, PolicyRoot),
    (c_bundle, team_x),
  ])
  @expect.expect_all(s => {
    s.expect(multi.parts_with(type_="Scenario").length()).to_equal(1)
    s
    .expect(
      multi.origins_of(
        @view.Target::Part(make_key("0.0")),
        type_key,
        "Scenario",
      ),
    )
    .to_equal([PolicyRoot, team_x])
  })

  let fp = @text.fingerprint(text)
  let bad_part_cls = @view.Classification::of_facts(
    subject~,
    fingerprint=fp,
    outline=outline.digest(),
    asserted_facts=[
      (
        @view.Fact(
          target=@view.Target::Part(make_key("2")),
          key=type_key,
          value="Note",
        ),
        BuiltIn,
      ),
    ],
  )
  let bad_part_res : Result[@view.ResourceView, @view.ViewError] = Ok(
    @view.ResourceView(
      subject~,
      fingerprint=fp,
      outline~,
      classification=bad_part_cls,
    ),
  ) catch {
    e => Err(e)
  }
  let bad_range_cls = @view.Classification::of_facts(
    subject~,
    fingerprint=fp,
    outline=outline.digest(),
    asserted_facts=[
      (
        @view.Fact(
          target=Within(make_key("0.0"), make_range(0, 10)),
          key=make_fact_key("ears-role"),
          value="trigger",
        ),
        BuiltIn,
      ),
    ],
  )
  let bad_range_res : Result[@view.ResourceView, @view.ViewError] = Ok(
    @view.ResourceView(
      subject~,
      fingerprint=fp,
      outline~,
      classification=bad_range_cls,
    ),
  ) catch {
    e => Err(e)
  }
  @expect.expect_all(s => {
    s
    .expect(bad_part_res)
    .to_equal(
      Err(
        @view.ViewError::UnknownPart(target=@view.Target::Part(make_key("2"))),
      ),
    )
    s
    .expect(bad_range_res)
    .to_equal(
      Err(
        @view.ViewError::RangeOutsidePart(
          target=Within(make_key("0.0"), make_range(0, 10)),
        ),
      ),
    )
  })
}

///|
/// An outline of one section with the title that the caller gives.
fn outline_with_title(title : String) -> @view.Outline raise {
  @view.Outline(text_length=12, parts=[
    @view.Part::Part(
      key=make_key("0"),
      kind=Section(level=2),
      title~,
      selector=TextSpan(make_range(0, 12)),
    ),
  ])
}

///|
test "A surrogate that is not in a pair counts as U+FFFD in an outline digest and in an IRI" {
  // The UTF-8 encoder of the wasm, wasm-gc and native targets stops the
  // program for such a text, so the digest of a title and the IRI of a type
  // name write U+FFFD, as the encoder of the js target does.
  let lone = StringBuilder()
  lone.write_string("Fix")
  lone.write_char((0xD83D).unsafe_to_char())
  lone.write_string("es")
  let lone = lone.to_string()
  let low = StringBuilder()
  low.write_char((0xDE00).unsafe_to_char())
  low.write_string("es")
  let low = low.to_string()
  @expect.expect_all(s => {
    s
    .expect(outline_with_title(lone).digest())
    .to_equal(outline_with_title("Fix\u{FFFD}es").digest())
    s
    .expect(outline_with_title(low).digest())
    .to_equal(outline_with_title("\u{FFFD}es").digest())
    s
    .expect(
      outline_with_title(lone).digest() == outline_with_title("Fixes").digest(),
    )
    .to_equal(false)
    // A pair stays the code point that it is.
    s
    .expect(@view.type_iri("a😀b").as_str())
    .to_equal("urn:mc:type:a%F0%9F%98%80b")
    s
    .expect(@view.type_iri(lone).as_str())
    .to_equal("urn:mc:type:Fix%EF%BF%BDes")
  })
}
