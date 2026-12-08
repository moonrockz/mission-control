///|
fn loader_bundle_label(name : String) -> @okf.BundleLabel {
  @okf.BundleLabel(name) catch {
    _ => abort("valid bundle label: \{name}")
  }
}

///|
fn loader_origin(path : String) -> @packs.PackOrigin {
  @packs.PackOrigin(path) catch {
    _ => abort("valid pack origin: \{path}")
  }
}

///|
fn loader_size(bytes : Int64) -> @packs.SourceByteSize {
  @packs.SourceByteSize(bytes) catch {
    _ => abort("valid byte size: \{bytes}")
  }
}

///|
fn loader_count(n : Int32) -> @packs.ClassifierCount {
  @packs.ClassifierCount(n) catch {
    _ => abort("valid classifier count: \{n}")
  }
}

///|
fn loader_repeat_ascii(byte_count : Int32) -> String {
  let buf = StringBuilder(capacity=byte_count)
  for _ in 0..<byte_count {
    buf.write_char('a')
  }
  buf.to_string()
}

///|
fn loader_repeat_char(ch : Char, count : Int32) -> String {
  let buf = StringBuilder(capacity=count)
  for _ in 0..<count {
    buf.write_char(ch)
  }
  buf.to_string()
}

///|
fn loader_rego_with_classifiers(pkg : String, count : Int32) -> String {
  let buf = StringBuilder()
  buf.write_string("package \{pkg}\n")
  for i in 0..<count {
    buf.write_string(
      "# METADATA\n# custom:\n#   okf:\n#     classifier: c-\{i}\nrule_\{i} := []\n",
    )
  }
  buf.to_string()
}

///|
fn loader_make_candidate(
  path : String,
  kind : @packs.CandidateSourceKind,
  size_bytes : Int64,
  text : String,
  read_paths : Array[String],
) -> @packs.CandidateSource {
  @packs.CandidateSource(
    origin=loader_origin(path),
    kind~,
    size=loader_size(size_bytes),
    read_text=() => {
      read_paths.push(path)
      Ok(text)
    },
  )
}

///|
test "SourceByteSize and PackOrigin reject invalid inputs at construction" {
  let neg_err : Result[@packs.SourceByteSize, @packs.SourceByteSizeError] = Ok(
    @packs.SourceByteSize(-1L),
  ) catch {
    e => Err(e)
  }
  let zero_ok : Result[@packs.SourceByteSize, @packs.SourceByteSizeError] = Ok(
    @packs.SourceByteSize(0L),
  ) catch {
    e => Err(e)
  }
  let blank_origin : Result[@packs.PackOrigin, @okf.ValueError] = Ok(
    @packs.PackOrigin("   "),
  ) catch {
    e => Err(e)
  }
  let neg_count : Result[@packs.ClassifierCount, @packs.ClassifierCountError] = Ok(
    @packs.ClassifierCount(-1),
  ) catch {
    e => Err(e)
  }
  let zero_count : Result[@packs.ClassifierCount, @packs.ClassifierCountError] = Ok(
    @packs.ClassifierCount(0),
  ) catch {
    e => Err(e)
  }

  @expect.expect_all(s => {
    s
    .expect(neg_err)
    .to_equal(Err(@packs.SourceByteSizeError::NegativeByteSize(-1L)))
    s.expect(zero_ok.map(sz => sz.bytes())).to_equal(Ok(0L))
    s.expect(blank_origin is Err(_)).to_be_true()
    s
    .expect(neg_count)
    .to_equal(Err(@packs.ClassifierCountError::NegativeClassifierCount(-1)))
    s.expect(zero_count.map(c => c.count())).to_equal(Ok(0))
  })
}

///|
test "loader enforces 256 source slot limit strictly in policy root, bundle, and command line order" {
  let read_paths : Array[String] = []
  let compiled_paths : Array[String] = []
  let root_candidates : Array[@packs.CandidateSource] = []

  // 255 policy-root files
  for i in 0..<255 {
    root_candidates.push(
      loader_make_candidate(
        "root/p-\{i}.rego",
        @packs.CandidateSourceKind::StandaloneRego,
        64L,
        "package p\{i}\n",
        read_paths,
      ),
    )
  }
  // 1 bundle-layer file (slot 256, index 255)
  let ops = loader_bundle_label("ops")
  let bundle_candidates : ReadOnlyArray[@packs.CandidateSource] = [
    loader_make_candidate(
      "bundle/ops.rego",
      @packs.CandidateSourceKind::StandaloneRego,
      64L,
      "package ops\n",
      read_paths,
    ),
  ]
  // 1 command-line file (slot 257, index 256 -> refused without opening)
  let cli_candidates : ReadOnlyArray[@packs.CandidateSource] = [
    loader_make_candidate(
      "cli/extra.rego",
      @packs.CandidateSourceKind::StandaloneRego,
      64L,
      "package cli\n",
      read_paths,
    ),
  ]

  // Pass labelled arguments out of order to prove PlanSourceCandidates always
  // evaluates root -> bundles -> command_line.
  let candidates = @packs.PlanSourceCandidates(
    command_line=cli_candidates,
    bundles=[(ops, bundle_candidates)],
    root=ReadOnlyArray::from_array(root_candidates),
  )

  let result = @packs.load_plan_sources(candidates, (candidate, _layer, _text) => {
    let path = candidate.origin().to_string()
    compiled_paths.push(path)
    Ok((path, loader_count(0)))
  })

  @expect.expect(result.admitted.length()).to_equal(256)
  @expect.expect(result.refused.length()).to_equal(1)

  let refused = result.refused[0]
  @expect.expect_all(s => {
    s.expect(read_paths.length()).to_equal(256)
    s.expect(compiled_paths.length()).to_equal(256)
    s.expect(read_paths.contains("cli/extra.rego")).to_be_false()
    s.expect(result.admitted[0].origin.to_string()).to_equal("root/p-0.rego")
    s
    .expect(result.admitted[254].origin.to_string())
    .to_equal("root/p-254.rego")
    s
    .expect(result.admitted[255].origin.to_string())
    .to_equal("bundle/ops.rego")
    s
    .expect(result.admitted[255].layer)
    .to_equal(@packs.LayerOrigin::BundleLayer(ops))
    s.expect(refused.origin.to_string()).to_equal("cli/extra.rego")
    s.expect(refused.layer).to_equal(@packs.LayerOrigin::CommandLine)
    s.expect(refused.refusal is TooManySources(limit=256)).to_be_true()
    s.expect(refused.message()).to_contain("cli/extra.rego")
    s.expect(refused.message()).to_contain("256")
    s.expect(result.failed_root_sources.length()).to_equal(0)
  })
}

///|
test "loader admits exact 262144 byte file and refuses 262145 byte file without reading" {
  let exact_reads : Array[String] = []
  let exact_compiles : Array[String] = []
  let exact_text = loader_repeat_ascii(262144)
  let exact_candidates = @packs.PlanSourceCandidates(root=[
    loader_make_candidate(
      "rules/exact.rego",
      @packs.CandidateSourceKind::StandaloneRego,
      262144L,
      exact_text,
      exact_reads,
    ),
  ])
  let exact_result = @packs.load_plan_sources(exact_candidates, (
    candidate,
    _layer,
    text,
  ) => {
    exact_compiles.push(candidate.origin().to_string())
    Ok((text.length(), loader_count(0)))
  })

  @expect.expect(exact_result.admitted.length()).to_equal(1)
  @expect.expect_all(s => {
    s.expect(exact_reads.length()).to_equal(1)
    s.expect(exact_compiles.length()).to_equal(1)
    s.expect(exact_result.refused.length()).to_equal(0)
    s.expect(exact_result.failed_root_sources.length()).to_equal(0)
    s.expect(exact_result.admitted[0].compiled).to_equal(262144)
  })

  let over_reads : Array[String] = []
  let over_compiles : Array[String] = []
  let over_candidates = @packs.PlanSourceCandidates(root=[
    loader_make_candidate(
      "rules/too-big.rego",
      @packs.CandidateSourceKind::StandaloneRego,
      262145L,
      "should never be read",
      over_reads,
    ),
  ])
  let over_result = @packs.load_plan_sources(over_candidates, (
    candidate,
    _layer,
    _text,
  ) => {
    over_compiles.push(candidate.origin().to_string())
    Ok(((), loader_count(0)))
  })

  @expect.expect(over_result.refused.length()).to_equal(1)
  let refused = over_result.refused[0]
  @expect.expect_all(s => {
    s.expect(over_reads.length()).to_equal(0)
    s.expect(over_compiles.length()).to_equal(0)
    s.expect(over_result.admitted.length()).to_equal(0)
    s.expect(over_result.failed_root_sources.length()).to_equal(1)
    s.expect(refused.origin.to_string()).to_equal("rules/too-big.rego")
    s
    .expect(
      match refused.refusal {
        SourceTooLarge(size~, limit_bytes=262144L) => size.bytes() == 262145L
        _ => false
      },
    )
    .to_be_true()
    s.expect(refused.message()).to_contain("rules/too-big.rego")
    s.expect(refused.message()).to_contain("262144")
    s.expect(refused.message()).to_contain("262145")
  })
}

///|
test "loader re-checks UTF-8 byte length on exact and over-limit 2-byte, 3-byte, and 4-byte texts" {
  // 2-byte UTF-8 ('é', U+00E9): 131072 * 2 = 262144 (exact -> admitted),
  // 131073 * 2 = 262146 (over -> refused).
  let exact_2byte = loader_repeat_char('é', 131072)
  let over_2byte = loader_repeat_char('é', 131073)
  // 3-byte UTF-8 ('あ', U+3042): 87382 * 3 = 262146 (over -> refused).
  let over_3byte = loader_repeat_char('あ', 87382)
  // 4-byte UTF-8 ('🤣', U+1F923): 65536 * 4 = 262144 (exact -> admitted),
  // 65537 * 4 = 262148 (over -> refused).
  let exact_4byte = loader_repeat_char('🤣', 65536)
  let over_4byte = loader_repeat_char('🤣', 65537)

  let read_paths : Array[String] = []
  let compile_paths : Array[String] = []
  let candidates = @packs.PlanSourceCandidates(root=[
    loader_make_candidate(
      "rules/exact-latin.rego",
      @packs.CandidateSourceKind::StandaloneRego,
      100L,
      exact_2byte,
      read_paths,
    ),
    loader_make_candidate(
      "rules/over-latin.rego",
      @packs.CandidateSourceKind::StandaloneRego,
      100L,
      over_2byte,
      read_paths,
    ),
    loader_make_candidate(
      "rules/over-cjk.rego",
      @packs.CandidateSourceKind::StandaloneRego,
      100L,
      over_3byte,
      read_paths,
    ),
    loader_make_candidate(
      "rules/exact-emoji.rego",
      @packs.CandidateSourceKind::StandaloneRego,
      100L,
      exact_4byte,
      read_paths,
    ),
    loader_make_candidate(
      "rules/over-emoji.rego",
      @packs.CandidateSourceKind::StandaloneRego,
      100L,
      over_4byte,
      read_paths,
    ),
  ])

  let result = @packs.load_plan_sources(candidates, (candidate, _layer, _text) => {
    let path = candidate.origin().to_string()
    compile_paths.push(path)
    Ok((path, loader_count(0)))
  })

  @expect.expect(result.admitted.length()).to_equal(2)
  @expect.expect(result.refused.length()).to_equal(3)
  @expect.expect_all(s => {
    s.expect(read_paths.length()).to_equal(5)
    s
    .expect(compile_paths)
    .to_equal(["rules/exact-latin.rego", "rules/exact-emoji.rego"])
    s
    .expect(
      match result.refused[0].refusal {
        SourceTooLarge(size~, limit_bytes=262144L) => size.bytes() == 262146L
        _ => false
      },
    )
    .to_be_true()
    s
    .expect(
      match result.refused[1].refusal {
        SourceTooLarge(size~, limit_bytes=262144L) => size.bytes() == 262146L
        _ => false
      },
    )
    .to_be_true()
    s
    .expect(
      match result.refused[2].refusal {
        SourceTooLarge(size~, limit_bytes=262144L) => size.bytes() == 262148L
        _ => false
      },
    )
    .to_be_true()
  })
}

///|
test "loader refuses check-only YAML pack of 262145 bytes without reading" {
  let read_paths : Array[String] = []
  let compile_paths : Array[String] = []
  let candidates = @packs.PlanSourceCandidates(root=[
    loader_make_candidate(
      "packs/checks-only.yaml",
      @packs.CandidateSourceKind::YamlPack,
      262145L,
      "pack: checks-only\nrules: []\n",
      read_paths,
    ),
  ])

  let result = @packs.load_plan_sources(candidates, (candidate, _layer, _text) => {
    compile_paths.push(candidate.origin().to_string())
    Ok(((), loader_count(0)))
  })

  @expect.expect(result.refused.length()).to_equal(1)
  let refused = result.refused[0]
  @expect.expect_all(s => {
    s.expect(read_paths.length()).to_equal(0)
    s.expect(compile_paths.length()).to_equal(0)
    s.expect(result.admitted.length()).to_equal(0)
    s.expect(refused.kind).to_equal(@packs.CandidateSourceKind::YamlPack)
    s
    .expect(
      match refused.refusal {
        SourceTooLarge(size~, limit_bytes=262144L) => size.bytes() == 262145L
        _ => false
      },
    )
    .to_be_true()
    s.expect(refused.message()).to_contain("packs/checks-only.yaml")
    s.expect(refused.message()).to_contain("262144")
  })
}

///|
test "loader refuses 200 single-classifier files after 128 classifiers without compiling and stops opening after 256th" {
  let read_paths : Array[String] = []
  let compile_paths : Array[String] = []
  let root_candidates : Array[@packs.CandidateSource] = []

  // 128 + 200 = 328 files, each with 1 real Rego METADATA classifier
  let single_classifier_text = loader_rego_with_classifiers("okf.single", 1)
  let single_size = single_classifier_text.length().to_int64()
  for i in 0..<328 {
    root_candidates.push(
      loader_make_candidate(
        "rules/c-\{i}.rego",
        @packs.CandidateSourceKind::StandaloneRego,
        single_size,
        single_classifier_text,
        read_paths,
      ),
    )
  }

  let result = @packs.load_plan_sources(
    @packs.PlanSourceCandidates(root=ReadOnlyArray::from_array(root_candidates)),
    (candidate, _layer, _text) => {
      let path = candidate.origin().to_string()
      compile_paths.push(path)
      Ok((path, loader_count(1)))
    },
  )

  @expect.expect(result.admitted.length()).to_equal(128)
  @expect.expect(result.refused.length()).to_equal(200)

  // First refused (index 128, slot 129) was read and refused for classifier limit.
  let first_classifier_refusal = result.refused[0]
  // 128th refused (index 255, slot 256) was the last file opened and refused for classifier limit.
  let last_classifier_refusal = result.refused[127]
  // 129th refused (index 256, slot 257) was NOT opened and refused for slot limit.
  let first_slot_refusal = result.refused[128]
  let last_slot_refusal = result.refused[199]

  @expect.expect_all(s => {
    s.expect(compile_paths.length()).to_equal(128)
    s.expect(read_paths.length()).to_equal(256)
    s.expect(result.failed_root_sources.length()).to_equal(200)
    s
    .expect(first_classifier_refusal.origin.to_string())
    .to_equal("rules/c-128.rego")
    s
    .expect(
      first_classifier_refusal.refusal
      is TooManyRegoClassifiers(count=129, limit=128),
    )
    .to_be_true()
    s.expect(first_classifier_refusal.message()).to_contain("rules/c-128.rego")
    s.expect(first_classifier_refusal.message()).to_contain("128")
    s
    .expect(last_classifier_refusal.origin.to_string())
    .to_equal("rules/c-255.rego")
    s
    .expect(
      last_classifier_refusal.refusal
      is TooManyRegoClassifiers(count=129, limit=128),
    )
    .to_be_true()
    s.expect(first_slot_refusal.origin.to_string()).to_equal("rules/c-256.rego")
    s
    .expect(first_slot_refusal.refusal is TooManySources(limit=256))
    .to_be_true()
    s.expect(last_slot_refusal.origin.to_string()).to_equal("rules/c-327.rego")
    s
    .expect(last_slot_refusal.refusal is TooManySources(limit=256))
    .to_be_true()
    s.expect(read_paths.contains("rules/c-256.rego")).to_be_false()
  })
}

///|
test "loader refuses whole source when classifier count jumps from 127 to 129 and keeps prior 127" {
  let read_paths : Array[String] = []
  let compile_paths : Array[String] = []
  let base_text = loader_rego_with_classifiers("okf.base", 127)
  let overflow_text = loader_rego_with_classifiers("okf.overflow", 2)
  let fits_text = loader_rego_with_classifiers("okf.fits", 1)
  let checks_yaml = "pack: checks\nrules: []\n"

  let candidates = @packs.PlanSourceCandidates(root=[
    loader_make_candidate(
      "rules/base.rego",
      @packs.CandidateSourceKind::StandaloneRego,
      base_text.length().to_int64(),
      base_text,
      read_paths,
    ),
    loader_make_candidate(
      "rules/overflow.rego",
      @packs.CandidateSourceKind::StandaloneRego,
      overflow_text.length().to_int64(),
      overflow_text,
      read_paths,
    ),
    loader_make_candidate(
      "rules/fits.rego",
      @packs.CandidateSourceKind::StandaloneRego,
      fits_text.length().to_int64(),
      fits_text,
      read_paths,
    ),
    loader_make_candidate(
      "rules/checks.yaml",
      @packs.CandidateSourceKind::YamlPack,
      checks_yaml.length().to_int64(),
      checks_yaml,
      read_paths,
    ),
  ])

  let result = @packs.load_plan_sources(candidates, (candidate, _layer, _text) => {
    let path = candidate.origin().to_string()
    compile_paths.push(path)
    Ok((path, loader_count(0)))
  })

  @expect.expect(result.admitted.length()).to_equal(3)
  @expect.expect(result.refused.length()).to_equal(1)
  @expect.expect_all(s => {
    s
    .expect(compile_paths)
    .to_equal(["rules/base.rego", "rules/fits.rego", "rules/checks.yaml"])
    s.expect(result.admitted[0].classifier_count.count()).to_equal(127)
    s.expect(result.admitted[1].classifier_count.count()).to_equal(1)
    s.expect(result.admitted[2].classifier_count.count()).to_equal(0)
    s
    .expect(result.refused[0].origin.to_string())
    .to_equal("rules/overflow.rego")
    s
    .expect(
      result.refused[0].refusal is TooManyRegoClassifiers(count=129, limit=128),
    )
    .to_be_true()
  })
}

///|
test "loader evaluates policy root, bundles, then command line and tracks only policy-root refusals" {
  let ops = loader_bundle_label("ops")
  let compile_order : Array[(String, @packs.LayerOrigin)] = []
  let full_budget_rego = loader_rego_with_classifiers("okf.full", 128)
  let zero_classifier_rego = "package okf.cli\n"

  let candidates = @packs.PlanSourceCandidates(
    root=[
      // Policy root: too large -> in failed_root_sources
      @packs.CandidateSource(
        origin=loader_origin("root/big.yaml"),
        kind=@packs.CandidateSourceKind::YamlPack,
        size=loader_size(300000L),
        read_text=() => Ok(""),
      ),
      // Policy root: read fails -> in failed_root_sources, compile not called
      @packs.CandidateSource(
        origin=loader_origin("root/unreadable.rego"),
        kind=@packs.CandidateSourceKind::StandaloneRego,
        size=loader_size(32L),
        read_text=() => Err("permission denied"),
      ),
      // Policy root: compile fails with 128 classifiers -> in failed_root_sources,
      // and its 128 classifiers are NOT charged against the budget
      @packs.CandidateSource(
        origin=loader_origin("root/broken.rego"),
        kind=@packs.CandidateSourceKind::StandaloneRego,
        size=loader_size(full_budget_rego.length().to_int64()),
        read_text=() => Ok(full_budget_rego),
      ),
    ],
    bundles=[
      (
        ops,
        [
          // Bundle layer: too large -> in refused, NOT in failed_root_sources
          @packs.CandidateSource(
            origin=loader_origin("bundle/big.yaml"),
            kind=@packs.CandidateSourceKind::YamlPack,
            size=loader_size(300000L),
            read_text=() => Ok(""),
          ),
          // Bundle layer: succeeds with 128 classifiers (proves broken root source
          // did not consume classifier budget, and bundle runs before command line)
          @packs.CandidateSource(
            origin=loader_origin("bundle/ok.rego"),
            kind=@packs.CandidateSourceKind::StandaloneRego,
            size=loader_size(full_budget_rego.length().to_int64()),
            read_text=() => Ok(full_budget_rego),
          ),
        ],
      ),
    ],
    command_line=[
      // Command line: compile fails -> runs AFTER bundle layer, NOT in failed_root_sources
      @packs.CandidateSource(
        origin=loader_origin("cli/broken.rego"),
        kind=@packs.CandidateSourceKind::StandaloneRego,
        size=loader_size(zero_classifier_rego.length().to_int64()),
        read_text=() => Ok(zero_classifier_rego),
      ),
    ],
  )

  let result = @packs.load_plan_sources(candidates, (candidate, layer, _text) => {
    let path = candidate.origin().to_string()
    compile_order.push((path, layer))
    if path.has_suffix("broken.rego") {
      Err("syntax error")
    } else {
      Ok((path, loader_count(128)))
    }
  })

  @expect.expect(result.admitted.length()).to_equal(1)
  @expect.expect(result.refused.length()).to_equal(5)
  @expect.expect(result.failed_root_sources.length()).to_equal(3)

  let root_issue = result.failed_root_sources[0].to_issue()
  @expect.expect_all(s => {
    s
    .expect(compile_order)
    .to_equal([
      ("root/broken.rego", @packs.LayerOrigin::PolicyRoot),
      ("bundle/ok.rego", @packs.LayerOrigin::BundleLayer(ops)),
      ("cli/broken.rego", @packs.LayerOrigin::CommandLine),
    ])
    s.expect(result.admitted[0].origin.to_string()).to_equal("bundle/ok.rego")
    s.expect(result.admitted[0].classifier_count.count()).to_equal(128)
    s
    .expect(result.failed_root_sources.map(r => r.origin.to_string()))
    .to_equal(["root/big.yaml", "root/unreadable.rego", "root/broken.rego"])
    s
    .expect(
      result.failed_root_sources[1].refusal is ReadFailed("permission denied"),
    )
    .to_be_true()
    s
    .expect(result.failed_root_sources[1].message())
    .to_contain("root/unreadable.rego")
    s
    .expect(result.failed_root_sources[1].message())
    .to_contain("permission denied")
    s
    .expect(
      result.failed_root_sources[2].refusal
      is ParseOrCompileFailed("syntax error"),
    )
    .to_be_true()
    s
    .expect(result.failed_root_sources[2].message())
    .to_contain("root/broken.rego")
    s
    .expect(root_issue.message)
    .to_equal(result.failed_root_sources[0].message())
  })
}

///|
test "count_yaml_pack_rego_classifiers counts only classify entries with rego key" {
  let mixed_pack =
    #|pack: runbooks
    #|classify:
    #|  - name: runbook-step
    #|    in: { type: Runbook }
    #|    match: { kind: section, level: 2 }
    #|    assert: { type: Step }
    #|  - name: runbook-warning
    #|    in: { type: Runbook }
    #|    rego: |
    #|      package runbooks.warning
    #|      facts contains {"part": p.key, "key": "type", "value": "Warning"} if {
    #|        some p in input.parts
    #|      }
    #|  - name: runbook-owner
    #|    in: { type: Runbook }
    #|    rego:
    #|      module: |
    #|        package runbooks.owner
    #|        custom_facts := []
    #|      rule: custom_facts
    #|      budget: 50000
    #|rules:
    #|  - name: check-with-rego
    #|    select: { type: Runbook }
    #|    rego: |
    #|      package runbooks.check
    #|      deny contains msg if { false; msg := "never" }
    #|
  let checks_only_pack =
    #|pack: checks-only
    #|rules:
    #|  - name: needs-owner
    #|    select: { type: Decision }
    #|    require: { fields: [owner] }
    #|  - name: rego-check
    #|    select: { type: Decision }
    #|    rego: |
    #|      package checks.rego
    #|      deny if { false }
    #|
  // Block scalars and comments containing "classify:" / "rego:" must not be counted.
  let decoy_yaml_pack =
    #|pack: decoy
    #|# classify:
    #|#   - name: commented-out
    #|#     rego: "package x"
    #|description: |
    #|  classify:
    #|    - name: inside-scalar
    #|      rego: "package y"
    #|classify:
    #|  - name: declarative-only
    #|    in: { type: Runbook }
    #|    match: { kind: section, level: 2 }
    #|    assert: { type: Step }
    #|    # rego: not a key
    #|
  // Invalid Rego inside classify: rego: is still counted without compiling Rego.
  let uncompilable_rego_pack =
    #|pack: bad-rego
    #|classify:
    #|  - name: broken-classifier
    #|    rego: "this is not valid rego {{{"
    #|
  let invalid_yaml = "pack: [\n  unterminated"
  let non_mapping_yaml = "- item1\n- item2\n"

  @expect.expect_all(s => {
    s.expect(@packs.count_yaml_pack_rego_classifiers(mixed_pack)).to_equal(2)
    s
    .expect(@packs.count_yaml_pack_rego_classifiers(checks_only_pack))
    .to_equal(0)
    s
    .expect(@packs.count_yaml_pack_rego_classifiers(decoy_yaml_pack))
    .to_equal(0)
    s
    .expect(@packs.count_yaml_pack_rego_classifiers(uncompilable_rego_pack))
    .to_equal(1)
    s.expect(@packs.count_yaml_pack_rego_classifiers(invalid_yaml)).to_equal(0)
    s
    .expect(@packs.count_yaml_pack_rego_classifiers(non_mapping_yaml))
    .to_equal(0)
    s.expect(@packs.count_yaml_pack_rego_classifiers("")).to_equal(0)
  })
}

///|
test "count_rego_policy_classifiers counts only rule-scope METADATA custom.okf.classifier rules" {
  let mixed_policy =
    #|# METADATA
    #|# scope: package
    #|# custom:
    #|#   okf:
    #|#     vocabulary:
    #|#       - key: owner
    #|#         description: Team owner
    #|package okf.decisions
    #|
    #|# METADATA
    #|# custom:
    #|#   okf:
    #|#     rule: decision-needs-owner
    #|#     severity: error
    #|deny contains finding if {
    #|  false
    #|  finding := {}
    #|}
    #|
    #|# METADATA
    #|# custom:
    #|#   okf:
    #|#     classifier: decision-risk
    #|risk_facts contains fact if {
    #|  some p in input.parts
    #|  fact := {"part": p.key, "key": "type", "value": "Risk"}
    #|}
    #|
    #|# METADATA
    #|# scope: rule
    #|# custom:
    #|#   okf:
    #|#     classifier: decision-impact
    #|#     budget: 25000
    #|impact_facts contains fact if {
    #|  some p in input.parts
    #|  fact := {"part": p.key, "key": "type", "value": "Impact"}
    #|}
    #|
  // Non-rule scope METADATA blocks attached to a rule (document, package,
  // subpackages) and METADATA text inside string literals must NOT be counted.
  let non_rule_scope_and_literal =
    #|package okf.scopes
    #|import rego.v1
    #|
    #|# METADATA
    #|# scope: document
    #|# custom:
    #|#   okf:
    #|#     classifier: doc-scoped-ignored
    #|doc_scoped := []
    #|
    #|# METADATA
    #|# scope: package
    #|# custom:
    #|#   okf:
    #|#     classifier: pkg-scoped-ignored
    #|pkg_scoped := "# METADATA\n# custom:\n#   okf:\n#     classifier: in-string\n"
    #|
    #|# METADATA
    #|# scope: subpackages
    #|# custom:
    #|#   okf:
    #|#     classifier: subpkg-scoped-ignored
    #|subpkg_scoped := []
    #|
  let check_only_policy =
    #|package okf.checks
    #|# METADATA
    #|# custom:
    #|#   okf:
    #|#     rule: only-check
    #|deny contains f if { false; f := {} }
    #|
  // Valid Rego syntax with a compile error (unsafe variable `unbound_var`) still
  // counts its METADATA classifiers because counting parses AST without compiling.
  let compile_error_policy =
    #|package okf.unsafe
    #|# METADATA
    #|# custom:
    #|#   okf:
    #|#     classifier: unsafe-one
    #|c1 contains x if {
    #|  x := unbound_var
    #|}
    #|# METADATA
    #|# custom:
    #|#   okf:
    #|#     classifier: unsafe-two
    #|c2 contains x if {
    #|  x := another_unbound
    #|}
    #|
  let syntax_error_policy = "package broken\nrule := {{{"

  @expect.expect_all(s => {
    s.expect(@packs.count_rego_policy_classifiers(mixed_policy)).to_equal(2)
    s
    .expect(@packs.count_rego_policy_classifiers(non_rule_scope_and_literal))
    .to_equal(0)
    s
    .expect(@packs.count_rego_policy_classifiers(check_only_policy))
    .to_equal(0)
    s
    .expect(@packs.count_rego_policy_classifiers(compile_error_policy))
    .to_equal(2)
    s
    .expect(@packs.count_rego_policy_classifiers(syntax_error_policy))
    .to_equal(0)
    s.expect(@packs.count_rego_policy_classifiers("")).to_equal(0)
  })
}

///|
test "loader combines real standalone Rego and YAML pack metadata classifier counts" {
  let rego_one_classifier =
    #|package okf.one
    #|# METADATA
    #|# custom:
    #|#   okf:
    #|#     classifier: tag-one
    #|facts contains f if { some p in input.parts; f := {"part": p.key, "key": "k", "value": "v"} }
    #|
  let yaml_two_classifiers =
    #|pack: two
    #|classify:
    #|  - name: first
    #|    rego: "package a\nfacts := []\n"
    #|  - name: second
    #|    rego: { module: "package b\nfacts := []\n" }
    #|
  let read_paths : Array[String] = []
  let compile_paths : Array[String] = []
  let root_candidates : Array[@packs.CandidateSource] = []

  // 127 standalone policies (1 classifier each = 127 classifiers)
  for i in 0..<127 {
    root_candidates.push(
      loader_make_candidate(
        "rules/r-\{i}.rego",
        @packs.CandidateSourceKind::StandaloneRego,
        rego_one_classifier.length().to_int64(),
        rego_one_classifier,
        read_paths,
      ),
    )
  }
  // 1 YAML pack with 2 Rego classifiers -> 127 + 2 = 129 > 128 -> refused without compile
  root_candidates.push(
    loader_make_candidate(
      "packs/two.yaml",
      @packs.CandidateSourceKind::YamlPack,
      yaml_two_classifiers.length().to_int64(),
      yaml_two_classifiers,
      read_paths,
    ),
  )

  let result = @packs.load_plan_sources(
    @packs.PlanSourceCandidates(root=ReadOnlyArray::from_array(root_candidates)),
    (candidate, _layer, _text) => {
      let path = candidate.origin().to_string()
      compile_paths.push(path)
      Ok((path, loader_count(1)))
    },
  )

  @expect.expect(result.admitted.length()).to_equal(127)
  @expect.expect(result.refused.length()).to_equal(1)
  @expect.expect_all(s => {
    s.expect(read_paths.length()).to_equal(128)
    s.expect(compile_paths.length()).to_equal(127)
    s.expect(compile_paths.contains("packs/two.yaml")).to_be_false()
    s.expect(result.refused[0].origin.to_string()).to_equal("packs/two.yaml")
    s
    .expect(
      result.refused[0].refusal is TooManyRegoClassifiers(count=129, limit=128),
    )
    .to_be_true()
  })
}

///|
test "ADMIT-1 adversarial hardening: METADATA alias bomb, deep Rego/YAML nesting, and post-compile count cap" {
  // 1. YAML alias bomb ("Billion Laughs") inside # METADATA fails cleanly in linear time.
  let alias_bomb_rego =
    #|package p
    #|# METADATA
    #|# custom:
    #|#   a: &a [1,1,1,1,1,1,1,1,1,1]
    #|#   b: &b [*a,*a,*a,*a,*a,*a,*a,*a,*a,*a]
    #|#   c: &c [*b,*b,*b,*b,*b,*b,*b,*b,*b,*b]
    #|#   d: &d [*c,*c,*c,*c,*c,*c,*c,*c,*c,*c]
    #|#   e: &e [*d,*d,*d,*d,*d,*d,*d,*d,*d,*d]
    #|#   f: &f [*e,*e,*e,*e,*e,*e,*e,*e,*e,*e]
    #|#   g: &g [*f,*f,*f,*f,*f,*f,*f,*f,*f,*f]
    #|#   h: &h [*g,*g,*g,*g,*g,*g,*g,*g,*g,*g]
    #|#   i: &i [*h,*h,*h,*h,*h,*h,*h,*h,*h,*h]
    #|r := []
    #|
  let alias_policy_err : Result[@packs.RegoPolicy, @packs.PackError] = Ok(
    @packs.RegoPolicy(loader_origin("rules/bomb.rego"), alias_bomb_rego),
  ) catch {
    e => Err(e)
  }

  // 2. Deeply nested Rego (4,000 parens within 262 KiB) does not stack-overflow.
  let deep_rego_buf = StringBuilder(capacity=8100)
  deep_rego_buf.write_string("package deep\nr := ")
  for _ in 0..<4000 {
    deep_rego_buf.write_char('(')
  }
  deep_rego_buf.write_char('1')
  for _ in 0..<4000 {
    deep_rego_buf.write_char(')')
  }
  deep_rego_buf.write_char('\n')
  let deep_rego = deep_rego_buf.to_string()
  let deep_rego_err : Result[@packs.RegoPolicy, @packs.PackError] = Ok(
    @packs.RegoPolicy(loader_origin("rules/deep.rego"), deep_rego),
  ) catch {
    e => Err(e)
  }

  // 3. Deeply nested YAML (10,000 brackets within 262 KiB) does not stack-overflow.
  let deep_yaml_buf = StringBuilder(capacity=20100)
  for _ in 0..<10000 {
    deep_yaml_buf.write_char('[')
  }
  for _ in 0..<10000 {
    deep_yaml_buf.write_char(']')
  }
  let deep_yaml = deep_yaml_buf.to_string()
  let deep_yaml_err : Result[@packs.RulePack, @packs.PackError] = Ok(
    @packs.RulePack(loader_origin("packs/deep.yaml"), deep_yaml),
  ) catch {
    e => Err(e)
  }

  // 4. Post-compile classifier count cap: if compile reports more classifiers
  //    than pre-compile counting (pushing total > 128), load_plan_sources refuses it.
  let read_paths : Array[String] = []
  let base_127 = loader_rego_with_classifiers("okf.base", 127)
  let sneaky_zero = "package okf.sneaky\n"
  let cap_result = @packs.load_plan_sources(
    @packs.PlanSourceCandidates(root=[
      loader_make_candidate(
        "rules/base.rego",
        @packs.CandidateSourceKind::StandaloneRego,
        base_127.length().to_int64(),
        base_127,
        read_paths,
      ),
      loader_make_candidate(
        "rules/sneaky.rego",
        @packs.CandidateSourceKind::StandaloneRego,
        sneaky_zero.length().to_int64(),
        sneaky_zero,
        read_paths,
      ),
    ]),
    (candidate, _layer, _text) => {
      let path = candidate.origin().to_string()
      if path == "rules/base.rego" {
        Ok((path, loader_count(127)))
      } else {
        // Compiler claims 2 actual classifiers even though pre-compile count was 0.
        Ok((path, loader_count(2)))
      }
    },
  )

  @expect.expect_all(s => {
    s.expect(@packs.count_rego_policy_classifiers(alias_bomb_rego)).to_equal(0)
    s.expect(alias_policy_err is Err(_)).to_be_true()
    s.expect(@packs.count_rego_policy_classifiers(deep_rego)).to_equal(0)
    s.expect(deep_rego_err is Err(_)).to_be_true()
    s.expect(@packs.count_yaml_pack_rego_classifiers(deep_yaml)).to_equal(0)
    s.expect(deep_yaml_err is Err(_)).to_be_true()
    s.expect(cap_result.admitted.length()).to_equal(1)
    s.expect(cap_result.refused.length()).to_equal(1)
    s
    .expect(cap_result.refused[0].origin.to_string())
    .to_equal("rules/sneaky.rego")
    s
    .expect(
      cap_result.refused[0].refusal
      is TooManyRegoClassifiers(count=129, limit=128),
    )
    .to_be_true()
  })

  // 5. Exact YAML nesting depth boundary: 64 passes parse_tree, 65 fails.
  let make_yaml_depth = (depth : Int32) => {
    let buf = StringBuilder(capacity=depth * 2 + 64)
    buf.write_string(
      "pack: depth-test\nclassify:\n  - name: c\n    rego: \"package p\\nfacts := []\"\n    nested: ",
    )
    // Outer mapping (1) + classify seq (2) + rule mapping (3) + seqs.
    let seqs = depth - 3
    for _ in 0..<seqs {
      buf.write_char('[')
    }
    buf.write_char('1')
    for _ in 0..<seqs {
      buf.write_char(']')
    }
    buf.write_char('\n')
    buf.to_string()
  }
  // At depth 64: parse_tree succeeds -> count_yaml_pack_rego_classifiers finds 1 classifier.
  // At depth 65: parse_tree raises YamlError -> count_yaml_pack_rego_classifiers returns 0.
  @expect.expect_all(s => {
    s
    .expect(@packs.count_yaml_pack_rego_classifiers(make_yaml_depth(64)))
    .to_equal(1)
    s
    .expect(@packs.count_yaml_pack_rego_classifiers(make_yaml_depth(65)))
    .to_equal(0)
  })
}
