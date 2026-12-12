///|
let sample_sha40 : String = "1b9a565a75929469951b1a0e41ad7e5273023b37"

///|
let sample_sha64 : String = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"

///|
let other_sha40 : String = "2222222222222222222222222222222222222222"

///|
fn test_tool() -> @extension.Tool raise {
  @extension.Tool(
    "moonrockz/mission-control-tools",
    @contracts.Version("0.4.0"),
  )
}

///|
fn manifest_err(yaml : String) -> ManifestError? {
  try {
    ignore(parse_manifest(yaml))
    None
  } catch {
    err => Some(err)
  }
}

///|
test "parse_manifest accepts valid format 1 manifest with all five statuses, wave, modules, and many-to-one target" {
  let yaml =
    #|format: 1
    #|source:
    #|  repository: https://github.com/moonrockz/eventing
    #|  tag: v0.5.0
    #|  commit: 1b9a565a75929469951b1a0e41ad7e5273023b37
    #|capabilities:
    #|  - source: event-primitives
    #|    target: event-primitives
    #|    status: ported
    #|    wave: A
    #|    modules:
    #|      - eventing-core
    #|    note: Mapped to eventing-core (Wave A).
    #|  - source: storage/jsonl
    #|    target: storage/jsonl
    #|    status: partial
    #|    wave: B
    #|    modules:
    #|      - eventing-store
    #|      - eventing-jsonl
    #|    note: Missing snapshot compaction.
    #|  - source: storage/jsonl-extra
    #|    target: storage/jsonl
    #|    status: ported
    #|  - source: projections
    #|    status: in-progress
    #|  - source: sqlite-store
    #|    status: not-started
    #|  - source: moonbit-ffi
    #|    status: out-of-scope
    #|    note: MoonBit-only native FFI binding.
    #|
  let manifest = parse_manifest(yaml)
  assert_eq(manifest.format().value(), 1)
  assert_eq(
    manifest.source().repository().text(),
    "https://github.com/moonrockz/eventing",
  )
  assert_eq(manifest.source().tag().map(t => t.text()), Some("v0.5.0"))
  assert_eq(manifest.source().commit().text(), sample_sha40)
  assert_eq(manifest.capabilities().length(), 6)
  assert_eq(manifest.capabilities()[0].wave().map(w => w.text()), Some("A"))
  assert_eq(
    manifest.capabilities()[0].modules().iter().map(m => m.text()).collect(),
    ["eventing-core"],
  )
  assert_eq(
    manifest.capabilities()[1].modules().iter().map(m => m.text()).collect(),
    ["eventing-store", "eventing-jsonl"],
  )
  // Many-to-one target mapping deduplicates required_targets
  assert_eq(manifest.required_targets().iter().map(c => c.text()).collect(), [
    "event-primitives", "storage/jsonl",
  ])
  let counts = ParityCounts::of(manifest)
  assert_eq(counts.total(), 6)
  assert_eq(counts.ported(), 2)
  assert_eq(counts.partial(), 1)
  assert_eq(counts.in_progress(), 1)
  assert_eq(counts.not_started(), 1)
  assert_eq(counts.out_of_scope(), 1)
}

///|
test "parse_manifest accepts 64-character SHA-256 commit pin and quoted tag '1.0'" {
  let yaml =
    #|format: 1
    #|source:
    #|  repository: https://github.com/example/repo
    #|  tag: "1.0"
    #|  commit: 0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef
    #|capabilities: []
    #|
  let manifest = parse_manifest(yaml)
  assert_eq(manifest.source().tag().map(t => t.text()), Some("1.0"))
  assert_eq(manifest.source().commit().text(), sample_sha64)
  assert_eq(manifest.capabilities().length(), 0)
}

///|
test "parse_manifest rejects unquoted non-string scalars with quoting hint" {
  let cases : Array[(String, String)] = [
    (
      (
        #|format: 1
        #|source:
        #|  repository: https://github.com/example/repo
        #|  tag: 1.0
        #|  commit: 1b9a565a75929469951b1a0e41ad7e5273023b37
        #|capabilities: []
      ),
      "source.tag",
    ),
    (
      (
        #|format: 1
        #|source:
        #|  repository: https://github.com/example/repo
        #|  tag: true
        #|  commit: 1b9a565a75929469951b1a0e41ad7e5273023b37
        #|capabilities: []
      ),
      "source.tag",
    ),
    (
      (
        #|format: 1
        #|source:
        #|  repository: https://github.com/example/repo
        #|  tag: null
        #|  commit: 1b9a565a75929469951b1a0e41ad7e5273023b37
        #|capabilities: []
      ),
      "source.tag",
    ),
    (
      (
        #|format: 1
        #|source:
        #|  repository: https://github.com/example/repo
        #|  commit: 1b9a565a75929469951b1a0e41ad7e5273023b37
        #|capabilities:
        #|  - source: event-primitives
        #|    status: not-started
        #|    wave: 1
      ),
      "capabilities[0].wave",
    ),
    (
      (
        #|format: 1
        #|source:
        #|  repository: https://github.com/example/repo
        #|  commit: 1b9a565a75929469951b1a0e41ad7e5273023b37
        #|capabilities:
        #|  - source: event-primitives
        #|    status: not-started
        #|    modules:
        #|      - 123
      ),
      "capabilities[0].modules[0]",
    ),
  ]
  for case in cases {
    let (yaml, expected_field) = case
    match manifest_err(yaml) {
      Some(ExpectedString(field~) as err) => {
        assert_eq(field, expected_field)
        assert_true(err.message().contains("quote"), msg=err.message())
      }
      other => {
        let got = other.map(ManifestError::message).unwrap_or("none")
        fail("expected ExpectedString(\{expected_field}), got \{got}")
      }
    }
  }
}

///|
test "parse_manifest enforces commit SHA, status invariants, duplicates, and unknown keys" {
  // Mutable branch pin rejected
  assert_eq(
    manifest_err(
      (
        #|format: 1
        #|source:
        #|  repository: https://github.com/example/repo
        #|  commit: main
        #|capabilities: []
      ),
    ),
    Some(InvalidCommitSha("main")),
  )
  // Uppercase SHA rejected
  let upper_sha = "1B9A565A75929469951B1A0E41AD7E5273023B37"
  assert_eq(
    manifest_err(
      "format: 1\nsource:\n  repository: https://example.com/r\n  commit: \{upper_sha}\ncapabilities: []\n",
    ),
    Some(InvalidCommitSha(upper_sha)),
  )
  // 39-char and 41-char SHAs rejected
  let sha39 = "1b9a565a75929469951b1a0e41ad7e5273023b3"
  let sha41 = "1b9a565a75929469951b1a0e41ad7e5273023b370"
  assert_true(
    manifest_err(
      "format: 1\nsource:\n  repository: https://example.com/r\n  commit: \{sha39}\ncapabilities: []\n",
    )
    is Some(InvalidCommitSha(_)),
  )
  assert_true(
    manifest_err(
      "format: 1\nsource:\n  repository: https://example.com/r\n  commit: \{sha41}\ncapabilities: []\n",
    )
    is Some(InvalidCommitSha(_)),
  )
  // Duplicate source capability rejected
  assert_eq(
    manifest_err(
      (
        #|format: 1
        #|source:
        #|  repository: https://example.com/r
        #|  commit: 1b9a565a75929469951b1a0e41ad7e5273023b37
        #|capabilities:
        #|  - source: event-primitives
        #|    status: not-started
        #|  - source: event-primitives
        #|    status: in-progress
      ),
    ),
    Some(DuplicateCapability(CapabilityId("event-primitives"))),
  )
  // Ported without target rejected
  assert_eq(
    manifest_err(
      (
        #|format: 1
        #|source:
        #|  repository: https://example.com/r
        #|  commit: 1b9a565a75929469951b1a0e41ad7e5273023b37
        #|capabilities:
        #|  - source: event-primitives
        #|    status: ported
      ),
    ),
    Some(
      MissingTarget(source=CapabilityId("event-primitives"), status="ported"),
    ),
  )
  // Partial without target rejected
  assert_eq(
    manifest_err(
      (
        #|format: 1
        #|source:
        #|  repository: https://example.com/r
        #|  commit: 1b9a565a75929469951b1a0e41ad7e5273023b37
        #|capabilities:
        #|  - source: event-primitives
        #|    status: partial
        #|    note: Half done
      ),
    ),
    Some(
      MissingTarget(source=CapabilityId("event-primitives"), status="partial"),
    ),
  )
  // Partial without note or with blank note rejected
  for note_line in ["", "    note: \"   \"\n"] {
    assert_eq(
      manifest_err(
        "format: 1\nsource:\n  repository: https://example.com/r\n  commit: \{sample_sha40}\ncapabilities:\n  - source: event-primitives\n    target: event-primitives\n    status: partial\n\{note_line}",
      ),
      Some(
        MissingNote(source=CapabilityId("event-primitives"), status="partial"),
      ),
    )
  }
  // Out-of-scope without note rejected
  assert_eq(
    manifest_err(
      (
        #|format: 1
        #|source:
        #|  repository: https://example.com/r
        #|  commit: 1b9a565a75929469951b1a0e41ad7e5273023b37
        #|capabilities:
        #|  - source: moonbit-ffi
        #|    status: out-of-scope
      ),
    ),
    Some(MissingNote(source=CapabilityId("moonbit-ffi"), status="out-of-scope")),
  )
  // Unknown keys at top level, source, and capability rejected
  assert_eq(
    manifest_err(
      (
        #|format: 1
        #|upstream: foo
        #|source:
        #|  repository: https://example.com/r
        #|  commit: 1b9a565a75929469951b1a0e41ad7e5273023b37
        #|capabilities: []
      ),
    ),
    Some(UnknownKey(section="root", key="upstream")),
  )
  assert_eq(
    manifest_err(
      (
        #|format: 1
        #|source:
        #|  repository: https://example.com/r
        #|  branch: main
        #|  commit: 1b9a565a75929469951b1a0e41ad7e5273023b37
        #|capabilities: []
      ),
    ),
    Some(UnknownKey(section="source", key="branch")),
  )
  assert_eq(
    manifest_err(
      (
        #|format: 1
        #|source:
        #|  repository: https://example.com/r
        #|  commit: 1b9a565a75929469951b1a0e41ad7e5273023b37
        #|capabilities:
        #|  - source: a
        #|    status: not-started
        #|    extra: nope
      ),
    ),
    Some(UnknownKey(section="capabilities[0]", key="extra")),
  )
  // Empty modules list rejected
  assert_eq(
    manifest_err(
      (
        #|format: 1
        #|source:
        #|  repository: https://example.com/r
        #|  commit: 1b9a565a75929469951b1a0e41ad7e5273023b37
        #|capabilities:
        #|  - source: a
        #|    status: not-started
        #|    modules: []
      ),
    ),
    Some(EmptyModulesList(source=CapabilityId("a"))),
  )
  // Unsupported format rejected
  assert_eq(
    manifest_err(
      (
        #|format: 2
        #|source:
        #|  repository: https://example.com/r
        #|  commit: 1b9a565a75929469951b1a0e41ad7e5273023b37
        #|capabilities: []
      ),
    ),
    Some(UnsupportedFormat(2L)),
  )
}

///|
test "CapabilityId and ManifestPath smart constructors validate boundaries" {
  assert_eq(CapabilityId("a").spec_relative_path(), "openspec/specs/a/spec.md")
  assert_eq(CapabilityId("tooling/software-factory").segments(), [
    "tooling", "software-factory",
  ])
  for
    bad in [
      "", "/a", "a/", "a//b", ".", "..", "a/./b", "a/../b", "a\\b", "C:a", "a\u{0}b",
      "a\nb",
    ] {
    let ok = try {
      ignore(CapabilityId(bad))
      true
    } catch {
      InvalidCapabilityId(_) => false
      _ => true
    }
    assert_false(ok, msg="CapabilityId should reject \{bad}")
  }

  assert_eq(ManifestPath::default().text(), "openspec/port.yaml")
  assert_eq(ManifestPath("custom/port.yaml").segments(), ["custom", "port.yaml"])
  for
    bad in [
      "", "/etc/passwd", "openspec/port.yaml/", "../outside.yaml", "a/../b.yaml",
      "a/./b.yaml", "a\\b.yaml", "C:port.yaml", ".git/config", "a/.GIT/x", "a\nb.yaml",
    ] {
    let ok = try {
      ignore(ManifestPath(bad))
      true
    } catch {
      InvalidManifestPath(_) => false
      _ => true
    }
    assert_false(ok, msg="ManifestPath should reject \{bad}")
  }
}

///|
test "parse_ls_tree_capabilities_z and parse_diff_paths_z handle NUL records and ignore non-spec files" {
  let raw_tree = "openspec/specs/.gitkeep\u{0}openspec/specs/spec.md\u{0}openspec/specs/storage/jsonl/spec.md\u{0}openspec/specs/event-primitives/spec.md\u{0}openspec/specs/event-primitives/design.md\u{0}"
  let caps = parse_ls_tree_capabilities_z(raw_tree)
  assert_eq(caps.iter().map(c => c.text()).collect(), [
    "event-primitives", "storage/jsonl",
  ])

  let raw_diff = "openspec/specs/.gitkeep\u{0}openspec/specs/event-primitives/design.md\u{0}openspec/specs/storage/jsonl/spec.md\u{0}"
  assert_eq(parse_diff_paths_z(raw_diff).iter().collect(), [
    "openspec/specs/.gitkeep", "openspec/specs/event-primitives/design.md", "openspec/specs/storage/jsonl/spec.md",
  ])
}

///|
test "classify_drift resolves longest prefix from two-set union and ignores non-capability files" {
  let pinned : ReadOnlyArray[CapabilityId] = ReadOnlyArray::from_array([
    CapabilityId("a"),
    CapabilityId("removed"),
    CapabilityId("storage"),
    CapabilityId("storage/jsonl"),
  ])
  let compared : ReadOnlyArray[CapabilityId] = ReadOnlyArray::from_array([
    CapabilityId("a"),
    CapabilityId("added-cap"),
    CapabilityId("storage"),
    CapabilityId("storage/jsonl"),
  ])
  let changed : ReadOnlyArray[String] = ReadOnlyArray::from_array([
    // Adding a/design.md to existing capability `a` is Modified, NOT Added
    "openspec/specs/a/design.md",
    // Nested longest-prefix match picks storage/jsonl, not storage
     "openspec/specs/storage/jsonl/spec.md",
    // Capability removed from compared_caps is Deleted
     "openspec/specs/removed/spec.md",
    // Capability added in compared_caps is Added
     "openspec/specs/added-cap/spec.md",
    // Non-capability files ignored
     "openspec/specs/.gitkeep", "openspec/specs/orphan-folder/notes.md", "apps/main.mbt",
  ])
  let drift = classify_drift(pinned, compared, changed)
  assert_eq(
    drift.iter().map(d => (d.capability().text(), d.change())).collect(),
    [
      ("a", Modified),
      ("added-cap", Added),
      ("removed", Deleted),
      ("storage/jsonl", Modified),
    ],
  )
}

///|
test "evaluate_status, evaluate_check, compare-equals-pin note, and exact JSON output" {
  let manifest = parse_manifest(
    (
      #|format: 1
      #|source:
      #|  repository: https://github.com/moonrockz/eventing
      #|  tag: v0.5.0
      #|  commit: 1b9a565a75929469951b1a0e41ad7e5273023b37
      #|capabilities:
      #|  - source: z-cap
      #|    status: not-started
      #|  - source: a-cap
      #|    target: a-cap
      #|    status: ported
      #|    wave: A
      #|    modules:
      #|      - mod-a
      #|    note: Done.
    ),
  )

  // Offline status with present target spec
  let status_ok = evaluate_status(
    repository="/repo",
    manifest_path=ManifestPath::default(),
    manifest~,
    present_target_specs=ReadOnlyArray::from_array([CapabilityId("a-cap")]),
  )
  assert_true(status_ok.ok())
  let status_text = render_text(status_ok)
  assert_true(status_text.contains("total: 2"), msg=status_text)
  assert_true(status_text.contains("ported: 1"), msg=status_text)
  assert_true(status_text.contains("not_started: 1"), msg=status_text)

  // Compare equal to pin -> ok=true, equals_pin=true, informational note
  let eq_info = CompareInfo(
    rev=CompareRef("HEAD"),
    commit=CommitSha(sample_sha40),
    pinned=CommitSha(sample_sha40),
  )
  assert_true(eq_info.equals_pin())
  let check_eq = evaluate_check(
    repository="/repo",
    manifest_path=ManifestPath::default(),
    manifest~,
    present_target_specs=ReadOnlyArray::from_array([CapabilityId("a-cap")]),
    pinned_source_caps=ReadOnlyArray::from_array([
      CapabilityId("a-cap"),
      CapabilityId("z-cap"),
    ]),
    compare=Some(
      CompareSnapshot(
        info=eq_info,
        compared_caps=ReadOnlyArray::from_array([]),
        changed_paths=ReadOnlyArray::from_array([]),
      ),
    ),
  )
  assert_true(check_eq.ok())
  assert_true(
    render_text(check_eq).contains("compared commit equals pinned commit"),
  )

  // Exact JSON contract check with all four problem codes sorted by (code, capability)
  let check_fail = evaluate_check(
    repository="/repo",
    manifest_path=ManifestPath::default(),
    manifest~,
    present_target_specs=ReadOnlyArray::from_array([]),
    pinned_source_caps=ReadOnlyArray::from_array([
      CapabilityId("a-cap"),
      CapabilityId("unmapped-cap"),
    ]),
    compare=Some(
      CompareSnapshot(
        info=CompareInfo(
          rev=CompareRef("origin/main"),
          commit=CommitSha(other_sha40),
          pinned=CommitSha(sample_sha40),
        ),
        compared_caps=ReadOnlyArray::from_array([
          CapabilityId("a-cap"),
          CapabilityId("unmapped-cap"),
        ]),
        changed_paths=ReadOnlyArray::from_array(["openspec/specs/a-cap/spec.md"]),
      ),
    ),
  )
  assert_false(check_fail.ok())
  assert_eq(
    check_fail
    .problems()
    .iter()
    .map(p => (p.code(), p.capability().text()))
    .collect(),
    [
      ("missing-target-spec", "a-cap"),
      ("source-drift", "a-cap"),
      ("unknown-source-capability", "z-cap"),
      ("unmapped-source-capability", "unmapped-cap"),
    ],
  )
  let json_line = render_json(check_fail, test_tool()).stringify()
  assert_eq(
    json_line, "{\"tool\":\"mission-control-tools\",\"version\":\"0.4.0\",\"command\":\"port check\",\"repository\":\"/repo\",\"manifest\":\"openspec/port.yaml\",\"ok\":false,\"source\":{\"repository\":\"https://github.com/moonrockz/eventing\",\"tag\":\"v0.5.0\",\"commit\":\"1b9a565a75929469951b1a0e41ad7e5273023b37\"},\"compare\":{\"ref\":\"origin/main\",\"commit\":\"2222222222222222222222222222222222222222\",\"equals_pin\":false},\"counts\":{\"total\":2,\"ported\":1,\"partial\":0,\"in_progress\":0,\"not_started\":1,\"out_of_scope\":0},\"capabilities\":[{\"source\":\"a-cap\",\"target\":\"a-cap\",\"status\":\"ported\",\"wave\":\"A\",\"modules\":[\"mod-a\"],\"note\":\"Done.\"},{\"source\":\"z-cap\",\"target\":null,\"status\":\"not-started\",\"wave\":null,\"modules\":[],\"note\":null}],\"drift\":[{\"capability\":\"a-cap\",\"change\":\"modified\"}],\"problems\":[{\"code\":\"missing-target-spec\",\"capability\":\"a-cap\",\"message\":\"missing target spec openspec/specs/a-cap/spec.md for capability 'a-cap'\"},{\"code\":\"source-drift\",\"capability\":\"a-cap\",\"message\":\"source drift: capability 'a-cap' modified after pinned commit\"},{\"code\":\"unknown-source-capability\",\"capability\":\"z-cap\",\"message\":\"unknown source capability 'z-cap' not found at pinned commit\"},{\"code\":\"unmapped-source-capability\",\"capability\":\"unmapped-cap\",\"message\":\"unmapped source capability 'unmapped-cap' at pinned commit\"}]}",
  )
}

///|
test "PortStatusOptions and PortCheckOptions parse valid args and reject usage errors" {
  let st = PortStatusOptions::parse(
    ["--repo", "/tmp/r", "--manifest", "custom.yaml", "--json"][:],
  )
  assert_eq(st.repo().text(), "/tmp/r")
  assert_eq(st.manifest().text(), "custom.yaml")
  assert_eq(st.form(), JsonForm)

  let chk = PortCheckOptions::parse(
    ["--source", "../src", "--compare", "origin/main", "--json"][:],
  )
  assert_eq(chk.source().text(), "../src")
  assert_eq(chk.compare().map(c => c.text()), Some("origin/main"))
  assert_eq(chk.repo().text(), ".")
  assert_eq(chk.manifest().text(), "openspec/port.yaml")
  assert_eq(chk.form(), JsonForm)

  // Missing --source on port check
  let missing_src = try {
    ignore(PortCheckOptions::parse(["--json"][:]))
    None
  } catch {
    err => Some(err)
  }
  assert_eq(missing_src, Some(MissingRequiredOption("--source")))

  // --compare starting with '-' rejected
  let bad_cmp = try {
    ignore(
      PortCheckOptions::parse(
        ["--source", "../src", "--compare", "--exec=evil"][:],
      ),
    )
    None
  } catch {
    err => Some(err)
  }
  assert_eq(bad_cmp, Some(InvalidCompareRef("--exec=evil")))

  // Escaping --manifest rejected
  let bad_manifest = try {
    ignore(PortStatusOptions::parse(["--manifest", "../outside.yaml"][:]))
    None
  } catch {
    err => Some(err)
  }
  assert_eq(bad_manifest, Some(InvalidManifestPath("../outside.yaml")))
}
