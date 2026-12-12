// Property-based laws of the pure core of `mission-control-tools port`
// (`moonrockz/mission-control-tools/port`), on wasm and native:
// count conservation, manifest entry order-independence, drift kind determined
// solely by `(in_pinned, in_compared)` membership, zero-drift idempotence,
// unmapped-capability completeness, and JSON key-order / problem-sort stability.

///|
let cap_pool : ReadOnlyArray[String] = [
  "event-primitives", "projections", "snapshots", "storage", "storage/jsonl", "storage/sqlite",
  "testing-kits", "tooling/software-factory",
]

///|
let file_names : ReadOnlyArray[String] = [
  "spec.md", "design.md", "notes.md", "examples/a.txt",
]

///|
let sample_pin_sha : String = "1b9a565a75929469951b1a0e41ad7e5273023b37"

///|
let sample_compare_sha : String = "2222222222222222222222222222222222222222"

///|
fn pick(word : UInt32, modulo : Int32) -> Int32 {
  (word % modulo.reinterpret_as_uint()).reinterpret_as_int()
}

///|
fn next_word(state : @quickcheck.RandomState) -> UInt32 {
  @quickcheck.Arbitrary::arbitrary(0, state)
}

///|
/// Generated capability entry guaranteed valid by construction.
#derive(Debug)
priv struct GenEntry {
  source_idx : Int32
  target_idx : Int32
  status_code : Int32
  has_wave : Bool
  module_count : Int32
}

///|
impl @quickcheck.Arbitrary for GenEntry with fn arbitrary(_size, state) {
  {
    source_idx: pick(next_word(state), cap_pool.length()),
    target_idx: pick(next_word(state), cap_pool.length()),
    status_code: pick(next_word(state), 5),
    has_wave: pick(next_word(state), 2) == 0,
    module_count: pick(next_word(state), 3),
  }
}

///|
impl @shrink.Shrink for GenEntry with fn shrink(self) {
  let out : Array[GenEntry] = []
  if self.source_idx > 0 {
    out.push({ ..self, source_idx: 0, })
  }
  if self.status_code > 0 {
    out.push({ ..self, status_code: 0, })
  }
  if self.module_count > 0 {
    out.push({ ..self, module_count: 0, })
  }
  out.iter()
}

///|
/// Valid manifest input with unique `source_idx` values.
#derive(Debug)
priv struct GenManifest {
  entries : Array[GenEntry]
  present_target_mask : UInt32
  pinned_mask : UInt32
  compared_mask : UInt32
  changed_indices : Array[(Int32, Int32)]
}

///|
impl @quickcheck.Arbitrary for GenManifest with fn arbitrary(size, state) {
  let raw_entries : Array[GenEntry] = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  let seen : Map[Int32, Bool] = Map([])
  let entries : Array[GenEntry] = []
  for entry in raw_entries {
    if !seen.contains(entry.source_idx) {
      seen[entry.source_idx] = true
      entries.push(entry)
    }
  }
  let change_count = pick(next_word(state), 10)
  let changed_indices : Array[(Int32, Int32)] = []
  for _ in 0..<change_count {
    let cap_i = pick(next_word(state), cap_pool.length() + 2)
    let file_i = pick(next_word(state), file_names.length())
    changed_indices.push((cap_i, file_i))
  }
  {
    entries,
    present_target_mask: next_word(state),
    pinned_mask: next_word(state),
    compared_mask: next_word(state),
    changed_indices,
  }
}

///|
impl @shrink.Shrink for GenManifest with fn shrink(self) {
  let out : Array[GenManifest] = []
  if self.entries.length() > 1 {
    out.push({
      ..self,
      entries: self.entries[:self.entries.length() - 1].to_owned(),
    })
  }
  for i, entry in self.entries {
    for shrunk in @shrink.Shrink::shrink(entry) {
      let mut conflict = false
      for j, other in self.entries {
        if j != i && other.source_idx == shrunk.source_idx {
          conflict = true
          break
        }
      }
      if !conflict {
        let copy = self.entries.copy()
        copy[i] = shrunk
        out.push({ ..self, entries: copy, })
      }
    }
  }
  if !self.changed_indices.is_empty() {
    out.push({
      ..self,
      changed_indices: self.changed_indices[:self.changed_indices.length() - 1].to_owned(),
    })
  }
  out.iter()
}

///|
fn cap_from_pool(idx : Int32) -> @port.CapabilityId raise {
  @port.CapabilityId(cap_pool[idx])
}

///|
fn build_entry(g : GenEntry) -> @port.ParityEntry raise {
  let source = cap_from_pool(g.source_idx)
  let target = cap_from_pool(g.target_idx)
  let status : @port.ParityStatus = match g.status_code {
    0 => NotStarted(target=None, note=None)
    1 => InProgress(target=Some(target), note=Some("Working on it."))
    2 => Ported(target~, note=None)
    3 => Partial(target~, note=@port.NonEmptyNote("Remaining edge cases."))
    _ => OutOfScope(target=None, note=@port.NonEmptyNote("Not applicable."))
  }
  let wave : @port.WaveLabel? = if g.has_wave {
    Some(@port.WaveLabel("Wave A"))
  } else {
    None
  }
  let modules_arr : Array[@port.ModuleName] = []
  for i in 0..<g.module_count {
    modules_arr.push(@port.ModuleName("mod-\{i}"))
  }
  @port.ParityEntry(
    source~,
    status~,
    wave~,
    modules=ReadOnlyArray::from_array(modules_arr),
  )
}

///|
fn build_manifest(entries : Array[GenEntry]) -> @port.PortManifest raise {
  let built : Array[@port.ParityEntry] = []
  for e in entries {
    built.push(build_entry(e))
  }
  let pin = @port.SourcePin(
    repository=@port.SourceRepository("https://github.com/example/source"),
    tag=Some(@port.SourceTag("v1.0.0")),
    commit=@port.CommitSha(sample_pin_sha),
  )
  @port.PortManifest(
    format=@port.PortFormat::v1(),
    source=pin,
    capabilities=ReadOnlyArray::from_array(built),
  )
}

///|
fn caps_from_mask(mask : UInt32) -> ReadOnlyArray[@port.CapabilityId] raise {
  let out : Array[@port.CapabilityId] = []
  for i in 0..<cap_pool.length() {
    if ((mask >> i) & 1U) != 0U {
      out.push(cap_from_pool(i))
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
fn paths_from_indices(indices : Array[(Int32, Int32)]) -> ReadOnlyArray[String] {
  let out : Array[String] = []
  for pair in indices {
    let (cap_i, file_i) = pair
    if cap_i < cap_pool.length() {
      out.push("openspec/specs/\{cap_pool[cap_i]}/\{file_names[file_i]}")
    } else if cap_i == cap_pool.length() {
      out.push("openspec/specs/.gitkeep")
    } else {
      out.push("openspec/specs/unlisted/notes.md")
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
fn law_tool() -> @extension.Tool raise {
  @extension.Tool(
    "moonrockz/mission-control-tools",
    @contracts.Version("0.4.0"),
  )
}

///|
test "law: count conservation holds for every manifest" {
  @expect.for_all(
    (gm : GenManifest) => {
      let manifest = build_manifest(gm.entries)
      let counts = @port.ParityCounts::of(manifest)
      let sum = counts.ported() +
        counts.partial() +
        counts.in_progress() +
        counts.not_started() +
        counts.out_of_scope()
      @expect.expect_all(s => {
        s.expect(counts.total()).to_equal(sum)
        s.expect(counts.total()).to_equal(manifest.capabilities().length())
      })
    },
    count=250U,
    max_size=12U,
    seed=0x90_47_00_01UL,
  )
}

///|
test "law: evaluation and rendering are independent of manifest entry order" {
  let tool = law_tool()
  @expect.for_all(
    (gm : GenManifest) => {
      let manifest_fwd = build_manifest(gm.entries)
      let rev = gm.entries.copy()
      rev.rev_in_place()
      let manifest_rev = build_manifest(rev)
      let present = caps_from_mask(gm.present_target_mask)
      let pinned = caps_from_mask(gm.pinned_mask)
      let compared = caps_from_mask(gm.compared_mask)
      let changed = paths_from_indices(gm.changed_indices)
      let cmp = @port.CompareSnapshot(
        info=@port.CompareInfo(
          rev=@port.CompareRef("origin/main"),
          commit=@port.CommitSha(sample_compare_sha),
          pinned=@port.CommitSha(sample_pin_sha),
        ),
        compared_caps=compared,
        changed_paths=changed,
      )
      let rep_fwd = @port.evaluate_check(
        repository="/repo",
        manifest_path=@port.ManifestPath::default(),
        manifest=manifest_fwd,
        present_target_specs=present,
        pinned_source_caps=pinned,
        compare=Some(cmp),
      )
      let rep_rev = @port.evaluate_check(
        repository="/repo",
        manifest_path=@port.ManifestPath::default(),
        manifest=manifest_rev,
        present_target_specs=present,
        pinned_source_caps=pinned,
        compare=Some(cmp),
      )
      @expect.expect_all(s => {
        s.expect(rep_fwd).to_equal(rep_rev)
        s
        .expect(@port.render_text(rep_fwd))
        .to_equal(@port.render_text(rep_rev))
        s
        .expect(@port.render_json(rep_fwd, tool).stringify())
        .to_equal(@port.render_json(rep_rev, tool).stringify())
      })
    },
    count=200U,
    max_size=12U,
    seed=0x90_47_00_02UL,
  )
}

///|
/// Independent reference oracle for `classify_drift`: for every changed path under
/// `openspec/specs/`, pick the longest matching capability from `pinned ∪ compared` and classify
/// its drift kind solely by set membership.
fn reference_drift(
  pinned : ReadOnlyArray[@port.CapabilityId],
  compared : ReadOnlyArray[@port.CapabilityId],
  changed : ReadOnlyArray[String],
) -> Array[(String, @port.DriftKind)] {
  let pinned_names = pinned.iter().map(c => c.text()).collect()
  let compared_names = compared.iter().map(c => c.text()).collect()
  let all_names : Array[String] = []
  for name in pinned_names {
    if !all_names.contains(name) {
      all_names.push(name)
    }
  }
  for name in compared_names {
    if !all_names.contains(name) {
      all_names.push(name)
    }
  }
  let matched : Array[String] = []
  for raw in changed {
    guard raw.has_prefix("openspec/specs/") else { continue }
    let rel = raw[15:].to_owned()
    let mut best : String? = None
    for name in all_names {
      if rel.has_prefix("\{name}/") {
        match best {
          None => best = Some(name)
          Some(prev) => if name.length() > prev.length() { best = Some(name) }
        }
      }
    }
    if best is Some(cap) && !matched.contains(cap) {
      matched.push(cap)
    }
  }
  matched.sort_by((a, b) => a.lexical_compare(b))
  matched.map(name => {
    let kind : @port.DriftKind = match
      (pinned_names.contains(name), compared_names.contains(name)) {
      (false, true) => Added
      (true, false) => Deleted
      _ => Modified
    }
    (name, kind)
  })
}

///|
test "law: drift matches longest-prefix two-set reference oracle and set-membership kind" {
  @expect.for_all(
    (gm : GenManifest) => {
      let pinned = caps_from_mask(gm.pinned_mask)
      let compared = caps_from_mask(gm.compared_mask)
      let changed = paths_from_indices(gm.changed_indices)
      let drift = @port.classify_drift(pinned, compared, changed)
      let actual = drift
        .iter()
        .map(e => (e.capability().text(), e.change()))
        .collect()
      let expected = reference_drift(pinned, compared, changed)
      @expect.expect_all(s => {
        s.expect(actual).to_equal(expected)
        for i, entry in drift {
          if i > 0 {
            s
            .expect(
              drift[i - 1].capability().lexical_compare(entry.capability()) < 0,
              label=entry.capability().text(),
            )
            .to_equal(true)
          }
        }
      })
    },
    count=300U,
    max_size=12U,
    seed=0x90_47_00_03UL,
  )
}

///|
test "law: zero-drift idempotence holds for empty diff and for compare equal to pin" {
  @expect.for_all(
    (gm : GenManifest) => {
      let manifest = build_manifest(gm.entries)
      let present = caps_from_mask(gm.present_target_mask)
      let pinned = caps_from_mask(gm.pinned_mask)
      let compared = caps_from_mask(gm.compared_mask)
      let empty_drift = @port.classify_drift(
        pinned,
        compared,
        ReadOnlyArray::from_array([]),
      )
      let eq_report = @port.evaluate_check(
        repository="/repo",
        manifest_path=@port.ManifestPath::default(),
        manifest~,
        present_target_specs=present,
        pinned_source_caps=pinned,
        compare=Some(
          @port.CompareSnapshot(
            info=@port.CompareInfo(
              rev=@port.CompareRef("HEAD"),
              commit=@port.CommitSha(sample_pin_sha),
              pinned=@port.CommitSha(sample_pin_sha),
            ),
            compared_caps=compared,
            changed_paths=paths_from_indices(gm.changed_indices),
          ),
        ),
      )
      @expect.expect_all(s => {
        s.expect(empty_drift.length()).to_equal(0)
        s.expect(eq_report.drift().length()).to_equal(0)
        s
        .expect(
          eq_report.problems().iter().any(p => p.code() == "source-drift"),
        )
        .to_equal(false)
      })
    },
    count=200U,
    max_size=12U,
    seed=0x90_47_00_04UL,
  )
}

///|
test "law: every unmapped pinned capability and every unknown mapped capability fails check" {
  @expect.for_all(
    (gm : GenManifest) => {
      let manifest = build_manifest(gm.entries)
      let present = caps_from_mask(gm.present_target_mask)
      let pinned = caps_from_mask(gm.pinned_mask)
      let report = @port.evaluate_check(
        repository="/repo",
        manifest_path=@port.ManifestPath::default(),
        manifest~,
        present_target_specs=present,
        pinned_source_caps=pinned,
      )
      let mapped_names = manifest
        .capabilities()
        .iter()
        .map(e => e.source().text())
        .collect()
      let pinned_names = pinned.iter().map(c => c.text()).collect()
      let expected_unmapped = pinned_names.filter(n => !mapped_names.contains(n))
      let expected_unknown = mapped_names.filter(n => !pinned_names.contains(n))
      expected_unmapped.sort_by((a, b) => a.lexical_compare(b))
      expected_unknown.sort_by((a, b) => a.lexical_compare(b))
      let actual_unmapped = report
        .problems()
        .iter()
        .filter(p => p.code() == "unmapped-source-capability")
        .map(p => p.capability().text())
        .collect()
      let actual_unknown = report
        .problems()
        .iter()
        .filter(p => p.code() == "unknown-source-capability")
        .map(p => p.capability().text())
        .collect()
      @expect.expect_all(s => {
        s.expect(actual_unmapped).to_equal(expected_unmapped)
        s.expect(actual_unknown).to_equal(expected_unknown)
        if !expected_unmapped.is_empty() || !expected_unknown.is_empty() {
          s.expect(report.ok()).to_equal(false)
        }
      })
    },
    count=250U,
    max_size=12U,
    seed=0x90_47_00_05UL,
  )
}

///|
test "law: JSON preserves fixed key order, single-line format, and canonical problem sorting" {
  let tool = law_tool()
  let expected_keys : Array[String] = [
    "tool", "version", "command", "repository", "manifest", "ok", "source", "compare",
    "counts", "capabilities", "drift", "problems",
  ]
  @expect.for_all(
    (gm : GenManifest) => {
      let manifest = build_manifest(gm.entries)
      let present = caps_from_mask(gm.present_target_mask)
      let pinned = caps_from_mask(gm.pinned_mask)
      let compared = caps_from_mask(gm.compared_mask)
      let changed = paths_from_indices(gm.changed_indices)
      let report = @port.evaluate_check(
        repository="/repo",
        manifest_path=@port.ManifestPath::default(),
        manifest~,
        present_target_specs=present,
        pinned_source_caps=pinned,
        compare=Some(
          @port.CompareSnapshot(
            info=@port.CompareInfo(
              rev=@port.CompareRef("origin/main"),
              commit=@port.CommitSha(sample_compare_sha),
              pinned=@port.CommitSha(sample_pin_sha),
            ),
            compared_caps=compared,
            changed_paths=changed,
          ),
        ),
      )
      let json = @port.render_json(report, tool)
      let line = json.stringify()
      guard json is Object(fields) else {
        fail("render_json did not return a JSON object")
      }
      let actual_keys : Array[String] = fields.keys().collect()
      let probs = report.problems()
      @expect.expect_all(s => {
        s.expect(actual_keys).to_equal(expected_keys)
        s.expect(line.contains("\n") || line.contains("\r")).to_equal(false)
        s
        .expect(fields.get("ok"))
        .to_equal(Some(Json::boolean(probs.is_empty())))
        for i in 1..<probs.length() {
          s.expect(probs[i - 1].compare_canonical(probs[i]) <= 0).to_equal(true)
        }
      })
    },
    count=250U,
    max_size=12U,
    seed=0x90_47_00_06UL,
  )
}
