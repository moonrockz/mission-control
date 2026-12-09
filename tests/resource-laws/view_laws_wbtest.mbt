///|
fn v_key(text : String) -> @view.PartKey {
  @view.PartKey(text) catch {
    _ => abort("valid part key: \{text}")
  }
}

///|
fn v_fkey(text : String) -> @view.FactKey {
  @view.FactKey(text) catch {
    _ => abort("valid fact key: \{text}")
  }
}

///|
fn v_label(text : String) -> @view.LayerLabel {
  @view.LayerLabel(text) catch {
    _ => abort("valid layer label: \{text}")
  }
}

///|
fn v_subject(path : String) -> @view.Subject {
  let wp = @resource.WorkspacePath(path) catch {
    _ => abort("valid workspace path: \{path}")
  }
  Unbound(at=InWorkspace(wp))
}

///|
fn v_range(start : Int32, end : Int32) -> @text.TextRange {
  @text.TextRange(start~, end~) catch {
    _ => abort("valid range")
  }
}

///|
let sample_origins : ReadOnlyArray[@view.FactOrigin] = [
  OfResource,
  BuiltIn,
  PolicyRoot,
  BundleLayer(v_label("team-a")),
  BundleLayer(v_label("team-b")),
  BundleLayer(v_label("design/api")),
  CommandLine,
]

///|
fn gen_origin(seed : UInt32) -> @view.FactOrigin {
  sample_origins[pick(seed, sample_origins.length())]
}

///|
let sample_keys : ReadOnlyArray[String] = [
  "type", "name", "tag", "bundle", "status", "classifier-problem", "ears-pattern",
]

///|
let sample_values : ReadOnlyArray[String] = [
  "Requirement", "Scenario", "Step", "design", "ops", "bad-rule", "event-driven",
]

///|
fn gen_outline(seed : UInt32) -> (@text.DocumentText, @view.Outline) {
  let root_count = pick(seed, 3) + 1
  let mut cursor = 0
  let drafts : Array[@view.PartDraft] = []
  for r in 0..<root_count {
    let child_count = pick(seed >> ((r * 3 + 1) % 24), 3) + 1
    let sec_start = cursor
    cursor += 4 // heading space
    let children : Array[@view.PartDraft] = []
    for c in 0..<child_count {
      let gap = pick(seed >> ((r * 5 + c * 2) % 24), 3)
      cursor += gap
      let len = pick(seed >> ((r * 7 + c * 3) % 24), 6) + 2
      let p_start = cursor
      let p_end = cursor + len
      cursor = p_end
      children.push(
        @view.PartDraft(
          kind=Paragraph,
          selector=TextSpan(v_range(p_start, p_end)),
        ),
      )
    }
    let sec_end = cursor
    drafts.push(
      @view.PartDraft(
        kind=Section(level=2),
        title="Sec \{r}",
        selector=TextSpan(v_range(sec_start, sec_end)),
        parts=children[:],
      ),
    )
    cursor += 2
  }
  let text = @text.document_text(repeat("a", cursor))
  let outline = @view.Outline::from_drafts(
    text_length=text.length(),
    drafts=drafts[:],
  ) catch {
    _ => abort("generated outline is valid by construction")
  }
  (text, outline)
}

///|
fn gen_fact_for(seed : UInt32, outline : @view.Outline) -> @view.Fact {
  let parts = outline.all_parts()
  let key = v_fkey(sample_keys[pick(seed, sample_keys.length())])
  let value = sample_values[pick(seed >> 4, sample_values.length())]
  let mode = pick(seed >> 8, 3)
  let target : @view.Target = if mode == 0 || parts.is_empty() {
    Whole
  } else {
    let part = parts[pick(seed >> 11, parts.length())]
    if mode == 1 {
      Part(part.key())
    } else {
      match part.selector() {
        TextSpan(pr) if pr.end() > pr.start() => {
          let span_len = pr.end() - pr.start()
          let s_off = pick(seed >> 15, span_len)
          let e_off = s_off + pick(seed >> 19, span_len - s_off) + 1
          Within(part.key(), v_range(pr.start() + s_off, pr.start() + e_off))
        }
        _ => Part(part.key())
      }
    }
  }
  @view.Fact(target~, key~, value~)
}

///|
fn gen_classification(
  seed : UInt32,
  subject : @view.Subject,
  fingerprint : @text.Fingerprint,
  outline : @view.Outline,
) -> @view.Classification {
  let count = pick(seed, 6)
  let meta : Array[(@view.Fact, @view.FactOrigin)] = []
  let asserted : Array[(@view.Fact, @view.FactOrigin)] = []
  for i in 0..<count {
    let s = seed ^ (i.reinterpret_as_uint() * 0x9e37_79b9U)
    let fact = gen_fact_for(s, outline)
    let origin = gen_origin(s >> 21)
    if fact.target() is Whole && pick(s >> 25, 2) == 0 {
      meta.push((fact, origin))
    } else {
      asserted.push((fact, origin))
    }
  }
  @view.Classification::of_facts(
    subject~,
    fingerprint~,
    outline=outline.digest(),
    metadata_facts=meta[:],
    asserted_facts=asserted[:],
  )
}

///|
test "external package: without_key hides classifier-problem without changing input or classifier" {
  let subject = v_subject("docs/guide.md")
  let (text, outline) = gen_outline(42U)
  let problem_key = v_fkey("classifier-problem")
  let tag_key = v_fkey("tag")
  let p0 = outline.all_parts()[0].key()
  let cls = @view.Classification::of_facts(
    subject~,
    fingerprint=@text.fingerprint(text),
    outline=outline.digest(),
    asserted_facts=[
      (@view.Fact(target=Whole, key=problem_key, value="bad-rego"), PolicyRoot),
      (
        @view.Fact(target=Part(p0), key=problem_key, value="part-err"),
        PolicyRoot,
      ),
      (@view.Fact(target=Whole, key=tag_key, value="reviewed"), PolicyRoot),
      (@view.Fact(target=Part(p0), key=tag_key, value="step"), PolicyRoot),
    ],
  )
  let original = @view.ClassifierInput(
    subject~,
    text~,
    outline~,
    classification=cls,
  )
  // Unchanged classifier that copies everything it sees into "seen" facts.
  let reader = @view.FnClassifier(name="unchanged-reader", run=input => {
    let out : Array[@view.Fact] = []
    for fact in input.facts() {
      out.push(
        @view.Fact(
          target=Whole,
          key=v_fkey("seen-key"),
          value=fact.key().as_str(),
        ),
      )
    }
    for v in input.asserted_values(problem_key) {
      out.push(@view.Fact(target=Whole, key=v_fkey("seen-prob"), value=v))
    }
    for v in input.asserted_values(tag_key) {
      out.push(@view.Fact(target=Whole, key=v_fkey("seen-tag"), value=v))
    }
    ReadOnlyArray::from_array(out[:])
  })
  let filtered = original.without_key(problem_key)
  let emitted = reader.classify(filtered)
  @expect.expect_all(s => {
    s.expect(filtered.subject()).to_equal(original.subject())
    s.expect(filtered.text()).to_equal(original.text())
    s.expect(filtered.outline()).to_equal(original.outline())
    s.expect(filtered.asserted_values(problem_key)).to_equal([])
    s.expect(filtered.asserted_values(tag_key)).to_equal(["reviewed"])
    s
    .expect(
      emitted.any(f => {
        f.key().as_str() == "seen-prob" || f.value() == "classifier-problem"
      }),
    )
    .to_equal(false)
    s
    .expect(
      emitted.any(f => f.key().as_str() == "seen-tag" && f.value() == "reviewed"),
    )
    .to_equal(true)
    // Original input is completely unchanged.
    s.expect(original.asserted_values(problem_key)).to_equal(["bad-rego"])
    s.expect(original.values_of(Part(p0), problem_key)).to_equal(["part-err"])
  })
}

///|
test "law: PartKey total order matches pre-order outline traversal and nested ranges hold" {
  @expect.for_all(
    (seed : UInt32) => {
      let (text, outline) = gen_outline(seed)
      let all = outline.all_parts()
      @expect.expect_all(s => {
        s.expect(outline.text_length()).to_equal(text.length())
        for i in 0..<all.length() {
          let ki = all[i].key()
          s.expect(ki.compare(ki)).to_equal(0)
          if i + 1 < all.length() {
            let kj = all[i + 1].key()
            s.expect(ki < kj).to_equal(true)
            s.expect(kj > ki).to_equal(true)
          }
          // Every child range is inside parent and within text length.
          match all[i].selector() {
            TextSpan(r) => {
              s.expect(r.end() <= text.length()).to_equal(true)
              for anc in outline.ancestors_of(ki) {
                if anc.selector() is TextSpan(ar) {
                  s.expect(r.start() >= ar.start()).to_equal(true)
                  s.expect(r.end() <= ar.end()).to_equal(true)
                }
              }
            }
            Scheme(_, _) => ()
          }
        }
      })
    },
    seed=0x2400_0001UL,
    count=48U,
    max_size=32U,
  )
}

///|
test "law: Classification::merge is an associative, commutative, idempotent monoid with asserted union" {
  @expect.for_all(
    (seeds : (UInt32, UInt32, UInt32)) => {
      let subject = v_subject("docs/spec.md")
      let (text, outline) = gen_outline(seeds.0)
      let fp = @text.fingerprint(text)
      let digest = outline.digest()
      let empty = @view.Classification::empty(
        subject~,
        fingerprint=fp,
        outline=digest,
      )
      let a = gen_classification(seeds.0, subject, fp, outline)
      let b = gen_classification(seeds.1, subject, fp, outline)
      let c = gen_classification(seeds.2, subject, fp, outline)
      let ab = a.merge(b)
      let ba = b.merge(a)
      let ab_c = ab.merge(c)
      let a_bc = a.merge(b.merge(c))
      @expect.expect_all(s => {
        // Identity
        s.expect(a.merge(empty)).to_equal(a)
        s.expect(empty.merge(a)).to_equal(a)
        // Idempotence
        s.expect(a.merge(a)).to_equal(a)
        // Commutativity
        s.expect(ab).to_equal(ba)
        // Associativity
        s.expect(ab_c).to_equal(a_bc)
        // Asserted set union & origin preservation
        for key_str in sample_keys {
          let fk = v_fkey(key_str)
          let expected : Array[String] = []
          for v in a.asserted_values(fk) {
            if !expected.contains(v) {
              expected.push(v)
            }
          }
          for v in b.asserted_values(fk) {
            if !expected.contains(v) {
              expected.push(v)
            }
          }
          expected.sort_by((x, y) => x.compare(y))
          s
          .expect(ab.asserted_values(fk))
          .to_equal(ReadOnlyArray::from_array(expected[:]))
        }
        // Every origin of every fact in a or b is kept in ab.
        for entry in a.fact_entries() {
          let merged_origins = ab.origins_of(
            entry.fact().target(),
            entry.fact().key(),
            entry.fact().value(),
          )
          for o in entry.origins() {
            s.expect(merged_origins.contains(o)).to_equal(true)
          }
        }
      })
    },
    seed=0x2400_0002UL,
    count=48U,
    max_size=32U,
  )
}

///|
test "law: refusal of mismatched fingerprints, different outlines of one text, ranges past end, and facts outside outline" {
  // Different-outline fixture: "A\n\nB", key 0 on A vs key 0 on B.
  let subject = v_subject("docs/pair.md")
  let text = @text.document_text("A\n\nB")
  let fp = @text.fingerprint(text)
  let text2 = @text.document_text("A\n\nB\n")
  let fp2 = @text.fingerprint(text2)
  let o1 = @view.Outline(text_length=text.length(), parts=[
    @view.Part::Part(
      key=v_key("0"),
      kind=Paragraph,
      selector=TextSpan(v_range(0, 1)),
    ),
  ])
  let o2 = @view.Outline(text_length=text.length(), parts=[
    @view.Part::Part(
      key=v_key("0"),
      kind=Paragraph,
      selector=TextSpan(v_range(3, 4)),
    ),
  ])
  let c1 = @view.Classification::of_facts(
    subject~,
    fingerprint=fp,
    outline=o1.digest(),
    asserted_facts=[
      (
        @view.Fact(target=Part(v_key("0")), key=v_fkey("type"), value="Note"),
        BuiltIn,
      ),
    ],
  )
  let c2_out = @view.Classification::empty(
    subject~,
    fingerprint=fp,
    outline=o2.digest(),
  )
  let c2_fp = @view.Classification::empty(
    subject~,
    fingerprint=fp2,
    outline=o1.digest(),
  )
  let merge_out : Result[@view.Classification, @view.ClassificationError] = Ok(
    c1.merge(c2_out),
  ) catch {
    e => Err(e)
  }
  let merge_fp : Result[@view.Classification, @view.ClassificationError] = Ok(
    c1.merge(c2_fp),
  ) catch {
    e => Err(e)
  }
  let view_out : Result[@view.ResourceView, @view.ViewError] = Ok(
    @view.ResourceView(subject~, fingerprint=fp, outline=o2, classification=c1),
  ) catch {
    e => Err(e)
  }
  let view_fp : Result[@view.ResourceView, @view.ViewError] = Ok(
    @view.ResourceView(subject~, fingerprint=fp2, outline=o1, classification=c1),
  ) catch {
    e => Err(e)
  }
  let past_end : Result[@view.Outline, @view.OutlineError] = Ok(
    @view.Outline(text_length=1, parts=[
      @view.Part::Part(
        key=v_key("0"),
        kind=Paragraph,
        selector=TextSpan(v_range(0, 2)),
      ),
    ]),
  ) catch {
    e => Err(e)
  }
  let outside_fact = @view.Classification::of_facts(
    subject~,
    fingerprint=fp,
    outline=o1.digest(),
    asserted_facts=[
      (
        @view.Fact(target=Part(v_key("1")), key=v_fkey("type"), value="X"),
        BuiltIn,
      ),
    ],
  )
  let view_outside : Result[@view.ResourceView, @view.ViewError] = Ok(
    @view.ResourceView(
      subject~,
      fingerprint=fp,
      outline=o1,
      classification=outside_fact,
    ),
  ) catch {
    e => Err(e)
  }
  @expect.expect_all(s => {
    s.expect(merge_out is Err(OutlineDigestMismatch(..))).to_equal(true)
    s.expect(merge_fp is Err(FingerprintMismatch(..))).to_equal(true)
    s.expect(view_out is Err(OutlineDigestMismatch(..))).to_equal(true)
    s.expect(view_fp is Err(FingerprintMismatch(..))).to_equal(true)
    s.expect(past_end is Err(RangePastTextEnd(..))).to_equal(true)
    s.expect(view_outside is Err(UnknownPart(..))).to_equal(true)
  })
}

///|
test "law: without_key removes only target key and leaves input unchanged, and equal inputs give equal views" {
  @expect.for_all(
    (seeds : (UInt32, UInt32)) => {
      let subject = v_subject("docs/laws.md")
      let (text, outline) = gen_outline(seeds.0)
      let fp = @text.fingerprint(text)
      let cls = gen_classification(seeds.1, subject, fp, outline)
      let remove_key = v_fkey(
        sample_keys[pick(seeds.1 >> 5, sample_keys.length())],
      )
      let input = @view.ClassifierInput(
        subject~,
        text~,
        outline~,
        classification=cls,
      )
      let copy = input.without_key(remove_key)
      let expected_facts = input
        .facts()
        .iter()
        .filter(f => f.key() != remove_key)
        .collect()
      // Equal inputs produce equal views.
      let c1 = @view.FnClassifier(name="c1", run=inp => {
        [gen_fact_for(seeds.1, inp.outline())]
      })
      let caller = [(gen_fact_for(seeds.0, outline), @view.FactOrigin::BuiltIn)]
      let v1 = @view.build_view(
        subject~,
        text~,
        outline~,
        caller_facts=caller[:],
        classifiers=[(c1, PolicyRoot)],
      )
      let v2 = @view.build_view(
        subject~,
        text~,
        outline~,
        caller_facts=caller[:],
        classifiers=[(c1, PolicyRoot)],
      )
      @expect.expect_all(s => {
        s.expect(copy.subject()).to_equal(input.subject())
        s.expect(copy.text()).to_equal(input.text())
        s.expect(copy.outline()).to_equal(input.outline())
        s
        .expect(copy.facts())
        .to_equal(ReadOnlyArray::from_array(expected_facts[:]))
        s.expect(copy.asserted_values(remove_key)).to_equal([])
        s.expect(input.classification()).to_equal(cls)
        s.expect(v1).to_equal(v2)
      })
    },
    seed=0x2400_0003UL,
    count=48U,
    max_size=32U,
  )
}

///|
test "law: TRUST-1 preorder, trusted_by distributivity and idempotence, and untrusted classifier non-interference" {
  // Exhaustive check of preorder axioms over sample_origins.
  @expect.expect_all(s => {
    for a in sample_origins {
      s.expect(a.trusts(a)).to_equal(true)
      s.expect(a.trusts(OfResource)).to_equal(true)
      s.expect(a.trusts(BuiltIn)).to_equal(true)
      s.expect(@view.FactOrigin::CommandLine.trusts(a)).to_equal(true)
      for b in sample_origins {
        if a is BundleLayer(la) && b is BundleLayer(lb) && la != lb {
          s.expect(a.trusts(b)).to_equal(false)
        }
        for c in sample_origins {
          if a.trusts(b) && b.trusts(c) {
            s.expect(a.trusts(c)).to_equal(true)
          }
        }
      }
    }
  })

  // Property law over generated origins, classifications, and untrusted classifiers.
  @expect.for_all(
    (seeds : (UInt32, UInt32, UInt32)) => {
      let subject = v_subject("docs/trust.md")
      let (text, outline) = gen_outline(seeds.0)
      let fp = @text.fingerprint(text)
      let c1 = gen_classification(seeds.0, subject, fp, outline)
      let c2 = gen_classification(seeds.1, subject, fp, outline)
      let observer = gen_origin(seeds.2)
      let merged_trusted = c1.merge(c2).trusted_by(observer)
      let trusted_merged = c1
        .trusted_by(observer)
        .merge(c2.trusted_by(observer))
      let twice_trusted = merged_trusted.trusted_by(observer)

      // Non-interference: pick a classifier origin that `observer` does NOT trust (when one exists).
      let untrusted_origin = gen_origin(seeds.2 >> 5)
      let extra_fact = gen_fact_for(seeds.1 >> 3, outline)
      let trusted_cls = @view.FnClassifier(name="trusted", run=inp => {
        // Reacts to facts it can see so we also test transitive isolation.
        if inp.facts().is_empty() {
          [gen_fact_for(seeds.0 >> 2, inp.outline())]
        } else {
          [
            gen_fact_for(seeds.0 >> 2, inp.outline()),
            @view.Fact(target=Whole, key=v_fkey("saw-any"), value="yes"),
          ]
        }
      })
      let untrusted_cls = @view.FnClassifier(name="untrusted", run=_ => {
        [extra_fact]
      })
      let without_untrusted = @view.build_view(subject~, text~, outline~, classifiers=[
        (trusted_cls, observer),
      ])
      let with_untrusted = @view.build_view(subject~, text~, outline~, classifiers=[
        (untrusted_cls, untrusted_origin),
        (trusted_cls, observer),
      ])
      @expect.expect_all(s => {
        // Distributivity and idempotence of trusted_by.
        s.expect(merged_trusted).to_equal(trusted_merged)
        s.expect(twice_trusted).to_equal(merged_trusted)
        // Every remaining origin in trusted_by(observer) is trusted by observer.
        for entry in merged_trusted.fact_entries() {
          for o in entry.origins() {
            s.expect(observer.trusts(o)).to_equal(true)
          }
        }
        // Non-interference when observer does not trust untrusted_origin.
        if !observer.trusts(untrusted_origin) {
          s
          .expect(with_untrusted.trusted_by(observer))
          .to_equal(without_untrusted.trusted_by(observer))
          s
          .expect(with_untrusted.trusted_by(observer).fact_entries())
          .to_equal(without_untrusted.trusted_by(observer).fact_entries())
        }
      })
    },
    seed=0x2500_0001UL,
    count=64U,
    max_size=32U,
  )
}

///|
/// The values of `key` for `target` from a scan of `entries`, in order.
fn scanned_values(
  entries : ReadOnlyArray[@view.FactEntry],
  target : @view.Target,
  key : @view.FactKey,
) -> ReadOnlyArray[String] {
  let values : Array[String] = []
  for entry in entries {
    let fact = entry.fact()
    if fact.target() == target &&
      fact.key() == key &&
      !values.contains(fact.value()) {
      values.push(fact.value())
    }
  }
  values.sort_by((a, b) => a.compare(b))
  ReadOnlyArray::from_array(values)
}

///|
/// The ranges of `key` in the part `part` from a scan of `entries`, in the
/// order of the range and then of the value.
fn scanned_ranges(
  entries : ReadOnlyArray[@view.FactEntry],
  part : @view.PartKey,
  key : @view.FactKey,
) -> ReadOnlyArray[(@text.TextRange, String)] {
  let ranges : Array[(@text.TextRange, String)] = []
  for entry in entries {
    let fact = entry.fact()
    if fact.target() is Within(in_part, range) &&
      in_part == part &&
      fact.key() == key {
      ranges.push((range, fact.value()))
    }
  }
  ranges.sort_by((a, b) => {
    let by_range = a.0.compare(b.0)
    if by_range != 0 {
      by_range
    } else {
      a.1.compare(b.1)
    }
  })
  ReadOnlyArray::from_array(ranges)
}

///|
test "law: each query of a classification agrees with a scan of its fact entries" {
  @expect.for_all(
    (seeds : (UInt32, UInt32, UInt32)) => {
      let subject = v_subject("docs/queries.md")
      let (text, outline) = gen_outline(seeds.0)
      let fp = @text.fingerprint(text)
      let merged = gen_classification(seeds.0, subject, fp, outline)
        .merge(gen_classification(seeds.1, subject, fp, outline))
        .merge(gen_classification(seeds.2, subject, fp, outline))
      let observer = gen_origin(seeds.2 >> 7)
      let removed = v_fkey(
        sample_keys[pick(seeds.1 >> 9, sample_keys.length())],
      )
      let added = gen_fact_for(seeds.2 >> 3, outline)
      // Each function that makes a classification from a different one.
      let classifications = [
        merged,
        merged.trusted_by(observer),
        merged.without_key(removed),
        merged.with_fact(added, gen_origin(seeds.0 >> 13)),
      ]
      @expect.expect_all(s => {
        for classification in classifications {
          let entries = classification.fact_entries()
          let targets : Array[@view.Target] = [Whole]
          for part in outline.all_parts() {
            targets.push(Part(part.key()))
            // A range that has a fact in one classification has none in a
            // different one.
            if part.selector() is TextSpan(span) {
              targets.push(Within(part.key(), span))
            }
          }
          for entry in merged.fact_entries() {
            if !targets.contains(entry.fact().target()) {
              targets.push(entry.fact().target())
            }
          }
          for key_text in sample_keys {
            let key = v_fkey(key_text)
            for target in targets {
              let values = scanned_values(entries, target, key)
              s.expect(classification.values_of(target, key)).to_equal(values)
              s
              .expect(classification.value_of(target, key))
              .to_equal(values.get(0))
              for value in sample_values {
                let origins : ReadOnlyArray[@view.FactOrigin] = match
                  entries.search_by(entry => {
                    entry.fact() == @view.Fact(target~, key~, value~)
                  }) {
                  Some(index) => entries[index].origins()
                  None => []
                }
                s
                .expect(classification.origins_of(target, key, value))
                .to_equal(origins)
                s
                .expect(classification.has_fact(target, key, value))
                .to_equal(!origins.is_empty())
              }
            }
            for part in outline.all_parts() {
              s
              .expect(classification.ranges_in(part.key(), key))
              .to_equal(scanned_ranges(entries, part.key(), key))
            }
          }
        }
      })
    },
    seed=0x2600_0001UL,
    count=48U,
    max_size=32U,
  )
}

///|
test "law: a query does not change a classification or a view" {
  @expect.for_all(
    (seeds : (UInt32, UInt32)) => {
      let subject = v_subject("docs/kept.md")
      let (text, outline) = gen_outline(seeds.0)
      let fp = @text.fingerprint(text)
      let read = gen_classification(seeds.1, subject, fp, outline)
      let not_read = gen_classification(seeds.1, subject, fp, outline)
      let observer = gen_origin(seeds.1 >> 7)
      let classifier = @view.FnClassifier(name="facts", run=input => {
        [gen_fact_for(seeds.1, input.outline())]
      })
      let build = () => {
        @view.build_view(subject~, text~, outline~, classifiers=[
          (classifier, PolicyRoot),
        ])
      }
      let view_read = build()
      let view_not_read = build()
      // The queries make the classification and the view keep the data that
      // makes the next query fast.
      for key_text in sample_keys {
        let key = v_fkey(key_text)
        ignore(read.values_of(Whole, key))
        for part in outline.all_parts() {
          ignore(read.ranges_in(part.key(), key))
          ignore(
            view_read.trusted_by(observer).values_of(Part(part.key()), key),
          )
        }
      }
      @expect.expect_all(s => {
        s.expect(read).to_equal(not_read)
        s.expect(@debug.to_string(read)).to_equal(@debug.to_string(not_read))
        s.expect(view_read).to_equal(view_not_read)
        s
        .expect(@debug.to_string(view_read))
        .to_equal(@debug.to_string(view_not_read))
        // The view gives the same trusted view for each call, and it is equal
        // to the trusted view of a view that got no call before.
        s
        .expect(view_read.trusted_by(observer))
        .to_equal(view_not_read.trusted_by(observer))
        s
        .expect(view_read.trusted_by(observer).fact_entries())
        .to_equal(
          view_read.classification().trusted_by(observer).fact_entries(),
        )
      })
    },
    seed=0x2600_0002UL,
    count=48U,
    max_size=32U,
  )
}

///|
test "law: a view gives for each origin the trusted view of that origin, at each call" {
  @expect.for_all(
    (seeds : (UInt32, UInt32)) => {
      let subject = v_subject("docs/origins.md")
      let (text, outline) = gen_outline(seeds.0)
      // One classifier for each origin, so that the origins see different
      // facts.
      let classifiers : Array[(&@view.Classifier, @view.FactOrigin)] = []
      for index, origin in sample_origins {
        let bits = seeds.1 ^ (index.reinterpret_as_uint() * 0x9e37_79b9U)
        classifiers.push(
          (
            @view.FnClassifier(name="facts-\{index}", run=input => {
              [gen_fact_for(bits, input.outline())]
            }),
            origin,
          ),
        )
      }
      let view = @view.build_view(
        subject~,
        text~,
        outline~,
        classifiers=classifiers[:],
      )
      @expect.expect_all(s => {
        // The second turn reads the views that the first turn made.
        for _ in 0..<2 {
          for origin in permute(sample_origins, seeds.0 >> 3) {
            let trusted = view.trusted_by(origin)
            let expected = view.classification().trusted_by(origin)
            s.expect(trusted.classification()).to_equal(expected)
            s.expect(trusted.fact_entries()).to_equal(expected.fact_entries())
            s.expect(trusted.subject()).to_equal(view.subject())
            s.expect(trusted.fingerprint()).to_equal(view.fingerprint())
            s.expect(trusted.outline()).to_equal(view.outline())
            // The trusted view of a trusted view has the same facts.
            s
            .expect(trusted.trusted_by(origin).fact_entries())
            .to_equal(expected.fact_entries())
          }
        }
      })
    },
    seed=0x2600_0003UL,
    count=48U,
    max_size=32U,
  )
}
